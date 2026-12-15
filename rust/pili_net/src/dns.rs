//! Cached DNS resolution with system-first lookups and DoH fallback.
//!
//! Every reqwest client built by [`crate::client`] shares one [`DnsResolver`],
//! which caches answers per host, coalesces concurrent lookups, and keeps
//! serving a stale address for a short window when re-resolution fails. The
//! platform resolver (`getaddrinfo`) is tried first so Android network DNS,
//! Private DNS and VPN DNS keep working; if it stalls or fails, a JSON DoH
//! query to DNSPod (with static bootstrap addresses) runs as a fallback.

use std::collections::{HashMap, HashSet};
use std::future::Future;
use std::io;
use std::net::{IpAddr, SocketAddr, ToSocketAddrs};
use std::pin::Pin;
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::{Duration, Instant};

use futures_util::future::{select, Either};
use reqwest::dns::{Addrs, Name, Resolve, Resolving};
use reqwest::{Client, ClientBuilder, Proxy};
use tokio::sync::watch;

use crate::error::NetError;

const SYSTEM_FALLBACK_DELAY: Duration = Duration::from_millis(350);
const LOOKUP_DEADLINE: Duration = Duration::from_millis(3_000);
const DOH_TIMEOUT: Duration = Duration::from_millis(2_400);
/// TTL used for `getaddrinfo` answers, which do not expose one.
const SYSTEM_TTL: Duration = Duration::from_secs(60);
const MIN_TTL: Duration = Duration::from_secs(30);
const MAX_TTL: Duration = Duration::from_secs(600);
/// How long an expired address may still be served when DNS fails.
const STALE_WINDOW: Duration = Duration::from_secs(3_600);
/// Delay before retrying DNS after a failed refresh that was answered stale.
const FAILURE_BACKOFF: Duration = Duration::from_secs(15);

struct DohEndpoint {
    name: &'static str,
    endpoint: &'static str,
    host: &'static str,
    addresses: &'static [[u8; 4]],
}

/// Primary DNSPod JSON DoH and a second AliDNS fallback. Both answers are
/// used as soon as one provider succeeds; the loser is cancelled by dropping
/// its future when the race helper returns.
const DOH_ENDPOINTS: &[DohEndpoint] = &[
    DohEndpoint {
        name: "dnspod",
        endpoint: "https://doh.pub/dns-query",
        host: "doh.pub",
        addresses: &[[1, 12, 12, 12], [120, 53, 53, 53]],
    },
    DohEndpoint {
        name: "alidns",
        endpoint: "https://dns.alidns.com/resolve",
        host: "dns.alidns.com",
        addresses: &[[223, 5, 5, 5], [223, 6, 6, 6]],
    },
];

#[derive(Debug, Clone)]
struct LookupResult {
    addrs: Vec<SocketAddr>,
    ttl: Option<Duration>,
}

type LookupFuture = Pin<Box<dyn Future<Output = Result<LookupResult, String>> + Send>>;
type LookupFn = Arc<dyn Fn(String) -> LookupFuture + Send + Sync>;
type LookupOutcome = Result<Vec<SocketAddr>, String>;
type LookupReceiver = watch::Receiver<Option<LookupOutcome>>;
type LookupSender = watch::Sender<Option<LookupOutcome>>;

#[derive(Debug, Clone)]
struct Options {
    fallback_delay: Duration,
    deadline: Duration,
    system_ttl: Duration,
    min_ttl: Duration,
    max_ttl: Duration,
    stale_window: Duration,
    failure_backoff: Duration,
}

impl Default for Options {
    fn default() -> Self {
        Self {
            fallback_delay: SYSTEM_FALLBACK_DELAY,
            deadline: LOOKUP_DEADLINE,
            system_ttl: SYSTEM_TTL,
            min_ttl: MIN_TTL,
            max_ttl: MAX_TTL,
            stale_window: STALE_WINDOW,
            failure_backoff: FAILURE_BACKOFF,
        }
    }
}

struct CacheEntry {
    addrs: Vec<SocketAddr>,
    expires_at: Instant,
    retry_after: Option<Instant>,
}

struct State {
    cache: HashMap<String, CacheEntry>,
    inflight: HashMap<String, LookupReceiver>,
}

struct Inner {
    options: Options,
    system: LookupFn,
    doh: LookupFn,
    state: Mutex<State>,
}

/// `reqwest` DNS resolver backed by a shared TTL cache.
#[derive(Clone)]
pub struct DnsResolver {
    inner: Arc<Inner>,
}

impl Default for DnsResolver {
    fn default() -> Self {
        Self::new()
    }
}

impl DnsResolver {
    pub fn new() -> Self {
        Self::with_proxy(None)
    }

    /// Builds a resolver whose DoH fallback uses the configured proxy, if any.
    pub fn with_proxy(proxy: Option<String>) -> Self {
        let doh_proxy = proxy
            .map(|value| value.trim().to_owned())
            .filter(|value| !value.is_empty());
        Self::with_providers(
            Arc::new(|host| Box::pin(system_lookup(host))),
            Arc::new(move |host| {
                let proxy = doh_proxy.clone();
                Box::pin(doh_lookup(host, proxy))
            }),
            Options::default(),
        )
    }

    fn with_providers(system: LookupFn, doh: LookupFn, options: Options) -> Self {
        Self {
            inner: Arc::new(Inner {
                options,
                system,
                doh,
                state: Mutex::new(State {
                    cache: HashMap::new(),
                    inflight: HashMap::new(),
                }),
            }),
        }
    }

    fn lock_state(&self) -> MutexGuard<'_, State> {
        self.inner
            .state
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
    }

    async fn lookup(&self, host: &str) -> Result<Vec<SocketAddr>, String> {
        let host = host.trim_end_matches('.').to_ascii_lowercase();
        if host.is_empty() {
            return Err("empty host".to_owned());
        }
        if let Ok(ip) = host.parse::<IpAddr>() {
            return Ok(vec![SocketAddr::new(ip, 0)]);
        }

        let now = Instant::now();
        let options = self.inner.options.clone();
        let start = {
            let mut state = self.lock_state();
            if let Some(entry) = state.cache.get(&host) {
                if now < entry.expires_at {
                    return Ok(entry.addrs.clone());
                }
                if entry.retry_after.is_some_and(|retry| now < retry) {
                    return Ok(entry.addrs.clone());
                }
            }
            if let Some(receiver) = state.inflight.get(&host) {
                LookupStart::Wait(receiver.clone())
            } else {
                let stale = state.cache.get(&host).and_then(|entry| {
                    if now.saturating_duration_since(entry.expires_at) <= options.stale_window {
                        Some(entry.addrs.clone())
                    } else {
                        None
                    }
                });
                let (sender, receiver) = watch::channel(None);
                state.inflight.insert(host.clone(), receiver.clone());
                LookupStart::Lead {
                    sender,
                    receiver,
                    stale,
                }
            }
        };

        let mut receiver = match start {
            LookupStart::Wait(receiver) => receiver,
            LookupStart::Lead {
                sender,
                receiver,
                stale,
            } => {
                let inner = self.inner.clone();
                let task_host = host.clone();
                tokio::spawn(async move {
                    let outcome = inner.resolve_uncached(&task_host).await;
                    let final_result = match outcome {
                        Ok(result) => {
                            let addrs = clean_addrs(result.addrs);
                            if addrs.is_empty() {
                                use_stale(
                                    &inner,
                                    &task_host,
                                    stale,
                                    &options,
                                    "resolver returned no addresses".to_owned(),
                                )
                            } else {
                                let ttl = result
                                    .ttl
                                    .unwrap_or(options.system_ttl)
                                    .clamp(options.min_ttl, options.max_ttl);
                                let mut state = lock_inner_state(&inner);
                                state.cache.insert(
                                    task_host.clone(),
                                    CacheEntry {
                                        addrs: addrs.clone(),
                                        expires_at: Instant::now() + ttl,
                                        retry_after: None,
                                    },
                                );
                                Ok(addrs)
                            }
                        }
                        Err(error) => use_stale(&inner, &task_host, stale, &options, error),
                    };
                    {
                        let mut state = lock_inner_state(&inner);
                        state.inflight.remove(&task_host);
                    }
                    let _ = sender.send(Some(final_result));
                });
                receiver
            }
        };
        wait_inflight(&mut receiver).await
    }
}

enum LookupStart {
    Wait(LookupReceiver),
    Lead {
        sender: LookupSender,
        receiver: LookupReceiver,
        stale: Option<Vec<SocketAddr>>,
    },
}

fn lock_inner_state(inner: &Inner) -> MutexGuard<'_, State> {
    inner.state.lock().unwrap_or_else(PoisonError::into_inner)
}

fn use_stale(
    inner: &Inner,
    host: &str,
    stale: Option<Vec<SocketAddr>>,
    options: &Options,
    error: String,
) -> Result<Vec<SocketAddr>, String> {
    let Some(stale) = stale else {
        return Err(error);
    };
    let retry_after = Some(Instant::now() + options.failure_backoff);
    let now = Instant::now();
    let mut state = lock_inner_state(inner);
    match state.cache.get_mut(host) {
        Some(entry) => entry.retry_after = retry_after,
        None => {
            state.cache.insert(
                host.to_owned(),
                CacheEntry {
                    addrs: stale.clone(),
                    expires_at: now,
                    retry_after,
                },
            );
        }
    }
    Ok(stale)
}

async fn wait_inflight(receiver: &mut LookupReceiver) -> Result<Vec<SocketAddr>, String> {
    loop {
        let value = { receiver.borrow().clone() };
        if let Some(result) = value {
            return result;
        }
        if receiver.changed().await.is_err() {
            return Err("DNS lookup task ended without a result".to_owned());
        }
    }
}

impl Inner {
    async fn resolve_uncached(&self, host: &str) -> Result<LookupResult, String> {
        let mut system = (self.system)(host.to_owned());
        let mut fallback_delay = Box::pin(tokio::time::sleep(self.options.fallback_delay));
        let mut deadline = Box::pin(tokio::time::sleep(self.options.deadline));
        let mut system_active = true;
        let mut last_error = String::new();

        let system_outcome = tokio::select! {
            result = &mut system => {
                system_active = false;
                match result {
                    Ok(result) if !result.addrs.is_empty() => Some(Ok(result)),
                    Ok(_) => {
                        last_error = "system resolver returned no addresses".to_owned();
                        None
                    }
                    Err(error) => {
                        last_error = error;
                        None
                    }
                }
            }
            _ = &mut fallback_delay => None,
            _ = &mut deadline => {
                return Err(format!("DNS lookup for {host} timed out"));
            }
        };
        if let Some(result) = system_outcome {
            return result;
        }

        let mut doh = (self.doh)(host.to_owned());
        let mut doh_active = true;
        loop {
            tokio::select! {
                result = &mut system, if system_active => {
                    system_active = false;
                    match result {
                        Ok(result) if !result.addrs.is_empty() => return Ok(result),
                        Ok(_) => last_error = "system resolver returned no addresses".to_owned(),
                        Err(error) => last_error = error,
                    }
                    if !doh_active {
                        return Err(format!("DNS lookup failed for {host}: {last_error}"));
                    }
                }
                result = &mut doh, if doh_active => {
                    doh_active = false;
                    match result {
                        Ok(result) if !result.addrs.is_empty() => return Ok(result),
                        Ok(_) => last_error = "DoH returned no addresses".to_owned(),
                        Err(error) => last_error = error,
                    }
                    if !system_active {
                        return Err(format!("DNS lookup failed for {host}: {last_error}"));
                    }
                }
                _ = &mut deadline => {
                    return Err(format!("DNS lookup for {host} timed out: {last_error}"));
                }
            }
        }
    }
}

impl Resolve for DnsResolver {
    fn resolve(&self, name: Name) -> Resolving {
        let this = self.clone();
        let host = name.as_str().to_owned();
        Box::pin(async move {
            let addrs = this.lookup(&host).await.map_err(
                |message| -> Box<dyn std::error::Error + Send + Sync> {
                    Box::new(io::Error::other(message))
                },
            )?;
            Ok(Box::new(addrs.into_iter()) as Addrs)
        })
    }
}

fn clean_addrs(mut addrs: Vec<SocketAddr>) -> Vec<SocketAddr> {
    let mut seen = HashSet::new();
    addrs.retain_mut(|addr| {
        addr.set_port(0);
        seen.insert(*addr)
    });
    addrs
}

async fn system_lookup(host: String) -> Result<LookupResult, String> {
    let addrs = tokio::task::spawn_blocking(move || {
        (host.as_str(), 0)
            .to_socket_addrs()
            .map(|iter| iter.collect::<Vec<SocketAddr>>())
            .map_err(|error| format!("system resolver: {error}"))
    })
    .await
    .map_err(|error| format!("system resolver task failed: {error}"))??;
    if addrs.is_empty() {
        return Err("system resolver returned no addresses".to_owned());
    }
    Ok(LookupResult { addrs, ttl: None })
}

async fn doh_lookup(host: String, proxy: Option<String>) -> Result<LookupResult, String> {
    let primary = doh_provider_lookup(&DOH_ENDPOINTS[0], &host, &proxy);
    let secondary = doh_provider_lookup(&DOH_ENDPOINTS[1], &host, &proxy);
    race_doh(primary, secondary).await
}

async fn race_doh<F1, F2>(primary: F1, secondary: F2) -> Result<LookupResult, String>
where
    F1: Future<Output = Result<LookupResult, String>>,
    F2: Future<Output = Result<LookupResult, String>>,
{
    let primary = Box::pin(primary);
    let secondary = Box::pin(secondary);
    match select(primary, secondary).await {
        Either::Left((Ok(result), _)) | Either::Right((Ok(result), _)) => Ok(result),
        Either::Left((Err(primary_error), other)) => match other.await {
            Ok(result) => Ok(result),
            Err(secondary_error) => Err(format!(
                "DoH lookup failed: {primary_error}; {secondary_error}"
            )),
        },
        Either::Right((Err(secondary_error), other)) => match other.await {
            Ok(result) => Ok(result),
            Err(primary_error) => Err(format!(
                "DoH lookup failed: {primary_error}; {secondary_error}"
            )),
        },
    }
}

async fn doh_provider_lookup(
    endpoint: &DohEndpoint,
    host: &str,
    proxy: &Option<String>,
) -> Result<LookupResult, String> {
    let client = doh_client(proxy)?;
    let (v6, v4) = tokio::join!(
        doh_query(&client, endpoint, host, "AAAA"),
        doh_query(&client, endpoint, host, "A")
    );
    let mut addrs = Vec::new();
    let mut ttl: Option<Duration> = None;
    let mut errors = Vec::new();
    for result in [v6, v4] {
        match result {
            Ok((ips, record_ttl)) => {
                addrs.extend(ips.into_iter().map(|ip| SocketAddr::new(ip, 0)));
                if let Some(record_ttl) = record_ttl {
                    ttl = Some(ttl.map_or(record_ttl, |current| current.min(record_ttl)));
                }
            }
            Err(error) => errors.push(error),
        }
    }
    if addrs.is_empty() {
        return Err(format!(
            "{} DoH lookup failed: {}",
            endpoint.name,
            errors.join("; ")
        ));
    }
    Ok(LookupResult { addrs, ttl })
}

async fn doh_query(
    client: &Client,
    endpoint: &DohEndpoint,
    host: &str,
    record: &str,
) -> Result<(Vec<IpAddr>, Option<Duration>), String> {
    let response = tokio::time::timeout(
        DOH_TIMEOUT,
        client
            .get(endpoint.endpoint)
            .query(&[("name", host), ("type", record)])
            .header("accept", "application/dns-json")
            .send(),
    )
    .await
    .map_err(|_| format!("{} DoH timed out ({record})", endpoint.name))?
    .map_err(|error| format!("{} DoH request failed ({record}): {error}", endpoint.name))?;
    let status = response.status();
    if !status.is_success() {
        return Err(format!(
            "{} DoH HTTP status {status} ({record})",
            endpoint.name
        ));
    }
    let body = response
        .bytes()
        .await
        .map_err(|error| format!("{} DoH body failed ({record}): {error}", endpoint.name))?;
    parse_doh(&body)
}

fn parse_doh(body: &[u8]) -> Result<(Vec<IpAddr>, Option<Duration>), String> {
    let value: serde_json::Value =
        serde_json::from_slice(body).map_err(|error| format!("invalid DoH JSON: {error}"))?;
    let status = value
        .get("Status")
        .and_then(serde_json::Value::as_u64)
        .unwrap_or(0);
    if status != 0 {
        return Err(format!("DoH returned status {status}"));
    }
    let mut ips = Vec::new();
    let mut ttl: Option<u64> = None;
    if let Some(answers) = value.get("Answer").and_then(serde_json::Value::as_array) {
        for answer in answers {
            let record_type = answer
                .get("type")
                .and_then(serde_json::Value::as_u64)
                .unwrap_or(0);
            if record_type != 1 && record_type != 28 {
                continue;
            }
            let Some(data) = answer.get("data").and_then(serde_json::Value::as_str) else {
                continue;
            };
            let Ok(ip) = data.parse::<IpAddr>() else {
                continue;
            };
            ips.push(ip);
            if let Some(record_ttl) = answer.get("TTL").and_then(serde_json::Value::as_u64) {
                ttl = Some(ttl.map_or(record_ttl, |current| current.min(record_ttl)));
            }
        }
    }
    if ips.is_empty() {
        return Err("DoH returned no A/AAAA records".to_owned());
    }
    Ok((ips, ttl.map(Duration::from_secs)))
}

fn doh_client(proxy: &Option<String>) -> Result<Client, String> {
    static CLIENTS: OnceLock<Mutex<HashMap<Option<String>, Client>>> = OnceLock::new();
    let cache = CLIENTS.get_or_init(|| Mutex::new(HashMap::new()));
    if let Some(client) = cache
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .get(proxy)
        .cloned()
    {
        return Ok(client);
    }

    let mut builder = ClientBuilder::new()
        .connect_timeout(Duration::from_millis(1_200))
        .timeout(DOH_TIMEOUT)
        .user_agent("PiliPlus pili_net dns");
    if let Some(proxy) = proxy {
        let proxy = Proxy::all(proxy.as_str())
            .map_err(|error| format!("invalid DoH proxy {proxy:?}: {error}"))?;
        // A manual proxy should carry DoH too instead of leaking a direct
        // query to the bootstrap address.
        builder = builder.proxy(proxy);
    } else {
        for endpoint in DOH_ENDPOINTS {
            let addrs = endpoint
                .addresses
                .iter()
                .map(|ip| SocketAddr::from((*ip, 443)))
                .collect::<Vec<_>>();
            builder = builder.resolve_to_addrs(endpoint.host, &addrs);
        }
        builder = builder.no_proxy();
    }
    let client = builder
        .build()
        .map_err(|error| format!("failed to build DoH client: {error}"))?;
    cache
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .insert(proxy.clone(), client.clone());
    Ok(client)
}

/// Resolves `host` to IP strings through the shared cached resolver.
pub async fn resolve(host: &str) -> Result<Vec<String>, NetError> {
    let resolver = crate::client::resolver();
    let addrs = resolver.lookup(host).await.map_err(NetError::dns)?;
    let mut ips = Vec::new();
    let mut seen = HashSet::new();
    for addr in addrs {
        let ip = addr.ip();
        if seen.insert(ip) {
            ips.push(ip.to_string());
        }
    }
    if ips.is_empty() {
        return Err(NetError::dns("resolver returned no addresses"));
    }
    Ok(ips)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicUsize, Ordering};

    fn addr(ip: &str) -> SocketAddr {
        SocketAddr::new(ip.parse().unwrap(), 0)
    }

    fn test_options() -> Options {
        Options {
            fallback_delay: Duration::from_millis(20),
            deadline: Duration::from_millis(400),
            system_ttl: Duration::from_millis(60),
            min_ttl: Duration::from_millis(20),
            max_ttl: Duration::from_secs(1),
            stale_window: Duration::from_secs(5),
            failure_backoff: Duration::from_millis(80),
        }
    }

    fn fixed_lookup(
        result: Result<Vec<&'static str>, &'static str>,
        delay: Duration,
    ) -> LookupFuture {
        Box::pin(async move {
            if !delay.is_zero() {
                tokio::time::sleep(delay).await;
            }
            match result {
                Ok(ips) => Ok(LookupResult {
                    addrs: ips.into_iter().map(addr).collect(),
                    ttl: None,
                }),
                Err(error) => Err(error.to_owned()),
            }
        })
    }

    #[test]
    fn parse_doh_extracts_addresses_and_min_ttl() {
        let body = br#"{
            "Status": 0,
            "Answer": [
                {"name": "a.test.", "type": 5, "TTL": 300, "data": "b.test."},
                {"name": "b.test.", "type": 1, "TTL": 90, "data": "1.2.3.4"},
                {"name": "c.test.", "type": 28, "TTL": 60, "data": "2001:db8::1"}
            ]
        }"#;
        let (ips, ttl) = parse_doh(body).unwrap();
        assert_eq!(ips.len(), 2);
        assert_eq!(ips[0].to_string(), "1.2.3.4");
        assert_eq!(ips[1].to_string(), "2001:db8::1");
        assert_eq!(ttl, Some(Duration::from_secs(60)));

        assert!(parse_doh(br#"{"Status": 3, "Answer": []}"#).is_err());
        assert!(parse_doh(br#"{"Status": 0}"#).is_err());
        assert!(parse_doh(b"not json").is_err());
    }

    #[tokio::test]
    async fn concurrent_lookups_share_one_system_call_and_cache() {
        let calls = Arc::new(AtomicUsize::new(0));
        let system_calls = calls.clone();
        let system: LookupFn = Arc::new(move |_| {
            let count = system_calls.fetch_add(1, Ordering::SeqCst) + 1;
            let ip = if count == 1 { "1.1.1.1" } else { "1.1.1.2" };
            Box::pin(async move {
                tokio::time::sleep(Duration::from_millis(15)).await;
                let _ = ip;
                Ok(LookupResult {
                    addrs: vec![addr("1.1.1.1")],
                    ttl: None,
                })
            })
        });
        let doh_calls = Arc::new(AtomicUsize::new(0));
        let doh_counter = doh_calls.clone();
        let doh: LookupFn = Arc::new(move |_| {
            doh_counter.fetch_add(1, Ordering::SeqCst);
            fixed_lookup(Ok(vec!["9.9.9.9"]), Duration::ZERO)
        });
        let resolver = DnsResolver::with_providers(system, doh, test_options());

        let mut tasks = Vec::new();
        for _ in 0..8 {
            let resolver = resolver.clone();
            tasks.push(tokio::spawn(async move {
                resolver.lookup("example.test").await.unwrap()
            }));
        }
        for task in tasks {
            assert_eq!(task.await.unwrap(), vec![addr("1.1.1.1")]);
        }
        assert_eq!(calls.load(Ordering::SeqCst), 1);
        assert_eq!(doh_calls.load(Ordering::SeqCst), 0);

        // Cached within the TTL: no new lookup.
        assert_eq!(
            resolver.lookup("example.test").await.unwrap(),
            vec![addr("1.1.1.1")]
        );
        assert_eq!(calls.load(Ordering::SeqCst), 1);

        tokio::time::sleep(Duration::from_millis(80)).await;
        let _ = resolver.lookup("example.test").await.unwrap();
        assert_eq!(calls.load(Ordering::SeqCst), 2);
    }

    #[tokio::test]
    async fn doh_fallback_wins_when_system_resolver_stalls() {
        let system: LookupFn =
            Arc::new(|_| fixed_lookup(Ok(vec!["1.1.1.1"]), Duration::from_millis(300)));
        let doh: LookupFn = Arc::new(|_| fixed_lookup(Ok(vec!["2.2.2.2"]), Duration::ZERO));
        let resolver = DnsResolver::with_providers(system, doh, test_options());

        let started = Instant::now();
        let addrs = resolver.lookup("slow.test").await.unwrap();
        assert_eq!(addrs, vec![addr("2.2.2.2")]);
        assert!(
            started.elapsed() < Duration::from_millis(200),
            "fallback should not wait for the system deadline"
        );
    }

    #[tokio::test]
    async fn doh_fallback_runs_when_system_resolver_fails() {
        let system: LookupFn = Arc::new(|_| fixed_lookup(Err("system failed"), Duration::ZERO));
        let doh: LookupFn = Arc::new(|_| fixed_lookup(Ok(vec!["3.3.3.3"]), Duration::ZERO));
        let resolver = DnsResolver::with_providers(system, doh, test_options());
        assert_eq!(
            resolver.lookup("broken.test").await.unwrap(),
            vec![addr("3.3.3.3")]
        );
    }

    #[tokio::test]
    async fn stale_entry_is_served_when_refresh_fails() {
        let mode = Arc::new(AtomicUsize::new(0));
        let system_mode = mode.clone();
        let system: LookupFn = Arc::new(move |_| {
            let current = system_mode.fetch_add(1, Ordering::SeqCst);
            Box::pin(async move {
                if current == 0 {
                    Ok(LookupResult {
                        addrs: vec![addr("4.4.4.4")],
                        ttl: None,
                    })
                } else {
                    Err("dns down".to_owned())
                }
            })
        });
        let doh: LookupFn = Arc::new(|_| fixed_lookup(Err("doh down"), Duration::ZERO));
        let resolver = DnsResolver::with_providers(system, doh, test_options());

        assert_eq!(
            resolver.lookup("stale.test").await.unwrap(),
            vec![addr("4.4.4.4")]
        );
        tokio::time::sleep(Duration::from_millis(80)).await;
        // Expired, refresh fails: serve stale and start a backoff window.
        assert_eq!(
            resolver.lookup("stale.test").await.unwrap(),
            vec![addr("4.4.4.4")]
        );
        assert_eq!(mode.load(Ordering::SeqCst), 2);
        // Inside the backoff window: no new provider calls.
        assert_eq!(
            resolver.lookup("stale.test").await.unwrap(),
            vec![addr("4.4.4.4")]
        );
        assert_eq!(mode.load(Ordering::SeqCst), 2);
    }

    #[tokio::test]
    #[ignore = "requires network access to DoH providers"]
    async fn doh_lookup_resolves_real_host() {
        let result = doh_lookup("api.bilibili.com".to_owned(), None)
            .await
            .unwrap();
        assert!(!result.addrs.is_empty());
    }

    #[tokio::test]
    async fn race_doh_falls_back_to_second_provider() {
        let primary = async { Err("primary failed".to_owned()) };
        let secondary = async {
            Ok(LookupResult {
                addrs: vec![addr("5.5.5.5")],
                ttl: None,
            })
        };
        let result = race_doh(primary, secondary).await.unwrap();
        assert_eq!(result.addrs, vec![addr("5.5.5.5")]);
    }

    #[tokio::test]
    async fn race_doh_returns_first_success_and_keeps_errors() {
        let primary = async { Err("primary failed".to_owned()) };
        let secondary = async { Err("secondary failed".to_owned()) };
        let error = race_doh(primary, secondary).await.unwrap_err();
        assert!(error.contains("primary failed"));
        assert!(error.contains("secondary failed"));
    }

    #[tokio::test]
    async fn race_doh_returns_success_without_waiting_for_slow_provider() {
        let slow = async {
            tokio::time::sleep(Duration::from_millis(250)).await;
            Err("slow failed".to_owned())
        };
        let fast = async {
            tokio::time::sleep(Duration::from_millis(10)).await;
            Ok(LookupResult {
                addrs: vec![addr("6.6.6.6")],
                ttl: None,
            })
        };
        let started = Instant::now();
        let result = race_doh(slow, fast).await.unwrap();
        assert_eq!(result.addrs, vec![addr("6.6.6.6")]);
        assert!(started.elapsed() < Duration::from_millis(150));
    }

    #[tokio::test]
    async fn doh_uses_configured_http_proxy() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};

        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let proxy_url = format!("http://{}", listener.local_addr().unwrap());
        let server = tokio::spawn(async move {
            let mut requests = Vec::new();
            for _ in 0..2 {
                let accept =
                    tokio::time::timeout(Duration::from_millis(900), listener.accept()).await;
                let Ok(Ok((mut stream, _))) = accept else {
                    break;
                };
                let mut buf = [0u8; 512];
                let read =
                    tokio::time::timeout(Duration::from_millis(300), stream.read(&mut buf)).await;
                let n = read.ok().and_then(|result| result.ok()).unwrap_or(0);
                requests.push(String::from_utf8_lossy(&buf[..n]).into_owned());
                let _ = stream.shutdown().await;
            }
            requests
        });
        let result = tokio::time::timeout(
            Duration::from_secs(4),
            doh_lookup("example.test".to_owned(), Some(proxy_url)),
        )
        .await
        .unwrap();
        assert!(result.is_err());
        let requests = server.await.unwrap();
        assert!(!requests.is_empty());
        assert!(
            requests.iter().all(|line| line.starts_with("CONNECT ")),
            "{requests:?}"
        );
        assert!(
            requests.iter().any(|line| {
                line.contains("doh.pub:443") || line.contains("dns.alidns.com:443")
            }),
            "{requests:?}"
        );
    }

    #[test]
    fn alidns_json_response_is_parsed() {
        let body = br#"{
            "Status": 0,
            "Answer": [
                {"name": "api.bilibili.com.", "type": 1, "TTL": 120, "data": "1.2.3.4"}
            ]
        }"#;
        let (ips, ttl) = parse_doh(body).unwrap();
        assert_eq!(ips[0].to_string(), "1.2.3.4");
        assert_eq!(ttl, Some(Duration::from_secs(120)));
    }

    #[tokio::test]
    async fn ip_literals_bypass_providers() {
        let system: LookupFn =
            Arc::new(|_| fixed_lookup(Err("should not be called"), Duration::ZERO));
        let doh: LookupFn = Arc::new(|_| fixed_lookup(Err("should not be called"), Duration::ZERO));
        let resolver = DnsResolver::with_providers(system, doh, test_options());
        assert_eq!(
            resolver.lookup("192.0.2.10").await.unwrap(),
            vec![addr("192.0.2.10")]
        );
    }
}

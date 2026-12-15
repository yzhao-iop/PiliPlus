use std::collections::HashMap;
use std::io;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

use futures_util::stream::{self, Stream};
use futures_util::{pin_mut, StreamExt};
use reqwest::redirect::Policy;
use reqwest::{Body, Client, ClientBuilder, Proxy};
use tokio::sync::mpsc;

use crate::api::{HttpHeader, HttpRequest, HttpResponse, NetConfig, StreamEvent, StreamEventKind};
use crate::dns::DnsResolver;
use crate::error::NetError;
use crate::requests::{self, UploadItem};

const DEFAULT_TIMEOUT_MS: u32 = 30_000;
const DEFAULT_CONNECT_TIMEOUT_MS: u32 = 10_000;
const DEFAULT_POOL_IDLE_TIMEOUT_MS: u32 = 90_000;
const DEFAULT_TCP_KEEPALIVE_MS: u32 = 60_000;
const HTTP2_KEEPALIVE_INTERVAL: Duration = Duration::from_secs(30);
const HTTP2_KEEPALIVE_TIMEOUT: Duration = Duration::from_secs(10);
const RETRY_DELAY: Duration = Duration::from_millis(150);
const MAX_REDIRECTS: usize = 10;
const USER_AGENT: &str = concat!("PiliPlus/", env!("CARGO_PKG_VERSION"), " pili_net");

fn milliseconds(ms: u32) -> Duration {
    Duration::from_millis(u64::from(ms.max(1)))
}

#[derive(Debug, Clone)]
struct ResolvedConfig {
    proxy: Option<String>,
    timeout: Duration,
    connect_timeout: Duration,
    receive_timeout: Option<Duration>,
    send_timeout: Option<Duration>,
    pool_idle_timeout: Duration,
    pool_max_idle_per_host: Option<usize>,
    tcp_keepalive: Duration,
}

impl Default for ResolvedConfig {
    fn default() -> Self {
        Self {
            proxy: None,
            timeout: milliseconds(DEFAULT_TIMEOUT_MS),
            connect_timeout: milliseconds(DEFAULT_CONNECT_TIMEOUT_MS),
            receive_timeout: None,
            send_timeout: None,
            pool_idle_timeout: milliseconds(DEFAULT_POOL_IDLE_TIMEOUT_MS),
            pool_max_idle_per_host: None,
            tcp_keepalive: milliseconds(DEFAULT_TCP_KEEPALIVE_MS),
        }
    }
}

impl ResolvedConfig {
    fn from_api(config: NetConfig) -> Result<Self, NetError> {
        let proxy = config
            .proxy
            .map(|proxy| proxy.trim().to_owned())
            .filter(|proxy| !proxy.is_empty());
        if let Some(proxy) = &proxy {
            // Validate eagerly so set_config fails before any request is sent.
            Proxy::all(proxy.as_str()).map_err(|error| {
                NetError::invalid_request(format!("invalid proxy {proxy:?}: {error}"))
            })?;
        }
        Ok(Self {
            proxy,
            timeout: milliseconds(config.timeout_ms.unwrap_or(DEFAULT_TIMEOUT_MS)),
            connect_timeout: milliseconds(
                config
                    .connect_timeout_ms
                    .unwrap_or(DEFAULT_CONNECT_TIMEOUT_MS),
            ),
            receive_timeout: config.receive_timeout_ms.map(milliseconds),
            send_timeout: config.send_timeout_ms.map(milliseconds),
            pool_idle_timeout: milliseconds(
                config
                    .pool_idle_timeout_ms
                    .unwrap_or(DEFAULT_POOL_IDLE_TIMEOUT_MS),
            ),
            pool_max_idle_per_host: config
                .pool_max_idle_per_host
                .map(|max| usize::try_from(max).unwrap_or(usize::MAX)),
            tcp_keepalive: milliseconds(
                config.tcp_keepalive_ms.unwrap_or(DEFAULT_TCP_KEEPALIVE_MS),
            ),
        })
    }
}

type ClientKey = (bool, Duration);

struct ClientState {
    config: ResolvedConfig,
    generation: u64,
    resolver: Arc<DnsResolver>,
    clients: HashMap<ClientKey, Arc<Client>>,
}

fn state() -> &'static Mutex<ClientState> {
    static STATE: OnceLock<Mutex<ClientState>> = OnceLock::new();
    STATE.get_or_init(|| {
        Mutex::new(ClientState {
            config: ResolvedConfig::default(),
            generation: 0,
            resolver: Arc::new(DnsResolver::new()),
            clients: HashMap::new(),
        })
    })
}

fn lock_state() -> MutexGuard<'static, ClientState> {
    state().lock().unwrap_or_else(PoisonError::into_inner)
}

fn current_config() -> ResolvedConfig {
    lock_state().config.clone()
}

/// Replaces the transport configuration and drops pooled connections.
///
/// Requests already in flight keep the configuration they started with; new
/// requests pick up the replacement. An invalid proxy is rejected without
/// changing the current configuration.
pub fn set_config(config: NetConfig) -> Result<(), NetError> {
    let resolved = ResolvedConfig::from_api(config)?;
    let resolver = Arc::new(DnsResolver::with_proxy(resolved.proxy.clone()));
    let mut state = lock_state();
    state.config = resolved;
    state.generation = state.generation.wrapping_add(1);
    state.resolver = resolver;
    state.clients.clear();
    Ok(())
}

/// Shared resolver for the current client generation, used by the `resolve_host`
/// binding so it honours the proxy and provider configuration.
pub(crate) fn resolver() -> Arc<DnsResolver> {
    lock_state().resolver.clone()
}

fn build_client(
    follow_redirects: bool,
    connect_timeout: Duration,
    config: &ResolvedConfig,
    resolver: &Arc<DnsResolver>,
) -> Result<Client, NetError> {
    let policy = if follow_redirects {
        Policy::limited(MAX_REDIRECTS)
    } else {
        Policy::none()
    };
    let mut builder = ClientBuilder::new()
        .user_agent(USER_AGENT)
        .timeout(config.timeout)
        .connect_timeout(connect_timeout)
        .pool_idle_timeout(config.pool_idle_timeout)
        .tcp_keepalive(config.tcp_keepalive)
        .http2_keep_alive_interval(HTTP2_KEEPALIVE_INTERVAL)
        .http2_keep_alive_timeout(HTTP2_KEEPALIVE_TIMEOUT)
        .http2_keep_alive_while_idle(true)
        .http2_adaptive_window(true)
        .redirect(policy)
        .brotli(true)
        .gzip(true)
        .dns_resolver(resolver.clone());
    if let Some(max_idle) = config.pool_max_idle_per_host {
        builder = builder.pool_max_idle_per_host(max_idle);
    }
    if let Some(proxy) = &config.proxy {
        let proxy = Proxy::all(proxy.as_str()).map_err(|error| {
            NetError::invalid_request(format!("invalid proxy {proxy:?}: {error}"))
        })?;
        // An explicit proxy disables reqwest's environment/system proxy lookup.
        builder = builder.proxy(proxy);
    }
    builder
        .build()
        .map_err(|error| NetError::new("client", format!("failed to build HTTP client: {error}")))
}

/// Returns a pooled client for one redirect / connect-timeout combination.
///
/// Redirect policy and connect timeout are client-level settings in reqwest,
/// so each distinct combination owns one connection pool. [`set_config`]
/// clears the cache; clients already handed to in-flight requests stay alive
/// through their `Arc`.
fn client_for(
    follow_redirects: bool,
    connect_timeout_ms: Option<u32>,
) -> Result<Arc<Client>, NetError> {
    loop {
        let (key, config, generation, resolver, cached) = {
            let state = lock_state();
            let connect_timeout = connect_timeout_ms
                .map(milliseconds)
                .unwrap_or(state.config.connect_timeout);
            let key = (follow_redirects, connect_timeout);
            let cached = state.clients.get(&key).cloned();
            (
                key,
                state.config.clone(),
                state.generation,
                state.resolver.clone(),
                cached,
            )
        };
        if let Some(client) = cached {
            return Ok(client);
        }
        let client = Arc::new(build_client(follow_redirects, key.1, &config, &resolver)?);
        let mut state = lock_state();
        if state.generation != generation {
            // Configuration changed while building; retry with the new one.
            continue;
        }
        if let Some(existing) = state.clients.get(&key) {
            return Ok(existing.clone());
        }
        state.clients.insert(key, client.clone());
        return Ok(client);
    }
}

fn build_request(
    client: &Client,
    request: &HttpRequest,
    config: &ResolvedConfig,
    body: Option<Body>,
) -> Result<reqwest::RequestBuilder, NetError> {
    let method = reqwest::Method::from_bytes(request.method.as_bytes()).map_err(|error| {
        NetError::invalid_request(format!("invalid method {:?}: {error}", request.method))
    })?;

    let mut builder = client.request(method, &request.url);
    for header in &request.headers {
        let name =
            reqwest::header::HeaderName::from_bytes(header.name.as_bytes()).map_err(|error| {
                NetError::invalid_request(format!("invalid header name {:?}: {error}", header.name))
            })?;
        let value = reqwest::header::HeaderValue::from_str(&header.value).map_err(|error| {
            NetError::invalid_request(format!(
                "invalid value for header {:?}: {error}",
                header.name
            ))
        })?;
        builder = builder.header(name, value);
    }
    if let Some(body) = body.or_else(|| request.body.clone().map(Body::from)) {
        builder = builder.body(body);
    }
    let timeout = request
        .timeout_ms
        .map(milliseconds)
        .unwrap_or(config.timeout);
    builder = builder.timeout(timeout);
    Ok(builder)
}

fn receive_timeout(request: &HttpRequest, config: &ResolvedConfig) -> Option<Duration> {
    request
        .receive_timeout_ms
        .map(milliseconds)
        .or(config.receive_timeout)
}

fn send_timeout(request: &HttpRequest, config: &ResolvedConfig) -> Option<Duration> {
    request
        .send_timeout_ms
        .map(milliseconds)
        .or(config.send_timeout)
}

fn receive_timeout_error(timeout: Duration) -> NetError {
    NetError::new(
        "receiveTimeout",
        format!("no response data for {} ms", timeout.as_millis()),
    )
}

fn header_timeout_error(timeout: Duration) -> NetError {
    NetError::new(
        "receiveTimeout",
        format!("no response headers for {} ms", timeout.as_millis()),
    )
}

/// Sends a request while bounding the wait for response headers.
///
/// `receive_timeout` normally guards body chunks after [`StreamEventKind::Start`],
/// but a stale pooled connection or an unresponsive server can hang before
/// headers arrive. Applying the same timeout to `send` keeps the whole request
/// bounded; `map_error` preserves upload-specific send-timeout classification.
async fn send_request<F>(
    builder: reqwest::RequestBuilder,
    request: &HttpRequest,
    config: &ResolvedConfig,
    map_error: F,
) -> Result<reqwest::Response, NetError>
where
    F: Fn(&reqwest::Error) -> NetError,
{
    let Some(timeout) = receive_timeout(request, config) else {
        return builder.send().await.map_err(|error| map_error(&error));
    };
    match tokio::time::timeout(timeout, builder.send()).await {
        Ok(result) => result.map_err(|error| map_error(&error)),
        Err(_) => Err(header_timeout_error(timeout)),
    }
}

/// Bodyless GET/HEAD requests may be retried once if the first attempt fails
/// before any response event is emitted.
fn is_retryable_request(request: &HttpRequest) -> bool {
    request.body.is_none()
        && (request.method.eq_ignore_ascii_case("GET")
            || request.method.eq_ignore_ascii_case("HEAD"))
}

fn is_retryable_send_error(error: &NetError) -> bool {
    matches!(
        error.kind.as_str(),
        "connectionError" | "receiveTimeout" | "request"
    )
}

fn collect_headers(headers: &reqwest::header::HeaderMap) -> Vec<HttpHeader> {
    headers
        .iter()
        .map(|(name, value)| HttpHeader {
            name: name.as_str().to_owned(),
            value: String::from_utf8_lossy(value.as_bytes()).into_owned(),
        })
        .collect()
}

/// Performs one request and buffers the whole response body.
pub async fn execute(request: HttpRequest) -> Result<HttpResponse, NetError> {
    let cancel = requests::register(request.request_id)?;
    requests::run(cancel, execute_inner(request)).await
}

async fn execute_inner(request: HttpRequest) -> Result<HttpResponse, NetError> {
    let config = current_config();
    let client = client_for(request.follow_redirects, request.connect_timeout_ms)?;
    let mut allow_retry = is_retryable_request(&request);
    let response = loop {
        let builder = build_request(&client, &request, &config, None)?;
        match send_request(builder, &request, &config, |error| {
            NetError::from_reqwest(error)
        })
        .await
        {
            Ok(response) => break response,
            Err(error) if allow_retry && is_retryable_send_error(&error) => {
                allow_retry = false;
                tokio::time::sleep(RETRY_DELAY).await;
            }
            Err(error) => return Err(error),
        }
    };

    let status = response.status().as_u16();
    let url = response.url().to_string();
    let headers = collect_headers(response.headers());
    let timeout = receive_timeout(&request, &config);

    let bytes_stream = response.bytes_stream();
    pin_mut!(bytes_stream);
    let mut body = Vec::new();
    loop {
        let next = match timeout {
            Some(duration) => match tokio::time::timeout(duration, bytes_stream.next()).await {
                Ok(next) => next,
                Err(_) => return Err(receive_timeout_error(duration)),
            },
            None => bytes_stream.next().await,
        };
        match next {
            Some(chunk) => {
                body.extend_from_slice(&chunk.map_err(|error| NetError::from_reqwest(&error))?);
            }
            None => break,
        }
    }

    Ok(HttpResponse {
        status,
        headers,
        body,
        url,
    })
}

/// Performs one request and reports the body incrementally.
///
/// `on_event` returns `false` to stop early (the Dart side cancelled the
/// stream). The first event is always [`StreamEventKind::Start`], the last is
/// [`StreamEventKind::Done`]; errors are returned instead of being reported
/// as an event.
pub async fn stream(
    request: HttpRequest,
    mut on_event: impl FnMut(StreamEvent) -> bool,
) -> Result<(), NetError> {
    let cancel = requests::register(request.request_id)?;
    requests::run(cancel, async {
        let config = current_config();
        let client = client_for(request.follow_redirects, request.connect_timeout_ms)?;
        let mut allow_retry = is_retryable_request(&request);
        loop {
            let builder = build_request(&client, &request, &config, None)?;
            match send_request(builder, &request, &config, |error| {
                NetError::from_reqwest(error)
            })
            .await
            {
                Ok(response) => {
                    return consume_stream(response, &request, &config, None, &mut on_event).await;
                }
                Err(error) if allow_retry && is_retryable_send_error(&error) => {
                    allow_retry = false;
                    tokio::time::sleep(RETRY_DELAY).await;
                }
                Err(error) => return Err(error),
            }
        }
    })
    .await
}

/// Performs one request whose body is streamed from [`requests::upload_chunk`].
///
/// The request must carry a `request_id` opened with `upload_begin` and must
/// not set `body`.
pub async fn stream_upload(
    request: HttpRequest,
    mut on_event: impl FnMut(StreamEvent) -> bool,
) -> Result<(), NetError> {
    if request.body.is_some() {
        return Err(NetError::invalid_request(
            "upload request must pass the body through upload_chunk",
        ));
    }
    let Some(request_id) = request.request_id else {
        return Err(NetError::invalid_request(
            "upload request requires a request_id from next_request_id",
        ));
    };
    let cancel = requests::register(Some(request_id))?;
    let Some(receiver) = requests::take_upload_receiver(request_id) else {
        return Err(NetError::invalid_request(format!(
            "no upload channel for request id {request_id}; call upload_begin first"
        )));
    };

    let result = requests::run(cancel, async {
        let config = current_config();
        let client = client_for(request.follow_redirects, request.connect_timeout_ms)?;
        let timeout = send_timeout(&request, &config);
        let timed_out = Arc::new(AtomicBool::new(false));
        let body = Body::wrap_stream(upload_body(receiver, timeout, timed_out.clone()));
        let builder = build_request(&client, &request, &config, Some(body))?;
        let send_failed = |error: &reqwest::Error| {
            if timed_out.load(Ordering::SeqCst) {
                let message = match send_timeout(&request, &config) {
                    Some(timeout) => {
                        format!("request body idle for {} ms: {error}", timeout.as_millis())
                    }
                    None => format!("sending request body timed out: {error}"),
                };
                NetError::new("sendTimeout", message)
            } else {
                NetError::from_reqwest(error)
            }
        };
        // Uploads may legitimately take longer than receive_timeout while the
        // body is still being sent; keep the header timeout for bodyless and
        // buffered requests only so long uploads are not cut off.
        let response = builder.send().await.map_err(|error| send_failed(&error))?;
        consume_stream(response, &request, &config, Some(timed_out), &mut on_event).await
    })
    .await;
    requests::cleanup_upload(request_id);
    result
}

async fn consume_stream(
    response: reqwest::Response,
    request: &HttpRequest,
    config: &ResolvedConfig,
    send_timed_out: Option<Arc<AtomicBool>>,
    mut on_event: impl FnMut(StreamEvent) -> bool,
) -> Result<(), NetError> {
    let send_failed = |error: &reqwest::Error| {
        if send_timed_out
            .as_ref()
            .is_some_and(|flag| flag.load(Ordering::SeqCst))
        {
            let message = match send_timeout(request, config) {
                Some(timeout) => {
                    format!("request body idle for {} ms: {error}", timeout.as_millis())
                }
                None => format!("sending request body timed out: {error}"),
            };
            NetError::new("sendTimeout", message)
        } else {
            NetError::from_reqwest(error)
        }
    };

    let status = response.status().as_u16();
    let url = response.url().to_string();
    let headers = collect_headers(response.headers());

    if !on_event(StreamEvent {
        kind: StreamEventKind::Start,
        status,
        headers,
        data: Vec::new(),
        url,
    }) {
        return Ok(());
    }

    let timeout = receive_timeout(request, config);
    let bytes_stream = response.bytes_stream();
    pin_mut!(bytes_stream);
    loop {
        let next = match timeout {
            Some(duration) => match tokio::time::timeout(duration, bytes_stream.next()).await {
                Ok(next) => next,
                Err(_) => return Err(receive_timeout_error(duration)),
            },
            None => bytes_stream.next().await,
        };
        let Some(chunk) = next else {
            break;
        };
        let chunk = chunk.map_err(|error| send_failed(&error))?;
        if !on_event(StreamEvent {
            kind: StreamEventKind::Chunk,
            status,
            headers: Vec::new(),
            data: chunk.to_vec(),
            url: String::new(),
        }) {
            return Ok(());
        }
    }

    on_event(StreamEvent {
        kind: StreamEventKind::Done,
        status,
        headers: Vec::new(),
        data: Vec::new(),
        url: String::new(),
    });
    Ok(())
}

enum UploadState {
    Active {
        receiver: mpsc::Receiver<UploadItem>,
        timeout: Option<Duration>,
        timed_out: Arc<AtomicBool>,
    },
    Done,
}

fn upload_body(
    receiver: mpsc::Receiver<UploadItem>,
    timeout: Option<Duration>,
    timed_out: Arc<AtomicBool>,
) -> impl Stream<Item = Result<Vec<u8>, io::Error>> + Send + 'static {
    stream::unfold(
        UploadState::Active {
            receiver,
            timeout,
            timed_out,
        },
        |state| async move {
            let UploadState::Active {
                mut receiver,
                timeout,
                timed_out,
            } = state
            else {
                return None;
            };
            let next = match timeout {
                Some(duration) => match tokio::time::timeout(duration, receiver.recv()).await {
                    Ok(next) => next,
                    Err(_) => {
                        timed_out.store(true, Ordering::SeqCst);
                        return Some((
                            Err(io::Error::new(
                                io::ErrorKind::TimedOut,
                                "request body was idle past the send timeout",
                            )),
                            UploadState::Done,
                        ));
                    }
                },
                None => receiver.recv().await,
            };
            match next {
                Some(UploadItem::Data(data)) => Some((
                    Ok(data),
                    UploadState::Active {
                        receiver,
                        timeout,
                        timed_out,
                    },
                )),
                Some(UploadItem::Fail(message)) => {
                    Some((Err(io::Error::other(message)), UploadState::Done))
                }
                None => None,
            }
        },
    )
}

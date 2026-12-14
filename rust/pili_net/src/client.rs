use std::sync::OnceLock;
use std::time::Duration;

use futures_util::{pin_mut, StreamExt};
use reqwest::redirect::Policy;
use reqwest::{Client, ClientBuilder};

use crate::api::{HttpHeader, HttpRequest, HttpResponse, StreamEvent, StreamEventKind};
use crate::error::NetError;

const DEFAULT_TIMEOUT: Duration = Duration::from_secs(30);
const CONNECT_TIMEOUT: Duration = Duration::from_secs(10);
const USER_AGENT: &str = concat!("PiliPlus/", env!("CARGO_PKG_VERSION"), " pili_net");

fn build_client(policy: Policy) -> Result<Client, NetError> {
    ClientBuilder::new()
        .user_agent(USER_AGENT)
        .timeout(DEFAULT_TIMEOUT)
        .connect_timeout(CONNECT_TIMEOUT)
        .pool_idle_timeout(Duration::from_secs(90))
        .tcp_keepalive(Duration::from_secs(60))
        .redirect(policy)
        .brotli(true)
        .gzip(true)
        .build()
        .map_err(|error| NetError::new("client", format!("failed to build HTTP client: {error}")))
}

/// Returns one of two shared clients.
///
/// Redirect policy is a client-level setting in reqwest, so the bridge's
/// per-request `follow_redirects` flag selects between two pools instead of
/// building a client per call.
fn client(follow_redirects: bool) -> Result<&'static Client, NetError> {
    static FOLLOW: OnceLock<Client> = OnceLock::new();
    static NO_FOLLOW: OnceLock<Client> = OnceLock::new();

    let (slot, policy) = if follow_redirects {
        (&FOLLOW, Policy::limited(10))
    } else {
        (&NO_FOLLOW, Policy::none())
    };
    if let Some(client) = slot.get() {
        return Ok(client);
    }
    let client = build_client(policy)?;
    Ok(slot.get_or_init(|| client))
}

fn build_request(
    client: &Client,
    request: &HttpRequest,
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
    if let Some(body) = &request.body {
        builder = builder.body(body.clone());
    }
    if let Some(timeout_ms) = request.timeout_ms {
        builder = builder.timeout(Duration::from_millis(u64::from(timeout_ms)));
    }
    Ok(builder)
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
    let client = client(request.follow_redirects)?;
    let response = build_request(client, &request)?
        .send()
        .await
        .map_err(|error| NetError::from_reqwest(&error))?;

    let status = response.status().as_u16();
    let url = response.url().to_string();
    let headers = collect_headers(response.headers());
    let body = response
        .bytes()
        .await
        .map_err(|error| NetError::from_reqwest(&error))?
        .to_vec();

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
    let client = client(request.follow_redirects)?;
    let response = build_request(client, &request)?
        .send()
        .await
        .map_err(|error| NetError::from_reqwest(&error))?;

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

    let bytes_stream = response.bytes_stream();
    pin_mut!(bytes_stream);
    while let Some(chunk) = bytes_stream.next().await {
        let chunk = chunk.map_err(|error| NetError::from_reqwest(&error))?;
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

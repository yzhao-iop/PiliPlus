//! flutter_rust_bridge surface.
//!
//! Keep this module flat and boring: every public type here becomes Dart code
//! under `lib/src/rust/`, so complex enums and deep generics are avoided on
//! purpose (they would drag in freezed and build_runner).

use crate::error::NetError;
use crate::frb_generated::StreamSink;
use crate::{client, dns, requests};

/// One HTTP header. Repeated names are preserved.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HttpHeader {
    pub name: String,
    pub value: String,
}

/// One request. `body: None` means "no body" (not an empty body).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HttpRequest {
    /// HTTP method, e.g. "GET" or "POST".
    pub method: String,
    pub url: String,
    pub headers: Vec<HttpHeader>,
    pub body: Option<Vec<u8>>,
    /// Total request timeout in milliseconds; `None` uses the configured
    /// default (30s).
    pub timeout_ms: Option<u32>,
    /// Follow up to 10 redirects; `false` returns the 3xx response as-is.
    pub follow_redirects: bool,
    /// Id from [`next_request_id`], required by [`cancel_request`] and
    /// [`http_upload`].
    pub request_id: Option<u32>,
    /// Time limit for establishing the connection; `None` uses the configured
    /// default (10s).
    pub connect_timeout_ms: Option<u32>,
    /// Idle time allowed between response body chunks; `None` uses the
    /// configured default.
    pub receive_timeout_ms: Option<u32>,
    /// Idle time allowed between streaming upload chunks; `None` uses the
    /// configured default.
    pub send_timeout_ms: Option<u32>,
}

/// Transport configuration applied by [`set_config`]. `None` keeps the default.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct NetConfig {
    /// Manual proxy URL, e.g. `http://127.0.0.1:7890`; `None` uses reqwest's
    /// environment/system proxy lookup.
    pub proxy: Option<String>,
    /// Default total request timeout in milliseconds (default 30,000).
    pub timeout_ms: Option<u32>,
    /// Default connect timeout in milliseconds (default 10,000).
    pub connect_timeout_ms: Option<u32>,
    /// Default idle timeout between response chunks (default: disabled).
    pub receive_timeout_ms: Option<u32>,
    /// Default idle timeout between streaming upload chunks (default: disabled).
    pub send_timeout_ms: Option<u32>,
    /// Idle pooled connection timeout in milliseconds (default 90,000).
    pub pool_idle_timeout_ms: Option<u32>,
    /// Maximum idle connections kept per host; `None` uses reqwest's default.
    pub pool_max_idle_per_host: Option<u32>,
    /// TCP keepalive interval in milliseconds (default 60,000).
    pub tcp_keepalive_ms: Option<u32>,
}

/// One buffered response. `url` is the final URL after redirects.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HttpResponse {
    pub status: u16,
    pub headers: Vec<HttpHeader>,
    pub body: Vec<u8>,
    pub url: String,
}

/// Kind of a [`StreamEvent`].
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum StreamEventKind {
    /// Headers are available; `status`, `headers` and `url` are set.
    Start,
    /// One body chunk; only `data` is set.
    Chunk,
    /// Body finished; only `status` is set.
    Done,
}

/// One streaming event. Fields that do not apply to `kind` are empty.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StreamEvent {
    pub kind: StreamEventKind,
    pub status: u16,
    pub headers: Vec<HttpHeader>,
    pub data: Vec<u8>,
    pub url: String,
}

/// Performs one request and buffers the whole body.
pub async fn http_request(request: HttpRequest) -> Result<HttpResponse, NetError> {
    client::execute(request).await
}

/// Performs one request and forwards the body incrementally.
///
/// Errors (including HTTP transport failures) are reported through the sink
/// and terminate the Dart stream with an exception.
pub async fn http_stream(request: HttpRequest, sink: StreamSink<StreamEvent>) {
    let result = client::stream(request, |event| sink.add(event).is_ok()).await;
    if let Err(error) = result {
        // The Dart side may already be gone; there is nothing else to do.
        let _ = sink.add_error(error);
    }
}

/// Performs one request whose body is fed through [`upload_chunk`] and
/// [`upload_end`].
///
/// `request.request_id` must be opened with [`upload_begin`] and
/// `request.body` must be `None`. Response events use the same contract as
/// [`http_stream`].
pub async fn http_upload(request: HttpRequest, sink: StreamSink<StreamEvent>) {
    let result = client::stream_upload(request, |event| sink.add(event).is_ok()).await;
    if let Err(error) = result {
        let _ = sink.add_error(error);
    }
}

/// Allocates a fresh request id for `HttpRequest.request_id`.
#[flutter_rust_bridge::frb(sync)]
pub fn next_request_id() -> u32 {
    requests::next_request_id()
}

/// Cancels an in-flight request started with `request_id`.
///
/// Unknown or already finished ids are ignored. A cancel that arrives before
/// the request registers is remembered, so calling this from a `cancelFuture`
/// callback is safe.
#[flutter_rust_bridge::frb(sync)]
pub fn cancel_request(request_id: u32) {
    requests::cancel(request_id);
}

/// Replaces the transport configuration and drops pooled connections.
pub fn set_config(config: NetConfig) -> Result<(), NetError> {
    client::set_config(config)
}

/// Opens the upload channel for `request_id` before [`http_upload`] runs.
pub async fn upload_begin(request_id: u32) -> Result<(), NetError> {
    requests::upload_begin(request_id)
}

/// Queues one request body chunk; waits while the queue is full.
pub async fn upload_chunk(request_id: u32, data: Vec<u8>) -> Result<(), NetError> {
    requests::upload_chunk(request_id, data).await
}

/// Marks the request body complete; queued chunks are still delivered.
pub async fn upload_end(request_id: u32) -> Result<(), NetError> {
    requests::upload_end(request_id);
    Ok(())
}

/// Aborts the request body with a Dart-side error message.
pub async fn upload_fail(request_id: u32, message: String) -> Result<(), NetError> {
    requests::upload_fail(request_id, message).await
}

/// Resolves `host` through hickory, falling back to the platform resolver.
pub async fn resolve_host(host: String) -> Result<Vec<String>, NetError> {
    dns::resolve(&host).await
}

/// Identifies the native library.
#[flutter_rust_bridge::frb(sync)]
pub fn version() -> String {
    format!("pili_net {}", env!("CARGO_PKG_VERSION"))
}

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

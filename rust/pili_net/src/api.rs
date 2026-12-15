//! flutter_rust_bridge surface.
//!
//! Keep this module flat and boring: every public type here becomes Dart code
//! under `lib/src/rust/`, so complex enums and deep generics are avoided on
//! purpose (they would drag in freezed and build_runner).

use crate::error::NetError;
use crate::frb_generated::StreamSink;
use crate::{client, dns};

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
    /// Total request timeout in milliseconds; `None` uses the 30s default.
    pub timeout_ms: Option<u32>,
    /// Follow up to 10 redirects; `false` returns the 3xx response as-is.
    pub follow_redirects: bool,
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

/// Resolves `host` through hickory, falling back to the platform resolver.
pub async fn resolve_host(host: String) -> Result<Vec<String>, NetError> {
    dns::resolve(&host).await
}

/// Identifies the native library; used by the Phase 0 self-test.
#[flutter_rust_bridge::frb(sync)]
pub fn version() -> String {
    format!("pili_net {}", env!("CARGO_PKG_VERSION"))
}

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

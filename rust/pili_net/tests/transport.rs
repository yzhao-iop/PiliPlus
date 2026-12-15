//! Code-level transport tests.
//!
//! These run against a raw TCP mock server on 127.0.0.1, so the whole
//! reqwest + rustls + tokio stack is exercised without a device or network
//! access. Real-device checks live in the Phase 0 self-test instead.

use std::io::{self, Read, Write};
use std::net::{SocketAddr, TcpListener, TcpStream};
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex, PoisonError};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

use pili_net::api::{
    self, HttpHeader, HttpRequest, HttpResponse, NetConfig, StreamEvent, StreamEventKind,
};
use pili_net::runtime::runtime;

/// `set_config` and the client cache are process-global, so tests that touch
/// the transport must not run concurrently.
static TEST_LOCK: Mutex<()> = Mutex::new(());

fn test_guard() -> std::sync::MutexGuard<'static, ()> {
    TEST_LOCK.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Restores the default configuration when a test ends, even on panic.
struct ConfigGuard;

impl Drop for ConfigGuard {
    fn drop(&mut self) {
        let _ = pili_net::client::set_config(NetConfig::default());
    }
}

type Handler = dyn Fn(&MockRequest) -> MockResponse + Send + Sync;

#[derive(Debug, Clone)]
struct MockRequest {
    method: String,
    path: String,
    headers: Vec<(String, String)>,
    body: Vec<u8>,
}

impl MockRequest {
    fn header(&self, name: &str) -> Option<&str> {
        self.headers
            .iter()
            .find(|(key, _)| key.eq_ignore_ascii_case(name))
            .map(|(_, value)| value.as_str())
    }
}

#[derive(Debug, Clone)]
struct MockResponse {
    status: u16,
    headers: Vec<(String, String)>,
    body: Vec<u8>,
    /// Send the body as two chunked writes with this delay between them.
    chunk_delay: Option<Duration>,
    /// Accept the request and never answer (timeout tests).
    hang: bool,
    /// Close the connection without sending any response bytes.
    abort: bool,
}

impl MockResponse {
    fn ok(body: impl Into<Vec<u8>>) -> Self {
        Self {
            status: 200,
            headers: Vec::new(),
            body: body.into(),
            chunk_delay: None,
            hang: false,
            abort: false,
        }
    }

    fn status(status: u16) -> Self {
        Self {
            status,
            ..Self::ok(Vec::new())
        }
    }

    fn with_header(mut self, name: &str, value: &str) -> Self {
        self.headers.push((name.to_owned(), value.to_owned()));
        self
    }
}

struct MockServer {
    addr: SocketAddr,
    stop: Arc<AtomicBool>,
    thread: Option<JoinHandle<()>>,
}

impl MockServer {
    fn start(handler: impl Fn(&MockRequest) -> MockResponse + Send + Sync + 'static) -> Self {
        let listener = TcpListener::bind("127.0.0.1:0").expect("bind mock server");
        listener
            .set_nonblocking(true)
            .expect("nonblocking listener");
        let addr = listener.local_addr().expect("mock server address");
        let stop = Arc::new(AtomicBool::new(false));
        let handler = Arc::new(handler);

        let thread = {
            let stop = stop.clone();
            std::thread::spawn(move || {
                while !stop.load(Ordering::Relaxed) {
                    match listener.accept() {
                        Ok((stream, _)) => {
                            let handler = handler.clone();
                            std::thread::spawn(move || {
                                let _ = handle_connection(stream, &*handler);
                            });
                        }
                        Err(error) if error.kind() == io::ErrorKind::WouldBlock => {
                            std::thread::sleep(Duration::from_millis(5));
                        }
                        Err(_) => break,
                    }
                }
            })
        };

        Self {
            addr,
            stop,
            thread: Some(thread),
        }
    }

    fn url(&self, path: &str) -> String {
        format!("http://{}{}", self.addr, path)
    }
}

impl Drop for MockServer {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

fn handle_connection(mut stream: TcpStream, handler: &Handler) -> io::Result<()> {
    let request = read_request(&mut stream)?;
    let response = handler(&request);
    if response.abort {
        return Ok(());
    }
    if response.hang {
        std::thread::sleep(Duration::from_secs(10));
        return Ok(());
    }
    write_response(&mut stream, &response)
}

fn read_request(stream: &mut TcpStream) -> io::Result<MockRequest> {
    stream.set_read_timeout(Some(Duration::from_secs(5)))?;
    let mut buffer = Vec::new();
    let mut chunk = [0u8; 1024];

    let header_end = loop {
        if let Some(position) = find(&buffer, b"\r\n\r\n") {
            break position;
        }
        let read = stream.read(&mut chunk)?;
        if read == 0 {
            return Err(io::Error::new(
                io::ErrorKind::UnexpectedEof,
                "connection closed while reading headers",
            ));
        }
        buffer.extend_from_slice(&chunk[..read]);
        if buffer.len() > 64 * 1024 {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                "headers too large",
            ));
        }
    };

    let head = String::from_utf8_lossy(&buffer[..header_end]).into_owned();
    let mut lines = head.split("\r\n");
    let mut request_line = lines.next().unwrap_or_default().split_whitespace();
    let method = request_line.next().unwrap_or_default().to_owned();
    let path = request_line.next().unwrap_or_default().to_owned();

    let mut headers = Vec::new();
    let mut content_length = 0usize;
    let mut chunked = false;
    for line in lines {
        let Some((name, value)) = line.split_once(':') else {
            continue;
        };
        let name = name.trim().to_ascii_lowercase();
        let value = value.trim().to_owned();
        if name == "content-length" {
            content_length = value.parse().unwrap_or(0);
        }
        if name == "transfer-encoding" && value.to_ascii_lowercase().contains("chunked") {
            chunked = true;
        }
        headers.push((name, value));
    }

    let leftover = buffer[header_end + 4..].to_vec();
    let body = if chunked {
        read_chunked_body(stream, leftover)?
    } else {
        let mut body = leftover;
        while body.len() < content_length {
            let read = stream.read(&mut chunk)?;
            if read == 0 {
                break;
            }
            body.extend_from_slice(&chunk[..read]);
        }
        body.truncate(content_length);
        body
    };

    Ok(MockRequest {
        method,
        path,
        headers,
        body,
    })
}

fn read_chunked_body(stream: &mut TcpStream, initial: Vec<u8>) -> io::Result<Vec<u8>> {
    let mut buffer = initial;
    let mut position = 0usize;
    let mut body = Vec::new();
    let mut chunk = [0u8; 1024];
    loop {
        let line_end = loop {
            if let Some(offset) = find(&buffer[position..], b"\r\n") {
                break position + offset;
            }
            read_more(stream, &mut buffer, &mut chunk)?;
        };
        let line = String::from_utf8_lossy(&buffer[position..line_end]).into_owned();
        let size_text = line.split(';').next().unwrap_or_default().trim();
        let size = usize::from_str_radix(size_text, 16).map_err(|_| {
            io::Error::new(
                io::ErrorKind::InvalidData,
                format!("invalid chunk size {line:?}"),
            )
        })?;
        position = line_end + 2;
        if size == 0 {
            break;
        }
        while buffer.len() < position + size + 2 {
            read_more(stream, &mut buffer, &mut chunk)?;
        }
        body.extend_from_slice(&buffer[position..position + size]);
        position += size + 2;
    }
    Ok(body)
}

fn read_more(stream: &mut TcpStream, buffer: &mut Vec<u8>, chunk: &mut [u8]) -> io::Result<()> {
    let read = stream.read(chunk)?;
    if read == 0 {
        return Err(io::Error::new(
            io::ErrorKind::UnexpectedEof,
            "connection closed while reading request body",
        ));
    }
    buffer.extend_from_slice(&chunk[..read]);
    Ok(())
}

fn write_response(stream: &mut TcpStream, response: &MockResponse) -> io::Result<()> {
    let reason = match response.status {
        200 => "OK",
        302 => "Found",
        404 => "Not Found",
        _ => "OK",
    };
    let mut head = format!("HTTP/1.1 {} {}\r\n", response.status, reason);
    for (name, value) in &response.headers {
        head.push_str(&format!("{name}: {value}\r\n"));
    }

    if let Some(delay) = response.chunk_delay {
        head.push_str("Transfer-Encoding: chunked\r\nConnection: close\r\n\r\n");
        stream.write_all(head.as_bytes())?;
        stream.flush()?;

        let split = response.body.len() / 2;
        for chunk in [&response.body[..split], &response.body[split..]] {
            if chunk.is_empty() {
                continue;
            }
            stream.write_all(format!("{:x}\r\n", chunk.len()).as_bytes())?;
            stream.write_all(chunk)?;
            stream.write_all(b"\r\n")?;
            stream.flush()?;
            std::thread::sleep(delay);
        }
        stream.write_all(b"0\r\n\r\n")?;
    } else {
        if !response
            .headers
            .iter()
            .any(|(name, _)| name.eq_ignore_ascii_case("content-length"))
        {
            head.push_str(&format!("Content-Length: {}\r\n", response.body.len()));
        }
        head.push_str("Connection: close\r\n\r\n");
        stream.write_all(head.as_bytes())?;
        stream.write_all(&response.body)?;
    }
    stream.flush()
}

fn find(haystack: &[u8], needle: &[u8]) -> Option<usize> {
    haystack
        .windows(needle.len())
        .position(|window| window == needle)
}

fn request(method: &str, url: String, body: Option<Vec<u8>>) -> HttpRequest {
    HttpRequest {
        method: method.to_owned(),
        url,
        headers: Vec::new(),
        body,
        timeout_ms: Some(5_000),
        follow_redirects: true,
        request_id: None,
        connect_timeout_ms: None,
        receive_timeout_ms: None,
        send_timeout_ms: None,
    }
}

fn run_get(server: &MockServer, path: &str) -> HttpResponse {
    runtime()
        .block_on(api::http_request(request("GET", server.url(path), None)))
        .expect("GET should succeed")
}

#[test]
fn get_returns_status_headers_and_body() {
    let _test = test_guard();
    let seen = Arc::new(Mutex::new(Vec::new()));
    let server = {
        let seen = seen.clone();
        MockServer::start(move |request| {
            seen.lock().unwrap().push(request.clone());
            MockResponse::ok("hello rust").with_header("x-mock", "yes")
        })
    };

    let response = run_get(&server, "/hello");

    assert_eq!(response.status, 200);
    assert_eq!(response.body, b"hello rust");
    assert_eq!(response.url, server.url("/hello"));
    assert!(response
        .headers
        .iter()
        .any(|header| header.name.eq_ignore_ascii_case("x-mock") && header.value == "yes"));

    let seen = seen.lock().unwrap();
    assert_eq!(seen.len(), 1);
    assert_eq!(seen[0].method, "GET");
    assert_eq!(seen[0].path, "/hello");
    assert!(seen[0].header("user-agent").unwrap().contains("PiliPlus"));
}

#[test]
fn hostname_urls_use_the_custom_resolver() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse::ok("resolved via hostname"));
    let url = server
        .url("/hostname")
        .replacen("127.0.0.1", "localhost", 1);
    let response = runtime()
        .block_on(api::http_request(request("GET", url, None)))
        .expect("GET through resolver-backed hostname should succeed");
    assert_eq!(response.status, 200);
    assert_eq!(response.body, b"resolved via hostname");
}

#[test]
fn post_sends_body_and_headers() {
    let _test = test_guard();
    let seen = Arc::new(Mutex::new(Vec::new()));
    let server = {
        let seen = seen.clone();
        MockServer::start(move |request| {
            seen.lock().unwrap().push(request.clone());
            MockResponse::ok(request.body.clone())
        })
    };

    let mut http_request = request("POST", server.url("/echo"), Some(b"{\"a\":1}".to_vec()));
    http_request.headers = vec![
        HttpHeader {
            name: "content-type".to_owned(),
            value: "application/json".to_owned(),
        },
        HttpHeader {
            name: "x-test".to_owned(),
            value: "phase0".to_owned(),
        },
    ];

    let response = runtime()
        .block_on(api::http_request(http_request))
        .expect("POST should succeed");

    assert_eq!(response.status, 200);
    assert_eq!(response.body, b"{\"a\":1}");

    let seen = seen.lock().unwrap();
    assert_eq!(seen[0].method, "POST");
    assert_eq!(seen[0].body, b"{\"a\":1}");
    assert_eq!(seen[0].header("content-type"), Some("application/json"));
    assert_eq!(seen[0].header("x-test"), Some("phase0"));
}

#[test]
fn stream_delivers_chunks_incrementally() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse {
        chunk_delay: Some(Duration::from_millis(200)),
        ..MockResponse::ok("hello-stream")
    });

    let mut events: Vec<(StreamEventKind, Instant, Vec<u8>)> = Vec::new();
    runtime()
        .block_on(pili_net::client::stream(
            request("GET", server.url("/stream"), None),
            |event| {
                let data = event.data.clone();
                events.push((event.kind, Instant::now(), data));
                true
            },
        ))
        .expect("stream should succeed");

    let kinds: Vec<_> = events.iter().map(|(kind, _, _)| *kind).collect();
    assert_eq!(kinds.first(), Some(&StreamEventKind::Start));
    assert_eq!(kinds.last(), Some(&StreamEventKind::Done));

    let chunks: Vec<_> = events
        .iter()
        .filter(|(kind, _, _)| *kind == StreamEventKind::Chunk)
        .collect();
    assert!(
        chunks.len() >= 2,
        "expected at least two chunks, got {kinds:?}"
    );

    let body: Vec<u8> = chunks
        .iter()
        .flat_map(|(_, _, data)| data.clone())
        .collect();
    assert_eq!(body, b"hello-stream");

    let first_chunk = chunks[0].1;
    let done = events.last().unwrap().1;
    assert!(
        done.duration_since(first_chunk) >= Duration::from_millis(150),
        "chunks were not delivered incrementally"
    );
}

#[test]
fn timeout_reports_timeout_kind() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse {
        hang: true,
        ..MockResponse::ok(Vec::new())
    });

    let mut http_request = request("GET", server.url("/slow"), None);
    http_request.timeout_ms = Some(300);

    let started = Instant::now();
    let error = runtime()
        .block_on(api::http_request(http_request))
        .expect_err("request should time out");

    assert_eq!(error.kind, "timeout", "{error}");
    assert!(started.elapsed() < Duration::from_secs(5));
}

#[test]
fn redirect_is_followed_or_returned() {
    let _test = test_guard();
    let server = MockServer::start(|request| match request.path.as_str() {
        "/redirect" => MockResponse::status(302).with_header("location", "/final"),
        "/final" => MockResponse::ok("landed"),
        _ => MockResponse::status(404),
    });

    let followed = run_get(&server, "/redirect");
    assert_eq!(followed.status, 200);
    assert_eq!(followed.body, b"landed");
    assert!(followed.url.ends_with("/final"), "url was {}", followed.url);

    let mut no_follow = request("GET", server.url("/redirect"), None);
    no_follow.follow_redirects = false;
    let response = runtime()
        .block_on(api::http_request(no_follow))
        .expect("302 should be returned");
    assert_eq!(response.status, 302);
    assert!(response
        .headers
        .iter()
        .any(|header| header.name.eq_ignore_ascii_case("location") && header.value == "/final"));
}

#[test]
fn gzip_bodies_are_decoded() {
    let _test = test_guard();
    use flate2::write::GzEncoder;
    use flate2::Compression;

    let mut encoder = GzEncoder::new(Vec::new(), Compression::default());
    encoder.write_all(b"compressed payload").unwrap();
    let compressed = encoder.finish().unwrap();

    let server = MockServer::start(move |_| {
        MockResponse::ok(compressed.clone()).with_header("content-encoding", "gzip")
    });

    let mut http_request = request("GET", server.url("/gzip"), None);
    http_request.headers = vec![HttpHeader {
        name: "accept-encoding".to_owned(),
        value: "br,gzip".to_owned(),
    }];
    let response = runtime()
        .block_on(api::http_request(http_request))
        .expect("gzip GET should succeed");
    assert_eq!(response.status, 200);
    assert_eq!(response.body, b"compressed payload");
    assert!(
        !response
            .headers
            .iter()
            .any(|h| h.name.eq_ignore_ascii_case("content-encoding")),
        "content-encoding should be stripped after decompression"
    );
    assert!(
        !response
            .headers
            .iter()
            .any(|h| h.name.eq_ignore_ascii_case("content-length")),
        "content-length should be stripped after decompression"
    );
}

#[test]
fn truncated_body_is_an_error() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse {
        status: 200,
        headers: vec![("content-length".to_owned(), "10".to_owned())],
        body: b"abc".to_vec(),
        chunk_delay: None,
        hang: false,
        abort: false,
    });

    let result = runtime().block_on(pili_net::client::stream(
        request("GET", server.url("/truncated"), None),
        |_| true,
    ));

    let error = result.expect_err("truncated body should fail");
    assert_eq!(error.kind, "decode", "{error}");
}

#[test]
fn invalid_header_is_rejected_before_sending() {
    let _test = test_guard();
    let mut http_request = request("GET", "http://127.0.0.1:9/".to_owned(), None);
    http_request.headers = vec![HttpHeader {
        name: "bad header".to_owned(),
        value: "value".to_owned(),
    }];

    let error = runtime()
        .block_on(api::http_request(http_request))
        .expect_err("invalid header should fail");

    assert_eq!(error.kind, "invalidRequest");
}

#[test]
fn dns_resolves_localhost() {
    let _test = test_guard();
    let addresses = runtime()
        .block_on(api::resolve_host("localhost".to_owned()))
        .expect("localhost should resolve");

    assert!(
        addresses.iter().any(|ip| ip == "127.0.0.1" || ip == "::1"),
        "unexpected addresses: {addresses:?}"
    );
}

#[test]
fn version_is_reported() {
    let _test = test_guard();
    assert!(api::version().starts_with("pili_net "));
}

#[test]
fn stream_event_fields_are_consistent() {
    let _test = test_guard();
    // Guards the bridge contract: Start carries metadata, Chunk carries data.
    let server = MockServer::start(|_| MockResponse::ok("payload"));

    let mut events: Vec<StreamEvent> = Vec::new();
    runtime()
        .block_on(pili_net::client::stream(
            request("GET", server.url("/events"), None),
            |event| {
                events.push(event);
                true
            },
        ))
        .expect("stream should succeed");

    assert!(events.len() >= 3);
    assert_eq!(events[0].kind, StreamEventKind::Start);
    assert_eq!(events[0].status, 200);
    assert!(!events[0].url.is_empty());
    assert_eq!(events.last().unwrap().kind, StreamEventKind::Done);

    let body: Vec<u8> = events
        .iter()
        .filter(|event| event.kind == StreamEventKind::Chunk)
        .flat_map(|event| event.data.clone())
        .collect();
    assert_eq!(body, b"payload");
}

#[test]
fn cancel_aborts_in_flight_stream() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse {
        hang: true,
        ..MockResponse::ok(Vec::new())
    });
    let id = api::next_request_id();
    let mut http_request = request("GET", server.url("/cancel"), None);
    http_request.request_id = Some(id);
    http_request.timeout_ms = Some(5_000);

    let (result, elapsed) = runtime().block_on(async {
        let task =
            runtime().spawn(async move { pili_net::client::stream(http_request, |_| true).await });
        tokio::time::sleep(Duration::from_millis(150)).await;
        let started = Instant::now();
        api::cancel_request(id);
        let result = task.await.expect("stream task should not panic");
        (result, started.elapsed())
    });

    let error = result.expect_err("cancelled request should fail");
    assert_eq!(error.kind, "cancel", "{error}");
    assert!(elapsed < Duration::from_secs(2), "cancel took {elapsed:?}");
}

#[test]
fn cancel_before_request_starts_is_remembered() {
    let _test = test_guard();
    let seen = Arc::new(AtomicBool::new(false));
    let server = {
        let seen = seen.clone();
        MockServer::start(move |_| {
            seen.store(true, Ordering::SeqCst);
            MockResponse::ok("should not be reached")
        })
    };
    let id = api::next_request_id();
    api::cancel_request(id);

    let mut http_request = request("GET", server.url("/early-cancel"), None);
    http_request.request_id = Some(id);
    let error = runtime()
        .block_on(api::http_request(http_request))
        .expect_err("pre-cancelled request should fail");

    assert_eq!(error.kind, "cancel", "{error}");
    assert!(!seen.load(Ordering::SeqCst), "request reached the server");
}

#[test]
fn duplicate_in_flight_request_id_is_rejected() {
    let _test = test_guard();
    let started_server = Arc::new(AtomicBool::new(false));
    let server = {
        let started_server = started_server.clone();
        MockServer::start(move |_| {
            started_server.store(true, Ordering::SeqCst);
            MockResponse {
                hang: true,
                ..MockResponse::ok(Vec::new())
            }
        })
    };
    let id = api::next_request_id();
    let mut first = request("GET", server.url("/first"), None);
    first.request_id = Some(id);
    first.timeout_ms = Some(5_000);

    runtime().block_on(async {
        let task = runtime().spawn(async move { pili_net::client::stream(first, |_| true).await });
        let reached = tokio::time::timeout(Duration::from_secs(3), async {
            while !started_server.load(Ordering::SeqCst) {
                tokio::time::sleep(Duration::from_millis(10)).await;
            }
        })
        .await;
        assert!(reached.is_ok(), "first request never reached the server");

        let mut second = request("GET", server.url("/second"), None);
        second.request_id = Some(id);
        let error = api::http_request(second)
            .await
            .expect_err("duplicate id should be rejected");
        assert_eq!(error.kind, "invalidRequest", "{error}");

        api::cancel_request(id);
        let first_error = task
            .await
            .expect("first task should not panic")
            .expect_err("first request should be cancelled");
        assert_eq!(first_error.kind, "cancel", "{first_error}");
    });
}

#[test]
fn receive_timeout_reports_kind() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse {
        chunk_delay: Some(Duration::from_millis(600)),
        ..MockResponse::ok("hello-delayed-stream")
    });
    let mut http_request = request("GET", server.url("/receive-timeout"), None);
    http_request.timeout_ms = Some(5_000);
    http_request.receive_timeout_ms = Some(150);

    let started = Instant::now();
    let error = runtime()
        .block_on(api::http_request(http_request))
        .expect_err("receive timeout should fire");
    assert_eq!(error.kind, "receiveTimeout", "{error}");
    assert!(started.elapsed() < Duration::from_secs(3));
}

#[test]
fn receive_timeout_applies_to_stream() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse {
        chunk_delay: Some(Duration::from_millis(600)),
        ..MockResponse::ok("hello-delayed-stream")
    });
    let mut http_request = request("GET", server.url("/stream-receive-timeout"), None);
    http_request.request_id = Some(api::next_request_id());
    http_request.timeout_ms = Some(5_000);
    http_request.receive_timeout_ms = Some(150);

    let mut kinds = Vec::new();
    let error = runtime()
        .block_on(pili_net::client::stream(http_request, |event| {
            kinds.push(event.kind);
            true
        }))
        .expect_err("stream receive timeout should fire");
    assert_eq!(error.kind, "receiveTimeout", "{error}");
    assert_eq!(kinds.first(), Some(&StreamEventKind::Start));
}

#[test]
fn header_timeout_bounds_execute_and_stream() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse {
        hang: true,
        ..MockResponse::ok(Vec::new())
    });

    let mut buffered = request("GET", server.url("/header-timeout"), None);
    buffered.timeout_ms = Some(5_000);
    buffered.receive_timeout_ms = Some(150);
    let started = Instant::now();
    let error = runtime()
        .block_on(api::http_request(buffered))
        .expect_err("buffered request should time out waiting for headers");
    assert_eq!(error.kind, "receiveTimeout", "{error}");
    assert!(started.elapsed() < Duration::from_secs(3));

    let mut streamed = request("GET", server.url("/stream-header-timeout"), None);
    streamed.request_id = Some(api::next_request_id());
    streamed.timeout_ms = Some(5_000);
    streamed.receive_timeout_ms = Some(150);
    let mut kinds = Vec::new();
    let started = Instant::now();
    let error = runtime()
        .block_on(pili_net::client::stream(streamed, |event| {
            kinds.push(event.kind);
            true
        }))
        .expect_err("stream should time out waiting for headers");
    assert_eq!(error.kind, "receiveTimeout", "{error}");
    assert!(kinds.is_empty(), "no stream event should precede headers");
    assert!(started.elapsed() < Duration::from_secs(3));
}

#[test]
fn get_retries_once_after_header_timeout() {
    let _test = test_guard();
    let attempts = Arc::new(AtomicUsize::new(0));
    let server = {
        let attempts = attempts.clone();
        MockServer::start(move |_| {
            if attempts.fetch_add(1, Ordering::SeqCst) == 0 {
                MockResponse {
                    hang: true,
                    ..MockResponse::ok(Vec::new())
                }
            } else {
                MockResponse::ok("recovered after header timeout")
            }
        })
    };
    let mut http_request = request("GET", server.url("/retry-timeout"), None);
    http_request.timeout_ms = Some(5_000);
    http_request.receive_timeout_ms = Some(150);

    let response = runtime()
        .block_on(api::http_request(http_request))
        .expect("GET should retry once and recover");
    assert_eq!(response.status, 200);
    assert_eq!(response.body, b"recovered after header timeout");
    assert_eq!(attempts.load(Ordering::SeqCst), 2);
}

#[test]
fn get_retries_once_after_connection_close() {
    let _test = test_guard();
    let attempts = Arc::new(AtomicUsize::new(0));
    let server = {
        let attempts = attempts.clone();
        MockServer::start(move |_| {
            if attempts.fetch_add(1, Ordering::SeqCst) == 0 {
                MockResponse {
                    abort: true,
                    ..MockResponse::ok(Vec::new())
                }
            } else {
                MockResponse::ok("recovered after close")
            }
        })
    };

    let response = runtime()
        .block_on(api::http_request(request(
            "GET",
            server.url("/retry-close"),
            None,
        )))
        .expect("GET should retry once and recover");
    assert_eq!(response.status, 200);
    assert_eq!(response.body, b"recovered after close");
    assert_eq!(attempts.load(Ordering::SeqCst), 2);
}

#[test]
fn stream_retries_once_without_duplicate_start_events() {
    let _test = test_guard();
    let attempts = Arc::new(AtomicUsize::new(0));
    let server = {
        let attempts = attempts.clone();
        MockServer::start(move |_| {
            if attempts.fetch_add(1, Ordering::SeqCst) == 0 {
                MockResponse {
                    hang: true,
                    ..MockResponse::ok(Vec::new())
                }
            } else {
                MockResponse::ok("stream recovered")
            }
        })
    };
    let mut http_request = request("GET", server.url("/stream-retry"), None);
    http_request.request_id = Some(api::next_request_id());
    http_request.timeout_ms = Some(5_000);
    http_request.receive_timeout_ms = Some(150);

    let mut kinds = Vec::new();
    runtime()
        .block_on(pili_net::client::stream(http_request, |event| {
            kinds.push(event.kind);
            true
        }))
        .expect("stream GET should retry once and recover");
    assert_eq!(
        kinds,
        vec![
            StreamEventKind::Start,
            StreamEventKind::Chunk,
            StreamEventKind::Done
        ]
    );
    assert_eq!(attempts.load(Ordering::SeqCst), 2);
}

#[test]
fn post_is_not_retried_after_connection_close() {
    let _test = test_guard();
    let attempts = Arc::new(AtomicUsize::new(0));
    let server = {
        let attempts = attempts.clone();
        MockServer::start(move |_| {
            attempts.fetch_add(1, Ordering::SeqCst);
            MockResponse {
                abort: true,
                ..MockResponse::ok(Vec::new())
            }
        })
    };

    let error = runtime()
        .block_on(api::http_request(request(
            "POST",
            server.url("/no-retry-post"),
            Some(b"payload".to_vec()),
        )))
        .expect_err("POST should fail when the server closes");
    assert!(
        error.kind == "connectionError" || error.kind == "request",
        "unexpected kind: {error}"
    );
    assert_eq!(attempts.load(Ordering::SeqCst), 1);
}

#[test]
fn streaming_upload_sends_chunks_and_finishes() {
    let _test = test_guard();
    let seen = Arc::new(Mutex::new(Vec::new()));
    let server = {
        let seen = seen.clone();
        MockServer::start(move |request| {
            seen.lock().unwrap().push(request.clone());
            MockResponse::ok("uploaded")
        })
    };
    let id = api::next_request_id();
    let expected: Vec<u8> = (0..12u8)
        .flat_map(|index| vec![b'a' + index; 1024])
        .collect();

    runtime().block_on(async {
        api::upload_begin(id).await.expect("upload_begin");
        let mut http_request = request("POST", server.url("/upload"), None);
        http_request.request_id = Some(id);
        http_request.timeout_ms = Some(5_000);
        http_request.headers = vec![HttpHeader {
            name: "content-type".to_owned(),
            value: "application/octet-stream".to_owned(),
        }];

        let pump = runtime().spawn(async move {
            for index in 0..12u8 {
                api::upload_chunk(id, vec![b'a' + index; 1024])
                    .await
                    .expect("upload_chunk");
            }
            api::upload_end(id).await.expect("upload_end");
        });

        let result = pili_net::client::stream_upload(http_request, |_| true).await;
        pump.await.expect("pump should not panic");
        result.expect("upload should succeed");
    });

    let seen = seen.lock().unwrap();
    assert_eq!(seen.len(), 1);
    assert_eq!(seen[0].method, "POST");
    assert_eq!(seen[0].body, expected);
    assert_eq!(
        seen[0].header("content-type"),
        Some("application/octet-stream")
    );
    assert!(
        seen[0]
            .header("transfer-encoding")
            .is_some_and(|value| value.eq_ignore_ascii_case("chunked")),
        "expected a chunked request body"
    );
}

#[test]
fn streaming_upload_honors_explicit_content_length() {
    let _test = test_guard();
    let seen = Arc::new(Mutex::new(Vec::new()));
    let server = {
        let seen = seen.clone();
        MockServer::start(move |request| {
            seen.lock().unwrap().push(request.clone());
            MockResponse::ok("uploaded")
        })
    };
    let id = api::next_request_id();
    let expected = vec![b'z'; 4096];

    runtime().block_on(async {
        api::upload_begin(id).await.expect("upload_begin");
        let mut http_request = request("POST", server.url("/upload-length"), None);
        http_request.request_id = Some(id);
        http_request.timeout_ms = Some(5_000);
        http_request.headers = vec![
            HttpHeader {
                name: "content-type".to_owned(),
                value: "application/json".to_owned(),
            },
            HttpHeader {
                name: "content-length".to_owned(),
                value: expected.len().to_string(),
            },
        ];

        let pump = runtime().spawn({
            let expected = expected.clone();
            async move {
                for chunk in expected.chunks(1024) {
                    api::upload_chunk(id, chunk.to_vec())
                        .await
                        .expect("upload_chunk");
                }
                api::upload_end(id).await.expect("upload_end");
            }
        });

        let result = pili_net::client::stream_upload(http_request, |_| true).await;
        pump.await.expect("pump should not panic");
        result.expect("upload should succeed");
    });

    let seen = seen.lock().unwrap();
    assert_eq!(seen.len(), 1);
    assert_eq!(seen[0].body, expected);
    let content_length = expected.len().to_string();
    assert_eq!(
        seen[0].header("content-length"),
        Some(content_length.as_str())
    );
    assert!(
        !seen[0]
            .header("transfer-encoding")
            .is_some_and(|value| value.eq_ignore_ascii_case("chunked")),
        "explicit content-length should avoid chunked transfer encoding"
    );
}

#[test]
fn streaming_upload_longer_than_receive_timeout_succeeds() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse::ok("uploaded slowly"));

    let id = api::next_request_id();
    runtime().block_on(async {
        api::upload_begin(id).await.expect("upload_begin");
        let mut http_request = request("POST", server.url("/slow-upload"), None);
        http_request.request_id = Some(id);
        http_request.timeout_ms = Some(5_000);
        http_request.receive_timeout_ms = Some(50);
        http_request.send_timeout_ms = Some(5_000);

        let pump = runtime().spawn(async move {
            tokio::time::sleep(Duration::from_millis(200)).await;
            api::upload_chunk(id, b"payload".to_vec())
                .await
                .expect("upload_chunk");
            api::upload_end(id).await.expect("upload_end");
        });

        let result = pili_net::client::stream_upload(http_request, |_| true).await;
        pump.await.expect("pump should not panic");
        result.expect("upload taking longer than receive_timeout should still succeed");
    });
}

#[test]
fn send_timeout_reports_kind() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse {
        hang: true,
        ..MockResponse::ok(Vec::new())
    });
    let id = api::next_request_id();
    runtime().block_on(async {
        api::upload_begin(id).await.expect("upload_begin");
        let mut http_request = request("POST", server.url("/upload-timeout"), None);
        http_request.request_id = Some(id);
        http_request.timeout_ms = Some(5_000);
        http_request.send_timeout_ms = Some(150);

        let started = Instant::now();
        let error = pili_net::client::stream_upload(http_request, |_| true)
            .await
            .expect_err("send timeout should fire");
        assert_eq!(error.kind, "sendTimeout", "{error}");
        assert!(started.elapsed() < Duration::from_secs(3));
    });
}

#[test]
fn set_config_proxy_routes_requests() {
    let _test = test_guard();
    let seen = Arc::new(Mutex::new(Vec::new()));
    let proxy = {
        let seen = seen.clone();
        MockServer::start(move |request| {
            seen.lock().unwrap().push(request.clone());
            MockResponse::ok("via proxy")
        })
    };
    pili_net::client::set_config(NetConfig {
        proxy: Some(format!("http://{}", proxy.addr)),
        ..NetConfig::default()
    })
    .expect("valid proxy");
    let _reset = ConfigGuard;

    let response = runtime()
        .block_on(api::http_request(request(
            "GET",
            "http://proxy-target.invalid/path?q=1".to_owned(),
            None,
        )))
        .expect("proxied request should succeed");
    assert_eq!(response.status, 200);
    assert_eq!(response.body, b"via proxy");

    let seen = seen.lock().unwrap();
    assert_eq!(seen.len(), 1);
    assert_eq!(seen[0].path, "http://proxy-target.invalid/path?q=1");
}

#[test]
fn set_config_default_timeout_applies() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse {
        hang: true,
        ..MockResponse::ok(Vec::new())
    });
    pili_net::client::set_config(NetConfig {
        timeout_ms: Some(300),
        ..NetConfig::default()
    })
    .expect("valid config");
    let _reset = ConfigGuard;

    let mut http_request = request("GET", server.url("/config-timeout"), None);
    http_request.timeout_ms = None;
    let started = Instant::now();
    let error = runtime()
        .block_on(api::http_request(http_request))
        .expect_err("configured default timeout should fire");
    assert_eq!(error.kind, "timeout", "{error}");
    assert!(started.elapsed() < Duration::from_secs(3));
}

#[test]
fn set_config_rejects_invalid_proxy() {
    let _test = test_guard();
    let error = pili_net::client::set_config(NetConfig {
        proxy: Some("not a proxy url".to_owned()),
        ..NetConfig::default()
    })
    .expect_err("invalid proxy should be rejected");
    assert_eq!(error.kind, "invalidRequest", "{error}");
}

#[test]
fn connect_timeout_does_not_limit_response_wait() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse {
        hang: true,
        ..MockResponse::ok(Vec::new())
    });
    let mut http_request = request("GET", server.url("/slow-response"), None);
    http_request.timeout_ms = Some(300);
    http_request.connect_timeout_ms = Some(100);

    let started = Instant::now();
    let error = runtime()
        .block_on(api::http_request(http_request))
        .expect_err("request should hit the total timeout");
    assert_eq!(error.kind, "timeout", "{error}");
    assert!(
        started.elapsed() >= Duration::from_millis(200),
        "connect timeout was applied to the response wait"
    );
}

#[test]
fn upload_fail_aborts_request() {
    let _test = test_guard();
    let server = MockServer::start(|_| MockResponse::ok("should not be reached"));
    let id = api::next_request_id();
    runtime().block_on(async {
        api::upload_begin(id).await.expect("upload_begin");
        api::upload_fail(id, "dart side aborted".to_owned())
            .await
            .expect("upload_fail");
        let mut http_request = request("POST", server.url("/upload-fail"), None);
        http_request.request_id = Some(id);

        let error = pili_net::client::stream_upload(http_request, |_| true)
            .await
            .expect_err("failed upload body should abort the request");
        assert!(!error.kind.is_empty());

        let chunk_error = api::upload_chunk(id, b"late".to_vec())
            .await
            .expect_err("upload channel should be closed");
        assert_eq!(chunk_error.kind, "invalidRequest", "{chunk_error}");
    });
}

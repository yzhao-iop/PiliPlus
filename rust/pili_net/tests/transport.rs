//! Code-level transport tests.
//!
//! These run against a raw TCP mock server on 127.0.0.1, so the whole
//! reqwest + rustls + tokio stack is exercised without a device or network
//! access. Real-device checks live in the Phase 0 self-test instead.

use std::io::{self, Read, Write};
use std::net::{SocketAddr, TcpListener, TcpStream};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

use pili_net::api::{self, HttpHeader, HttpRequest, HttpResponse, StreamEvent, StreamEventKind};
use pili_net::runtime::runtime;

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
}

impl MockResponse {
    fn ok(body: impl Into<Vec<u8>>) -> Self {
        Self {
            status: 200,
            headers: Vec::new(),
            body: body.into(),
            chunk_delay: None,
            hang: false,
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
    for line in lines {
        let Some((name, value)) = line.split_once(':') else {
            continue;
        };
        let name = name.trim().to_ascii_lowercase();
        let value = value.trim().to_owned();
        if name == "content-length" {
            content_length = value.parse().unwrap_or(0);
        }
        headers.push((name, value));
    }

    let mut body = buffer[header_end + 4..].to_vec();
    while body.len() < content_length {
        let read = stream.read(&mut chunk)?;
        if read == 0 {
            break;
        }
        body.extend_from_slice(&chunk[..read]);
    }
    body.truncate(content_length);

    Ok(MockRequest {
        method,
        path,
        headers,
        body,
    })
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
    }
}

fn run_get(server: &MockServer, path: &str) -> HttpResponse {
    runtime()
        .block_on(api::http_request(request("GET", server.url(path), None)))
        .expect("GET should succeed")
}

#[test]
fn get_returns_status_headers_and_body() {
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
fn post_sends_body_and_headers() {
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
    use flate2::write::GzEncoder;
    use flate2::Compression;

    let mut encoder = GzEncoder::new(Vec::new(), Compression::default());
    encoder.write_all(b"compressed payload").unwrap();
    let compressed = encoder.finish().unwrap();

    let server = MockServer::start(move |_| {
        MockResponse::ok(compressed.clone()).with_header("content-encoding", "gzip")
    });

    let response = run_get(&server, "/gzip");
    assert_eq!(response.status, 200);
    assert_eq!(response.body, b"compressed payload");
}

#[test]
fn truncated_body_is_an_error() {
    let server = MockServer::start(|_| MockResponse {
        status: 200,
        headers: vec![("content-length".to_owned(), "10".to_owned())],
        body: b"abc".to_vec(),
        chunk_delay: None,
        hang: false,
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
    assert!(api::version().starts_with("pili_net "));
}

#[test]
fn stream_event_fields_are_consistent() {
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

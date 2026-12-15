//! Throwaway network benchmark for the Phase 0 transport.
//!
//! Runs against the real bilibili endpoints, so it needs internet access and
//! is not part of the crate's test suite.

use std::time::{Duration, Instant};

use pili_net::api::{HttpHeader, HttpRequest};
use pili_net::client;

fn request(url: &str) -> HttpRequest {
    HttpRequest {
        method: "GET".to_owned(),
        url: url.to_owned(),
        headers: vec![HttpHeader {
            name: "User-Agent".to_owned(),
            value: "PiliPlus/bench".to_owned(),
        }],
        body: None,
        timeout_ms: Some(10_000),
        follow_redirects: true,
        request_id: None,
        connect_timeout_ms: None,
        receive_timeout_ms: None,
        send_timeout_ms: None,
    }
}

fn stats(label: &str, mut samples: Vec<Duration>) {
    samples.sort();
    let n = samples.len();
    let at = |q: f64| samples[((n as f64 - 1.0) * q).round() as usize].as_secs_f64() * 1000.0;
    let mean = samples.iter().map(|d| d.as_secs_f64()).sum::<f64>() / n as f64 * 1000.0;
    println!(
        "{label}: n={n} mean={mean:.1}ms p50={:.1}ms p90={:.1}ms min={:.1}ms max={:.1}ms",
        at(0.5),
        at(0.9),
        at(0.0),
        at(1.0)
    );
}

#[tokio::main]
async fn main() {
    let small = "https://api.bilibili.com/x/web-interface/nav";
    let large = "https://www.bilibili.com/";

    let start = Instant::now();
    let response = client::execute(request(small)).await.expect("cold request");
    println!(
        "cold (dns+tcp+tls): {:.1}ms status={} bytes={}",
        start.elapsed().as_secs_f64() * 1000.0,
        response.status,
        response.body.len()
    );

    let mut samples = Vec::new();
    for _ in 0..30 {
        let start = Instant::now();
        let response = client::execute(request(small))
            .await
            .expect("small request");
        assert_eq!(response.status, 200);
        samples.push(start.elapsed());
    }
    stats("sequential small, pooled", samples);

    let mut samples = Vec::new();
    for _ in 0..3 {
        let start = Instant::now();
        let tasks = (0..10).map(|_| client::execute(request(small)));
        for response in futures_util::future::join_all(tasks).await {
            assert_eq!(response.expect("concurrent request").status, 200);
        }
        samples.push(start.elapsed());
    }
    stats("concurrent small x10, wall", samples);

    let mut samples = Vec::new();
    let mut bytes = 0;
    for _ in 0..5 {
        let start = Instant::now();
        let response = client::execute(request(large))
            .await
            .expect("large request");
        bytes = response.body.len();
        samples.push(start.elapsed());
    }
    stats(&format!("large body {bytes} B"), samples);

    let mut samples = Vec::new();
    for _ in 0..10 {
        let start = Instant::now();
        let addresses = pili_net::dns::resolve("api.bilibili.com")
            .await
            .expect("resolve");
        assert!(!addresses.is_empty());
        samples.push(start.elapsed());
    }
    stats("dns resolve (hickory/system)", samples);

    let start = Instant::now();
    let mut first_chunk = None;
    let mut bytes = 0;
    client::stream(request(large), |event| {
        if first_chunk.is_none() && !event.data.is_empty() {
            first_chunk = Some(start.elapsed());
        }
        bytes += event.data.len();
        true
    })
    .await
    .expect("stream");
    println!(
        "stream first chunk={:.1}ms total={:.1}ms bytes={bytes}",
        first_chunk.unwrap_or_default().as_secs_f64() * 1000.0,
        start.elapsed().as_secs_f64() * 1000.0
    );
}

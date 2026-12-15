//! Rust transport core for PiliPlus.
//!
//! The crate keeps transport concerns here: HTTP/1.1 + HTTP/2, TLS, streaming
//! bodies, request cancellation, staged timeouts and DNS live here, while
//! cookies, signing, retries and response parsing stay in Dart (see
//! docs/rust-network-core.md).
//!
//! [`api`] is the only module flutter_rust_bridge exposes to Dart. The rest
//! is implementation detail and is public only so integration tests can drive
//! the transport without going through the generated bridge.

pub mod api;
pub mod client;
pub mod dns;
pub mod error;
pub mod requests;
pub mod runtime;

mod frb_generated;

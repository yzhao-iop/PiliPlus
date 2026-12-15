use std::net::ToSocketAddrs;

#[cfg(not(target_os = "android"))]
use hickory_resolver::TokioResolver;

use crate::error::NetError;

/// Resolves `host` to IP strings.
///
/// hickory is tried first because Phase 1 will route reqwest through it for
/// DoH and per-request DNS control. On Android hickory's system-config path
/// needs the JVM context registered through `ndk-context`, so it is skipped
/// there for now and the platform resolver is used, which is exactly what
/// reqwest would have done.
pub async fn resolve(host: &str) -> Result<Vec<String>, NetError> {
    match resolve_with_hickory(host).await {
        Ok(addresses) if !addresses.is_empty() => Ok(addresses),
        Ok(_) => resolve_with_system(host, "hickory returned no addresses").await,
        Err(cause) => resolve_with_system(host, &cause).await,
    }
}

/// Android is handled separately on purpose: hickory's `builder_tokio()` reads
/// the system configuration through `ndk_context::android_context()`, which
/// aborts the process when the host app never registered the JVM context, and
/// with `panic = "abort"` that abort is a crash. It does not return an error,
/// so a fallback around the call cannot catch it. Phase 1 registers the
/// context when reqwest is routed through hickory.
#[cfg(target_os = "android")]
async fn resolve_with_hickory(_host: &str) -> Result<Vec<String>, String> {
    Err("hickory needs the JVM context on Android".to_owned())
}

#[cfg(not(target_os = "android"))]
async fn resolve_with_hickory(host: &str) -> Result<Vec<String>, String> {
    let resolver = TokioResolver::builder_tokio()
        .map_err(|error| format!("hickory config: {error}"))?
        .build()
        .map_err(|error| format!("hickory config: {error}"))?;
    let lookup = resolver
        .lookup_ip(host)
        .await
        .map_err(|error| format!("hickory lookup: {error}"))?;
    Ok(lookup.iter().map(|ip| ip.to_string()).collect())
}

/// `ToSocketAddrs` blocks, so it runs on the blocking pool instead of a worker.
async fn resolve_with_system(host: &str, cause: &str) -> Result<Vec<String>, NetError> {
    let host = host.to_owned();
    let cause = cause.to_owned();
    tokio::task::spawn_blocking(move || {
        let addresses = (host.as_str(), 0)
            .to_socket_addrs()
            .map_err(|error| NetError::dns(format!("{cause}; system resolver: {error}")))?
            .map(|address| address.ip().to_string())
            .collect::<Vec<_>>();

        if addresses.is_empty() {
            return Err(NetError::dns(format!(
                "{cause}; system resolver returned no addresses"
            )));
        }
        Ok(addresses)
    })
    .await
    .map_err(|error| NetError::dns(format!("system resolver task failed: {error}")))?
}

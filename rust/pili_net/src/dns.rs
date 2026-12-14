use std::net::ToSocketAddrs;

use hickory_resolver::TokioResolver;

use crate::error::NetError;

/// Resolves `host` to IP strings.
///
/// hickory is tried first because Phase 1 will route reqwest through it for
/// DoH and per-request DNS control. Android has no `/etc/resolv.conf`, so
/// `builder_tokio()` (or the lookup itself) may fail there; in that case the
/// platform resolver is used, which is exactly what reqwest would have done.
pub async fn resolve(host: &str) -> Result<Vec<String>, NetError> {
    match resolve_with_hickory(host).await {
        Ok(addresses) if !addresses.is_empty() => Ok(addresses),
        Ok(_) => resolve_with_system(host, "hickory returned no addresses").await,
        Err(cause) => resolve_with_system(host, &cause).await,
    }
}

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

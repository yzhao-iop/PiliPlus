use std::sync::OnceLock;

use tokio::runtime::{Builder, Runtime};

static RUNTIME: OnceLock<Runtime> = OnceLock::new();

/// Shared tokio runtime for work this crate schedules itself.
///
/// flutter_rust_bridge's generated handler spawns async bridge calls on a tokio
/// runtime it owns, so this one currently serves the integration tests and any
/// blocking helper (such as the system DNS fallback) that must not run on a
/// caller's thread. Two workers keep the Rust side from competing with
/// Flutter's UI and raster threads on mobile.
pub fn runtime() -> &'static Runtime {
    RUNTIME.get_or_init(|| {
        Builder::new_multi_thread()
            .worker_threads(2)
            .thread_name("pili-net")
            .enable_all()
            .build()
            .expect("failed to build the pili_net tokio runtime")
    })
}

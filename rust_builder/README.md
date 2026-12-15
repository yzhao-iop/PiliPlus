# pili_net builder

Flutter `ffiPlugin` package that cross-compiles `rust/pili_net` for Android
through [cargokit](https://github.com/irondash/cargokit). The crate itself is
built with the NDK version declared by `android/app/build.gradle.kts`
(`flutter.ndkVersion`) and the Rust targets are installed on demand.

The `cargokit/` directory is vendored from the flutter_rust_bridge 2.13.0
template so the build is reproducible; only `gradle/plugin.gradle` was patched
to accept both `android-36` and `36` from AGP.

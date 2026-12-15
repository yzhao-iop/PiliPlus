# Rust 网络内核 Phase 0 验证

对应 [rust-network-core.md](rust-network-core.md) 的 Phase 0: 立起 `rust/pili_net` 骨架,
打通 flutter_rust_bridge 代码生成与 cargokit 交叉编译, 新增独立的 Rust CI, 并产出一个
能跑通一次真实 GET, POST 与流式响应的 APK.

## 1. 交付内容

| 路径 | 说明 |
| --- | --- |
| `rust/pili_net/` | reqwest + rustls + hickory-resolver + tokio 的传输 crate |
| `rust/pili_net/tests/transport.rs` | 本地 mock server 上的 11 个传输测试 |
| `flutter_rust_bridge.yaml` | frb 配置, `rust_input: crate::api` |
| `lib/src/rust/` | 生成的 Dart 桥接 (由 CI 重新生成并格式化) |
| `rust_builder/` | FFI 插件, 内置 cargokit, Gradle 构建时自动交叉编译 |
| `lib/utils/rust_net_selftest.dart` | 受 `RUST_NET_SELFTEST` 控制的自测入口 (验收后已删除) |
| `.github/workflows/rust.yml` | 独立 Rust CI, 不需要 Flutter |
| `.github/workflows/rust_net_phase0.yml` | APK 构建, 体积与 16 KB 对齐测量 (验收后已删除) |
| `.github/rust_net/frb_generated.bootstrap.rs` | frb codegen 首次运行的临时引导 (验收后已删除) |

`lib/utils/rust_net_selftest.dart`, `.github/workflows/rust_net_phase0.yml` 与
`.github/rust_net/frb_generated.bootstrap.rs` 是 Phase 0 专用脚手架; 正常包名真机复测通过后
已全部删除, `lib/main.dart` 不再挂自测钩子, 正常构建只走 `build.yml`, Rust crate 的检查
仍由 `rust.yml` 负责. 下文对它们的描述保留作为已完成的记录.

### 1.1 桥接面

`api.rs` 只暴露四个普通 DTO 与一个错误类型, 刻意不用复杂枚举与泛型, 避免把 freezed 与
build_runner 拖进生成代码:

- `HttpRequest { method, url, headers, body, timeout_ms, follow_redirects }`
- `HttpResponse { status, headers, body, url }`
- `HttpHeader { name, value }`
- `StreamEvent { kind, status, headers, data, url }`, `kind` 为 `start / chunk / done`
- `NetError { kind, message }`, `kind` 的词表与 `DioExceptionType` 对齐
  (`timeout`, `connectionError`, `redirect`, `decode`, `request`, `invalidRequest`, `dns`, ...)

函数只有四个: `http_request`, `http_stream`, `resolve_host`, `version`.

### 1.2 传输层

- 两个静态 `reqwest::Client` (跟随 / 不跟随重定向): reqwest 的重定向策略是客户端级设置,
  这样按请求切换时不必每次建池.
- gzip 与 brotli 在 Rust 线程池解压, 不占 UI isolate, 这正是本项目的首要动机.
- 默认 30 s 总超时, 10 s 连接超时, 90 s 空闲连接回收, 60 s TCP keepalive; 单次请求可用
  `timeout_ms` 覆盖.
- `http_stream` 用 `bytes_stream()` 逐块回传, Dart 侧拿到的是 `Stream<StreamEvent>`.
- `resolve_host` 先走 hickory, 失败或返回空时在线程池上回退系统解析器.

## 2. 关键决策与取舍

| 决策 | 原因 |
| --- | --- |
| `rustls` + webpki-roots, 只开 ring provider | 与 reqwest 的 `rustls-tls-webpki-roots` 共用一套 feature, 体积最小; 系统根证书留到 Phase 1 再议 |
| `crate-type` 加 `rlib` | `tests/transport.rs` 需要链接 crate, `cdylib` 单独存在时没有 rlib |
| `panic = "abort"` | 计划里的体积预算按 abort 构建估算; 代价是 frb 的 catch_unwind 失效, Rust panic 会终止进程 |
| Android release 加 `force-unwind-tables=no` | x86_64 的原始 `.so` 超出 4 MiB; crate 是 abort 构建, 也没有 C++ 异常穿过 Rust 帧, `.eh_frame` 只剩体积. 保留帧指针, 崩溃报告仍能回溯. 只能写进 `CARGO_ENCODED_RUSTFLAGS`, 见下一行 |
| 补丁打在 cargokit 的 `android_environment.dart` | cargokit 给 Android 固定设置 `CARGO_ENCODED_RUSTFLAGS` (libgcc workaround 与 16 KB page size), 而 cargo 只要看到这个变量就**完全忽略** `.cargo/config.toml` 和 `--config` 里的 `target.*.rustflags`. 所以 `cargokit.yaml` 的 `extra_flags` 与仓库根 `.cargo/config.toml` 两条路都没生效, 必须把 flag 追加进这个变量 |
| `android.newDsl=false` | AGP 9 默认移除 legacy variant API, cargokit 的 `plugin.gradle` 仍用它挂接构建任务 |
| 补丁打在 cargokit 的 `cargokit.cmake` | Flutter 通过 `windows/flutter/ephemeral/.plugin_symlinks` 链接插件, 插件 CMakeLists 是经 junction 配置的. cargokit 用 `<源目录>/../../rust/pili_net` 拼 `CARGOKIT_MANIFEST_DIR`, 而 Windows 在跟随 junction 之前就按字面折叠 `..`, 路径落到不存在的 `.plugin_symlinks/rust/pili_net`. 让 `apply_cargokit` 接受绝对路径, Windows 侧改用 `CMAKE_SOURCE_DIR` (应用真实的 windows 目录) 拼出 manifest 路径; 不解析 junction 是因为 cargokit 自带的 `resolve_symlinks.ps1` 依赖 `LinkTarget`, CMake 调用的 Windows PowerShell 5.1 没有这个属性 |
| 桥接层不传请求 ID | Phase 0 不需要取消; Phase 1 的 Dio 适配器才需要 |
| `runtime.rs` 只服务测试 | frb 自己创建 tokio runtime 跑桥接调用, 我们的 runtime 留给阻塞回退与测试 |
| Android 上 DNS 不走 hickory | hickory 0.26 的 system-config 在 Android 上经 `ndk-context` 读系统配置, 宿主应用没注册 JVM context 时 `ndk_context::android_context()` 直接 abort 进程, 这不是能捕获的错误; frb 不注册这个 context, 真机第一次 `resolve_host` 就 SIGABRT. Phase 0 在 Android 上回落到平台解析器 (reqwest 默认路径), 注册 context 留给 Phase 1 |

## 3. 验证

### 3.1 代码级测试

`tests/transport.rs` 用裸 TCP 起 mock server, 覆盖:

1. GET 的状态码, 响应头, 响应体与默认 UA
2. POST 回显请求体与自定义头
3. 流式响应逐块到达 (首块与末块间隔 >= 150 ms)
4. 超时映射为 `timeout`
5. 跟随重定向与不跟随重定向
6. gzip 自动解压
7. 截断响应映射为 `decode`
8. 非法请求头映射为 `invalidRequest`
9. `resolve_host("localhost")`
10. `version()`
11. 流式事件字段一致性

CI 上的 `cargo fmt --check`, `cargo clippy -- -D warnings`, `cargo test --all-targets` 全部通过.
注意: `tests/transport.rs` 一开始被仓库根 `.gitignore` 的 Flutter `test*` 规则挡在提交之外,
CI 实际跑的是 0 个测试; 已在 commit `97105ce90` 把该目录重新包含进来并提交, 现在 CI 会跑满 11 个.

### 3.2 桌面与真机

同一份 crate 也接进了 cargokit 的 CMake 模块 (`rust_builder/windows/CMakeLists.txt`),
工作流的 `windows` 任务在 `windows-latest` 上构建完整桌面版, 打包
`build/windows/x64/runner/Release`, 然后直接运行一次: 自测把日志写到
`%TEMP%\piliplus_rustnet_selftest.txt` 并自行退出, 任务读取日志, 出现 `=fail` 即失败.
产物 `phase0-windows-x64` 也可以下载到本机双击运行, 用于没有手机时的验证.

真机路径: 安装 `PiliPlus_phase0_arm64-v8a.apk` (正常包名 `com.example.piliplus`, 用 `adb install -r`
原地覆盖安装; 分支版本号低于已装包时加 `-d`), 启动后自测结果会追加到应用临时目录下的
`piliplus_rustnet_selftest.txt`. release 包里 `debugPrint` 的 stdout 不会进 logcat, 所以
`adb logcat -d | grep RUSTNET_SELFTEST` 读不到; 在 Android 上该文件位于
`/data/user/0/com.example.piliplus/code_cache/`, release 包不能 `run-as`, 需要 root 读取.

## 4. 结果

### 4.1 构建

- `.github/workflows/rust.yml` (fmt / clippy / test) 在所有改动 Rust 代码的提交上全绿,
  在分支上手动触发的 run `49240659285` 也全绿.
- `.github/workflows/rust_net_phase0.yml` run `49237208165` (commit `d1d46bd38`) 两个任务都成功:
  `Windows desktop build` 构建完整桌面版并跑完自测, `Android dev APK` 构建三个 ABI 的 dev APK
  并通过体积与 16 KB 对齐门禁.
- 真机崩溃修复后 (commit `955f536e4`) 的 run `49244435914` 重新构建了三个 ABI 的 dev APK,
  `Android dev APK` 任务成功.
- 以上 run 建于工作流带 `--android-project-arg dev=1` 的时期, 产物包名是 `com.example.piliplus.dev`;
  当前工作流已移除该参数, 改产出正常包名 `com.example.piliplus` 的 APK, 与 `build.yml` 的 release 包一致.
- 移除 `dev` 参数后 (commit `ce0818c55`), 手动触发的 run `49474489452` (`ref main`,
  输入 `selftest=true`, `android=true`, `windows=false`) 成功: Android 任务构建三个 ABI 的
  正常包名 release APK 并通过体积与 16 KB 对齐门禁, 上传 `PiliPlus_phase0_arm64-v8a.apk`
  等 APK 产物与 `phase0-report`. 该 APK 的包名为 `com.example.piliplus`, `versionName=1.1.3`,
  `versionCode=1` (来自 `pubspec.yaml` 的 `1.1.3+1`).

### 4.2 真实请求

Windows 上跑的是同一份 `phase0-windows-x64` 产物, CI runner 与本机各一次, 全部通过:

```
[RUSTNET_SELFTEST] bridge=pili_net 0.1.0
[RUSTNET_SELFTEST] get status=200 bytes=259 url=https://api.bilibili.com/x/web-interface/nav
[RUSTNET_SELFTEST] post status=200 bytes=43 body={"code":0,"message":"OK","ttl":1,"data":{}}
[RUSTNET_SELFTEST] stream start status=200 url=https://m.bilibili.com/
[RUSTNET_SELFTEST] stream done status=200 chunks=43 bytes=148224 firstChunk=1054ms total=1247ms
[RUSTNET_SELFTEST] dns addresses=148.153.56.163,148.153.64.18,192.254.90.178,192.254.90.179
[RUSTNET_SELFTEST] RESULT get=ok post=ok stream=ok dns=ok
```

本机复跑 (同一产物, 网络路径不同, 流式响应被重定向到 `www.bilibili.com/index.html`):
`chunks=4 bytes=13016 firstChunk=270ms total=271ms`, `RESULT` 四项同样全 `ok`.
本机运行时自测结束后 `exit(0)` 会在引擎退出阶段触发一次段错误 (exit 139), 日志在崩溃前已完整写出;
这是测试钩子直接退出进程的写法, 不影响结果.

CPH2653 真机: dev APK (`com.example.piliplus.dev`) 安装并启动成功, 但第一次 `resolve_host`
就把进程打崩了:

```
F libc    : Fatal signal 6 (SIGABRT), code -1 (SI_QUEUE) in tid 21164 (tokio-rt-worker)
F DEBUG   : Abort message: 'android context was not initialized'
backtrace: #01..#12 全在 libpili_net.so
```

`dumpsys activity exit-info` 显示 `reason=5 (APP CRASH(NATIVE)) status=6`. 根因是 hickory 0.26
的 system-config 在 Android 上经 `ndk-context` 读系统 DNS 配置, 宿主应用没注册 JVM context 时
`ndk_context::android_context()` 直接 abort; release 是 `panic = "abort"`, 而且 abort 不是
错误返回值, 外层的 fallback 捕获不到. 修法是 Android 上跳过 hickory, 让 `resolve_host`
回落到平台解析器 (commit `955f536e4`), 重新构建的 run `49244435914` 成功.

复测: 手机恢复在线后, 安装 run `49343828137` 的 arm64 dev APK (设备上已有 versionCode 5810 的
1.1.3 release, dev 包名带 `.dev` 后缀与之共存), 启动后自测四项全部通过:

```
[RUSTNET_SELFTEST] start
[RUSTNET_SELFTEST] bridge=pili_net 0.1.0
[RUSTNET_SELFTEST] get status=200 bytes=259 url=https://api.bilibili.com/x/web-interface/nav body={"code":-101,"message":"账号未登录",...
[RUSTNET_SELFTEST] post status=200 bytes=43 body={"code":0,"message":"OK","ttl":1,"data":{}}
[RUSTNET_SELFTEST] stream start status=200 url=https://m.bilibili.com/
[RUSTNET_SELFTEST] stream done status=200 chunks=36 bytes=146066 firstChunk=594ms total=596ms
[RUSTNET_SELFTEST] dns addresses=117.23.60.14,106.118.30.8,117.23.60.12,117.23.60.13
[RUSTNET_SELFTEST] RESULT get=ok post=ok stream=ok dns=ok
```

`dns` 走的是 Android 平台解析器, 没有触发之前的 `ndk-context` abort; 应用启动和后续使用正常,
`dumpsys activity exit-info` 没有新的崩溃记录. 流式响应跟随重定向到了 `m.bilibili.com`,
首块 594 ms, 全程 596 ms, 36 块共 146,066 B.

读取方式: 这台机器上 release 包的 `debugPrint` 没有进入 logcat (整段 logcat 里没有自测行),
结果是从 `/data/user/0/com.example.piliplus.dev/code_cache/piliplus_rustnet_selftest.txt`
用 `su -c cat` 读出来的. 无 root 的设备需要在 debug 包里跑, 或者靠 logcat.

正常包名复测 (run `49474489452`, commit `ce0818c55`): 手机上原有 versionCode 5810 的 1.1.3
release (`com.example.piliplus`), 用 `adb install -r -d PiliPlus_phase0_arm64-v8a.apk` 原地覆盖
(本次 APK 的 versionCode 是 1, 低于已装版本, 需要 `-d`), 安装后版本为 `1.1.3` / versionCode 1.
清掉旧结果文件后从 `com.example.piliplus/.icon.Smoked75` (launcher alias, 指向 `.MainActivity`)
冷启动, 自测四项全部通过:

```
[RUSTNET_SELFTEST] start
[RUSTNET_SELFTEST] bridge=pili_net 0.1.0
[RUSTNET_SELFTEST] get status=200 bytes=259 url=https://api.bilibili.com/x/web-interface/nav body={"code":-101,"message":"账号未登录",...
[RUSTNET_SELFTEST] post status=200 bytes=43 body={"code":0,"message":"OK","ttl":1,"data":{}}
[RUSTNET_SELFTEST] stream start status=200 url=https://m.bilibili.com/
[RUSTNET_SELFTEST] stream done status=200 chunks=38 bytes=148181 firstChunk=447ms total=494ms
[RUSTNET_SELFTEST] dns addresses=106.118.30.5,117.23.60.14,117.23.60.15,117.23.60.13
[RUSTNET_SELFTEST] RESULT get=ok post=ok stream=ok dns=ok
```

结果文件在 `/data/user/0/com.example.piliplus/code_cache/piliplus_rustnet_selftest.txt`, 同样用
`su -c cat` 读取. `dumpsys activity exit-info` 只新增了 `PACKAGE UPDATED` 与 `FORCE STOP` 两条
正常记录, 没有 `APP CRASH` 或 ANR; 自测后应用保持前台, logcat 的 crash 缓冲区没有
`com.example.piliplus` 的条目.

不同网络环境复测 (2026-12-15 14:28-14:37 CST, 同一台 CPH2653, 复用 run `49474489452`
的自测 APK, 该 APK 在源码删除自测钩子之前构建): 手机日常配置带 Surfboard VPN, 应用 uid 的
路由走 `tun0`; 两种网络环境下 VPN 都保持连接. Wi-Fi 为 `YANTOO_5.0` (11ax, 5 GHz),
蜂窝为 LTE (`ctnet`).

- Wi-Fi 下冷启动 3 次, 全部 `RESULT get=ok post=ok stream=ok dns=ok`: 流式 `firstChunk`
  433-452 ms, `total` 438-474 ms, 36-38 块 / 146-148 KB; DNS 为 `117.23.60.14/.13/.15`
  与 `106.118.30.5`.
- 关闭 Wi-Fi 等蜂窝 `ctnet` 成为默认网络后冷启动 4 次, 全部通过: `firstChunk` 289-359 ms,
  `total` 327-402 ms, 37-43 块 / 146-148 KB; DNS 为 `106.118.30.6/.5/.7/.8`.
- Wi-Fi 关闭、网络切换的瞬间发起的那一次 (切换测试的 run 1): `get` / `post` / `stream` 都报
  `connectionError ... tls handshake eof`, `dns` 仍为 ok; 进程没有崩溃, 切换完成后重新启动
  即四项全过. selftest 本身不做重试.
- 清理后的正常构建 (commit `85bbd76be`, run `49478042193`, `1.1.3-85bbd76be+5833`):
  Wi-Fi 下冷启动能加载首页; 前台经历 Wi-Fi -> 蜂窝 15 s -> Wi-Fi 的切换后进程仍在、仍是前台
  页面, `dumpsys activity exit-info` 没有新崩溃, `code_cache` 下也不再生成自测结果文件.

无 VPN 对照 (同日 14:47-14:51 CST, 关闭 Surfboard 后重测, 确认没有 VPN network agent,
应用 uid 的路由直走 `wlan0` / `rmnet_data3`):

- Wi-Fi 直连 3 次冷启动全部通过: `firstChunk` 742 / 1423 / 389 ms,
  `total` 1075 / 1463 / 425 ms, 39-41 块 / 144-148 KB; DNS 为 `106.13.245.216` 等 4 个 IPv4 地址.
- LTE 直连 4 次冷启动全部通过: `firstChunk` 434 / 501 / 408 / 412 ms,
  `total` 467 / 541 / 448 / 457 ms, 40-45 块 / 146-148 KB; DNS 为 IPv6
  `240e:bf:b800:4300:1::12` - `::15`.
- 有 VPN 与无 VPN 的耗时差不能直接归因于 VPN: 两条路径的 DNS 应答与落到的 CDN 节点不同
  (IPv4 与 IPv6 地址也不同), 样本各只有 3-4 次; 能确定的是四种组合 (Wi-Fi / LTE x 有 / 无 VPN)
  下传输层都稳定返回 200, 无崩溃. 清理后构建在无 VPN 的 Wi-Fi 下冷启动同样正常加载首页.

### 4.3 每 ABI 体积

| ABI | `libpili_net.so` | APK 内压缩 | APK | LOAD align | 16 KB | < 4 MiB |
| --- | --- | --- | --- | --- | --- | --- |
| arm64-v8a | 2,743,792 | 1,393,160 | 33,413,330 | 0x4000 | 是 | 是 |
| armeabi-v7a | 1,933,684 | 1,056,979 | 33,151,316 | 0x1000 | 不适用 | 是 |
| x86_64 | 3,130,072 | 1,410,151 | 34,353,459 | 0x4000 | 是 | 是 |

数字取自 run `49474489452` (正常包名 APK) 的 `phase0-report`; `libpili_net.so` 大小与压缩大小
和 dev 包 run `49343828137` 相同, APK 大小只差几个字节. 该报告里 armeabi-v7a 的 `16 KB` 一栏
记 `no` (LOAD 对齐 0x1000), 工作流的 16 KB 门禁只检查 arm64-v8a 与 x86_64.
APK 里还有玻璃实现, 所以体积在 33-34 MB, 来自玻璃资源和图标, 不是 Rust 层.

预算按 4 MiB = 4,194,304 B 计, 三个 ABI 都远在预算内, 最大的是 x86_64 的 2.99 MiB.
`force-unwind-tables=no` 加 `force-frame-pointers=yes` 前后的对比 (DNS 修复前的代码):

- arm64-v8a: 3,939,264 -> 3,418,064 B, 减少 13.2%
- x86_64: 4,425,496 -> 3,952,936 B, 减少 10.7%, 从超预算回到预算内
- armeabi-v7a: 2,386,132 -> 2,445,172 B, 增加 2.5%; 压缩后 1,336,514 -> 1,332,713 B, 反而略小.
  ARM32 的 `.ARM.exidx` 本来就小, 去掉它省下的空间不如帧指针占得多, 但仍在预算内.

之后的 DNS 修复 (`955f536e4`) 让 hickory 的解析器在 Android 上不再可达, LTO 把它整个裁掉,
体积再降约 20%: arm64 3,418,064 -> 2,743,792 B, x86_64 3,952,936 -> 3,130,072 B,
armv7 2,445,172 -> 1,933,684 B. 这也是 Android 上不再需要 hickory 的额外收益.

### 4.4 网络性能

Phase 0 没有把性能基准列为交付项, 这里补一次基线, 用 `examples/netbench.rs` 在 WSL 的
x86_64 上打真实接口 (`https://api.bilibili.com/x/web-interface/nav`, 259 B), release 构建:

| 场景 | 结果 |
| --- | --- |
| 冷启动 (DNS + TCP + TLS) | 200.6 ms |
| 顺序小请求 30 次, 复用连接 | mean 94.6 ms, p50 90.5 ms, p90 117.5 ms |
| 并发 10 个, 墙钟 | mean 108.3 ms, p50 97.0 ms |
| 大响应 (bilibili 首页, 159,935 B) 5 次 | mean 152.5 ms, p50 150.3 ms |
| `resolve_host` 10 次 | mean 42.6 ms, p50 43.1 ms |
| 流式首页 | 首块 127.3 ms, 全程 155.7 ms |

同机 curl 对照: 冷连接 223–280 ms, 复用连接 86–127 ms. 复用连接后 pili_net 与 curl
在同一量级, 说明传输层没有额外开销, 90 ms 左右基本是 bilibili 服务端与网络 RTT 的成本.

目前生效的优化: 连接池复用 (冷 200 ms -> 复用 90 ms), gzip/brotli 解压, HTTP/2.
还没有做的: DNS 缓存 (hickory 每次 `resolve_host` 都是全量查询, 约 43 ms), DoH,
连接预热, 以及与现有 Dio 客户端在同机同网下的 A/B. 这些放到 Phase 1, 与第 5 节第 6 条
的基准一起做; 本机没有 Flutter 工具链, Dio 侧对比只能走 CI 或桌面构建.

## 5. Phase 1 起步建议

1. **先补取消与配置, 再写适配器.** `RustHttpAdapter` 的 `cancelFuture` 需要请求 ID 与
   取消句柄 (`tokio_util::sync::CancellationToken` 或 oneshot), `set_config` 需要代理,
   证书与连接池参数; 这两块定下来之前, 适配器只能覆盖 happy path.
2. **上传要单独的流式入口.** Phase 0 的 `body: Option<Vec<u8>>` 只能缓冲整个请求体,
   视频投稿等场景需要 frb 的字节流通道加 `Body::wrap_stream`.
3. **把 hickory 接进 reqwest.** Phase 0 只有 `resolve_host` 用 hickory, 真正的请求仍走
   `getaddrinfo`; Phase 1 要用 `ClientBuilder::dns_resolver` 换成 hickory, 才能拿到进程内
   缓存与 DoH. Android 上还要先注册 `ndk-context` (JNI VM 与 application context), 否则
   hickory 的 system-config 会直接 abort 进程; 可以在 Rust 侧从 frb 或 Dart 传入的
   `JNIEnv`/context 初始化, 注册一次即可.
4. **证书策略需要重新决策.** webpki-roots 不含用户证书, 抓包调试与自签证书会失败;
   若要维持现有 `badCertificateCallback` 语义, 需要 `rustls-native-certs` 加自定义
   `ServerCertVerifier`.
5. **错误映射放进 Dart.** Rust 只给 `kind` 与 `message`, `DioExceptionType` 的映射写在
   适配器里, 保持 Rust 与 Dio 解耦.
6. **性能基准与功能回归并行.** 同一批接口 (首页推荐, 动态, 评论, 搜索) 各跑 30 次, 记录
   TTFB, 总耗时, CPU 与内存; 大响应单独测解压耗时.
7. **重新审视 `panic = "abort"`.** 一旦 Rust 路径成为默认, 一个 panic 就是一次崩溃,
   届时应改回 unwind 并让 frb 把它转成 Dart 异常.
8. **网络切换时的连接失败要有重试.** 真机从 Wi-Fi 切到蜂窝的瞬间, 正在发起的请求会以
   `connectionError` (`tls handshake eof`) 失败, 传输层本身不重试; 适配器要正确归类这类
   错误, 由 Dio 的 `RetryInterceptor` 或适配器内的有限重试兜底, 并在网络变化时按需重建连接池.

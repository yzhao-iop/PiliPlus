# Rust 网络内核重构计划

本文是 PiliPlus 网络层向 Rust 内核迁移的设计与实施计划. 目标是在不改动业务代码的前提下, 用 Rust 替换 Dio 的传输层, 降低 Dart 侧 CPU 开销, 统一连接复用与 DNS/TLS 策略, 并为 HTTP/3 预留能力.

状态: Phase 0 已完成并合入 `fork/main`, 专用自测钩子与构建工作流已在验收后删除 (验证记录见 [rust-network-core-phase0.md](rust-network-core-phase0.md)); Phase 1 M1 (Rust 侧请求 ID 与取消, 分阶段超时, `set_config` 配置与手动代理, 流式上传及 mock server 测试) 与 M2 (Dart 侧 `RustHttpAdapter`, Android 实验开关, 手动代理与网络切换时的适配器重建, Rust 错误/取消映射) 已在 `feat/rust-net-phase1` 完成并通过 CI 构建, 已在 CPH2653 上完成 Wi-Fi 真机冒烟测试 (开关切换与冷启动, 首页刷新, 视频页/评论加载与播放), 开关默认关闭且仅在 Android 生效; 随后补充了弱网 DNS 与连接复用改进 (共享 TTL 缓存与并发单飞, 平台解析优先并在 350 ms 或失败后回退 DNSPod JSON DoH, 3 s 总截止, 失败时 1 h 内复用陈旧地址并 15 s 退避, `set_config`/网络切换重置解析器; 连接池空闲超时从 15 s 提高到 90 s), 并通过 Wi-Fi/LTE 下 API 复用与 22 个 CDN 主机的解析/测速及真机冒烟验证; 随后完成 CDN 自动选择与弱网传输保护: 新增默认的 `CDNService.auto` 选项, 由 `CdnSelector` 对 10 个实测较好的 CDN 主机使用固定测试视频发起 256 KiB range 探测 (单个 4 s 超时), 按有效吞吐选出当前网络签名下的最优主机并缓存 12 h, 网络变化或缓存过期时刷新, 首次探测成功前回退 `backupUrl`, 手动 CDN 列表跳过自动项且遵循 CDN 测速开关; Rust 侧为无请求体与缓冲请求增加响应头 `receive_timeout` 上限, 对无请求体 GET/HEAD 在响应开始前失败 (连接关闭, 超时或发送错误) 重试一次, 启用 HTTP/2 keepalive (30 s 间隔, 10 s 超时, 包含空闲连接), 流式上传保持仅受 `send_timeout` 约束; 已通过 6 项解析器测试, 31 项传输层测试, Rust CI (49502697814, 49502702981) 与 Android 构建 (49502711412), 并在 CPH2653 上验证自动选择 08c 后播放、冷启动复用缓存及构建 `1.1.3-593eda8bd+5843` 冒烟 (Rust 开关开启, 视频播放正常, 无 Flutter/原生错误); 补充移动网络 (Active network `MOBILE[LTE]`/ctnet, 状态栏 5G) 验证: Rust 开关开启时 Wi-Fi→移动网络切换后自动重测选中 `alio1` (1.2 MB/s, 缓存 `mobile`), LTE 冷启动复用缓存且视频正常播放, 同期 10 候选 256 KiB curl 对照中 `ali` 1.07 MiB/s、`hwb` 0.67、`alio1` 0.67、`08c` 0.31, 说明自动选择会按网络避开 Wi-Fi 最优但在 LTE 退化的主机; 恢复 Wi-Fi 后再次启动重测选中 `hwo1` (4.55 MB/s); Rust 开关关闭时同一路径选中 `08ct` (1.5 MB/s) 且恢复 Wi-Fi 后重测选中 `hwb` (3.7 MB/s). 随后补充发布构建可见的 `[CdnSelector]` 探测诊断日志 (`Pref.enableLog` 开启时通过 `debugPrint` 输出缓存加载, 网络变化, 探测开始, 各候选速度/耗时/字节/失败原因及最终选择), 通过 Android 构建 (49509228806), 在 CPH2653 最终构建 `1.1.3-68a1d5c37+5846` 上验证: 冷启动输出缓存加载日志且不重复探测, Wi-Fi→LTE 切换日志记录 10/10 候选成功 (0.639–1.288 MB/s, 194–390 ms) 并选中 `alib` 1.288 MB/s, 恢复 Wi-Fi 后记录 10/10 候选 (0.864–4.312 MB/s, 57–289 ms) 并选中 `alio1` 4.312 MB/s, 与 Hive 缓存一致且无 Flutter/原生错误. 随后完成 A 收尾与 D 增强: `CdnSelector` 每次探测的紧凑摘要 (网络签名, 胜出主机与速度, 各候选速度/耗时/字节/失败原因) 以 JSON 行持久化到有界的 `.pili_network_logs.json` (保留最近 60 条, 受 `Pref.enableLog` 控制), 现有日志页合并展示并支持复制与清空; 通过 `CdnSelector.revision` 在探测完成时实时刷新设置页 CDN 副标题, 播放器 CDN 菜单行与打开的 CDN 列表; DoH 在系统解析回退后并行竞速 DNSPod 与 AliDNS JSON 两个提供方, 配置手动代理时 DoH 经代理 CONNECT 转发, `resolve_host` 复用当前客户端解析器, Rust 客户端启用 HTTP/2 自适应流控窗口; 进入视频页前由 `NetworkPreconnect` 对 `api.bilibili.com` 发送 20 s 节流, 3 s 超时且不跟随重定向的 `HEAD` 请求, 预热 DNS/TCP/TLS 与连接池. 解析器测试 12 项 (11 项通过, 1 项真实网络 DoH 测试默认 ignored, WSL 实测通过) 与传输层测试 31 项通过, `cargo fmt --check`/`clippy -D warnings` 无告警; 在 WSL 本地构建 arm64 发布包 `1.1.3-21b298580+5850` (Flutter 3.47.9 与仓库补丁, Android SDK 37/NDK 28.2, Rust release LTO) 并在 CPH2653 上通过 `adb install -r` 原地安装验证 (Surfboard VPN 开启, 网络签名为 `vpn+wifi`/`mobile+vpn`): 冷启动在 `vpn+wifi` 重测 10/10 选中 `hwb` 3.482 MB/s 并写入一条网络日志摘要, 点击首页视频卡片捕获 `[NetworkPreconnect] api.bilibili.com status=301 elapsed=82ms`; 保持音视频设置页打开时关闭 Wi-Fi 切到 5G NR (`MOBILE[NR]`/ctnet), `connectivity vpn -> mobile+vpn`, 中止旧探测后 8/10 成功 (含 `ali` 响应头 4 s 超时与 `cos` 流错误) 选中 `hwo1` 0.913 MB/s, 设置页副标题无需重新进入即从 `hwb，3.5MB/s` 刷新为 `hwo1，0.9MB/s`; 恢复 Wi-Fi 后 10/10 选中 `ali` 2.838 MB/s, 副标题实时刷新为 `ali，2.8MB/s`, 两次切换的 Hive 缓存值与日志一致, `.pili_network_logs.json` 追加中止与完成摘要共 4 条且均可被日志页解析展示为 `CdnSelector` 条目, 日志页清空同时截断 `.pili_logs.json` 与 `.pili_network_logs.json`; 全程无崩溃日志且进程存活. 随后将本地提交推送到 fork 的 `feat/rust-net-phase1` 与 `main`, Rust CI (49537762547) 与 Android CI 构建 (49537784703) 均成功; 在 CPH2653 上安装 CI 构建 `1.1.3-069eada4e+5851` 验证: `vpn+wifi` 冷启动复用缓存 `ali` 2.838 MB/s 不重复探测, 首页视频卡片点击捕获 `[NetworkPreconnect] api.bilibili.com status=301 elapsed=150ms`, 音视频设置页保持前台再次切换 Wi-Fi→5G NR→Wi-Fi 时 `mobile+vpn` 下 8/10 选中 `hw_08h` 1.042 MB/s (`cos`/`coso1` 流错误), `vpn+wifi` 下 9/10 选中 `hwo1` 3.864 MB/s (`coso1` 流错误), 副标题实时刷新为 `08h，1.0MB/s` 与 `hwo1，3.9MB/s` 且 Hive 写入 `hw_08h`/1.041740/`mobile+vpn` 与 `hwo1`/3.864227/`vpn+wifi`, `.pili_network_logs.json` 从 4 条增至 7 条并在日志页合并展示, 无崩溃日志. HTTP/3 暂缓: reqwest 0.12 的 `http3` 特性需要 `reqwest_unstable` cfg 且只提供 prior-knowledge 模式, 实测 Bilibili API/CDN 域名未通告 Alt-Svc HTTP/3, 全局开启会导致不支持 H3 的请求失败; DoT 与按网络持久化 DNS 缓存同样留作后续可选. 评估: CDN 自动选择与 A/D 收尾功能达到可发布状态 (发布版提供 `[CdnSelector]` logcat 日志与有界应用内网络日志, CDN 副标题实时刷新, 视频页前 API 预连接), Rust 传输层优化仍建议保留默认关闭的实验开关并补充多设备/弱网验证; 已知非阻塞项包括单次 256 KiB 探测受网络波动影响, 每次最多约 2.5 MiB 探测流量, 以及 HTTP/3, DoT 与持久化 DNS 缓存未包含; 上述改动已作为 `1.1.4` 发布 (GitHub Release tag `1.1.4` 指向 `c6da9ab35`, 发布工作流 `49542501694` 成功, 产物为 3 个 Android APK 与未签名 iOS IPA; 发布前真机验证基于 CI 构建 `1.1.3-069eada4e+5851`, 发布提交相对该构建无代码差异, 仅更新版本号, 发布说明与文档状态行). 下文其余部分仍是后续阶段的设计与实施计划.

2026-12-17 默认启用与直播增强: 在 Android 上 Rust 网络内核改为默认开启 (`Pref.enableRustNet` 与设置开关默认值均为 `true`, 设置项标题去掉“实验”), `RustHttpAdapter` 在桥接初始化失败时自动回退到旧 Dio 适配器并标记 `unavailable`, 后续请求与适配器重载直接走旧栈并在 logcat 输出 `[RustNet] bridge init failed, falling back to legacy Dio`; `CdnSelector` 增加按网络签名持久化的排名缓存 (`cdnAutoCache`, 最多保留 8 个网络并兼容旧 `cdnAutoService`/`cdnAutoSpeed`/`cdnAutoMeasuredAt`/`cdnAutoNetwork` 键), 会话内记录失败主机, `failover()` 仅在自动模式下按测速排名、备用 URL 与候选列表选出下一个未失败主机并写入 `[CdnSelector]` 日志与网络日志, 测速流式接收在达到 256 KiB 后先完成再取消以避免误判流错误; `PlPlayerController` 新增播放健康看门狗 (每秒检查位置/缓冲进展, 直播 7 s、点播 10 s 无进展或直播非用户暂停 2 s 触发恢复, 8 s 冷却) 并在错误/直播完成事件走恢复流程, 视频页注册 `CdnSelector.failover` 处理器在自动模式下切换 CDN 后重建 `videoUrl`/`audioUrl` 或 durl EDL 并保留播放进度与 `playedTime`; 直播页新增 `LiveLineSelector` 对当前 codec 的 `urlInfo` 主机并发发送 128 KiB range GET (3 s 超时, 最少 512 B, 按房间/清晰度/codec/网络签名缓存 10 min), 进入直播间优先使用缓存或后台测速结果并切换到最快线路, 卡顿/错误/完成事件按测速排名后回退 API 顺序自动换线, 全部失败后重载直播间并显示“直播连接中断，正在自动重试”与 1/2/4/8/15 s 退避; 直播恢复同时监听网络变化 (700 ms debounce 后按 Wi-Fi/蜂窝默认画质重载) 与弹幕 WebSocket 关闭事件 (刷新 token 后指数退避重连, 15 s 稳定后重置次数); 新增直播自动清晰度 (设置项“直播自动清晰度”, `Pref.liveAutoQuality` 默认 `true`): 90 s 内至少 2 次卡顿自动降一级, 连续 3 min 播放进展稳定后尝试升回手动选择的清晰度上限, 自动降级后 5 min、升级失败后 10 min 不再升档, 手动切换清晰度/网络变化会重置策略; 弹幕屏蔽统一到直播间共享的 `blockKeywords`/`shieldUsers`, 聊天用户名点击菜单新增“加入黑名单”(本地屏蔽或登录账号确认) 与“屏蔽本直播间用户”, 弹幕屏蔽设置页实时共享房间列表并显示数量、UID 与空状态提示, 新增/移除关键词和用户立即更新规则并裁剪已有弹幕, 本地黑名单 (`GlobalData().blackMids`) 也参与 `isBlocked`; 直播页面右上角菜单与播放器菜单新增“弹幕屏蔽设置”, 页面菜单新增“切换直播线路”, 线路面板显示每条线路测速值与“自动测速并切换最快线路”, 手动点击线路调用 `selectLiveUrl` 切换, “直播 CDN 设置”支持自动选择与手动 Host (弹窗与浮层均提供“自动选择”). 单测新增 `test/utils/cdn_selector_test.dart` (6), `test/utils/live_line_selector_test.dart` (4), `test/utils/live_quality_policy_test.dart` (4) 全部通过; 全量 `flutter test` 为 114 passed / 2 既有失败 (`deleted_account_test.dart` 的 GStorage.setting 未初始化); 改动文件 `flutter analyze` 无新增问题. WSL profile arm64 构建 `1.1.4-profile+5900` (sha256 `b0145cd2348115c1d9aa8833ea420da7e9a8d27a81a4b9caaf974e3bd85b8f5b`) 已通过 `adb install -r` 安装到 CPH2653; 真机验证 (Wi-Fi 无 VPN, 网络签名 `wifi`): Rust 开关存储为 true 且启动无回退日志, 选择自动 CDN 后 10 个视频候选全部成功 (hwo1 1.603 MB/s, hw_08c 1.569, ali 1.082, cos 1.068, hw_08h 0.989, alib 0.978, hw_08ct 0.767, alio1 0.650, hwb 0.389, coso1 0.327), 冷启动日志显示 `cache restored network=wifi best=hwo1 speed=1.603 ranked=10` 且 `cdnAutoCache` 与 `.pili_network_logs.json` 已更新; 直播线路测速验证房间 26815357 (`cn-sdqd-cu-01-08` 0.365 MB/s 快于 `d1--cn-gotcha07b` 0.166) 与 27632810 (`d1--cn-gotcha04` 0.375 MB/s 快于 `d1--cn-gotcha04b` 0.332), 直播线路面板显示速度与选中标记并成功手动切换线路及“自动测速并切换最快线路” (二次测速 `cn-sdqd-cu-01-14` 0.256 MB/s 快于 `d1--cn-gotcha04b` 0.123); 弹幕屏蔽页显示关键词 (12) / 用户 (11) 计数与 UID, 点击聊天用户名菜单显示“加入黑名单/屏蔽本直播间用户”且黑名单弹窗含本地屏蔽/取消/确认, 直播 CDN 设置浮层提供“自动选择”按钮; 真机操作未修改账号规则或黑名单内容. 未在真机上人为制造卡顿/断网验证自动换线与退避重试, 相关路径由单测与代码审查覆盖.

## 1. 背景

当前网络层是 Dio + 平台 socket 的组合:

| 组件 | 实现 | 位置 |
| --- | --- | --- |
| 请求门面 | `Request` 单例, get/post/download 包装 | `lib/http/init.dart` |
| HTTP/1.1 传输 | `IOHttpClientAdapter` + `dart:io HttpClient` | `lib/http/init.dart` |
| HTTP/2 传输 | `dio_http2_adapter` + 纯 Dart `http2` 包, 默认关闭 | `lib/http/init.dart`, `pubspec.yaml` |
| 重试 | `RetryInterceptor`, 线性退避 | `lib/http/retry_interceptor.dart` |
| 签名 | `AppSign`, 参数排序后 md5 | `lib/utils/app_sign.dart` |
| Cookie | `AccountManager` 拦截器 + `LoginUtils.setWebCookie` | `lib/http/init.dart` |
| 解压 | 纯 Dart brotli/gzip 解码 | `lib/http/init.dart` |
| API 模块 | 22 个模块, 约 1 万行, 全部走 `Request()` | `lib/http/*.dart` |
| 直播弹幕 | `web_socket_channel` | `lib/tcp/live.dart` |
| 图片 | `cached_network_image_ce` (Flutter 自带 NetworkImage) | 不经过 Dio |
| 下载 | Dio 流式下载 | `lib/http/download.dart` |

这套栈能工作, 但有四个结构性问题:

1. **解压占用 UI isolate**: brotli 是纯 Dart 实现, 动态/评论这类几百 KB 到数 MB 的响应在 UI isolate 上解压, 直接表现为掉帧. 这是当前最可测量的性能损失.
2. **HTTP/2 不可用**: 纯 Dart `http2` 包性能与健壮性有限, 所以默认关闭 (`Pref.enableHttp2` 默认 false), 多路复用能力实际闲置.
3. **没有 HTTP/3**: 移动网络下 QUIC 对弱网/切换网络的收益明显, 现有栈无法支持.
4. **DNS/TLS/连接池策略分散**: 没有自定义 DNS 与 DoH; TLS 会话缓存、ALPN、代理行为由 `dart:io` 固定, 网络切换只有 iOS 做了适配器重建.

## 2. 目标与非目标

### 目标

- **性能**: 主要列表页 API 总耗时 P50 降低 10% 以上; 大响应解压的 CPU 占用相对纯 Dart brotli 降低 50% 以上.
- **协议**: 支持 HTTP/2 (默认开启) 与 HTTP/3 (实验开关).
- **DNS**: 支持系统 DNS 与可选 DoH, 解析结果进程内缓存.
- **稳定性**: 请求失败率与崩溃率不高于现有基线; 网络切换后可自动恢复.
- **零侵入**: `lib/http/*.dart` 的 1 万行 API 模块与拦截器不改动, `Request` 门面签名不变.
- **可回退**: 一个设置开关即可退回现有 Dio 原生栈.

### 非目标 (首期)

- 不把签名, Cookie, 重试, 业务解析搬进 Rust. 这些留在 Dart, Rust 只做传输.
- 不接管图片与视频流. Flutter 引擎的图片解码与播放器有各自的网络栈, 强行统一收益低, 风险高.
- 不做 WebSocket. 直播弹幕 (`lib/tcp/live.dart`) 二期再评估.
- 不覆盖 Web. 本项目没有 Web 端.

## 3. 总体方案

**在 Dio 适配器层替换传输, Rust 作为 `HttpClientAdapter` 的实现.**

```
lib/http/*.dart  (22 个 API 模块, 不改)
        |
     Request / Dio  (拦截器: Cookie, 签名, 重试, 日志)
        |
  RustHttpAdapter  (Dart, 新增)
        |  flutter_rust_bridge
  pili_net crate   (Rust: reqwest + rustls + hickory + brotli)
        |
   tokio runtime
```

选适配器层而不是整体重写的原因:

- 1 万行 API 模块, 拦截器链, 错误语义 (`DioException` → `Response(data: {'message': ...})`) 全部不动, 迁移面只有 `init.dart` 里创建 adapter 的几行.
- 灰度与回退成本最低: 设置开关控制用哪个 adapter, 出问题用户可自行切回.
- 与现有功能天然兼容: Cookie 注入, 签名, 重试, 取消, 流式下载都发生在 Dio 层, Rust 只需正确实现 HTTP 语义.

### 3.1 Dart 侧

新增 `lib/http/rust_http_adapter.dart`:

```dart
class RustHttpAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final id = await rustNet.startRequest(/* 由 options 构造 BridgeRequest */);
    cancelFuture?.whenComplete(() => rustNet.cancel(id));
    final events = rustNet.responseEvents(id); // Stream<ResponseEvent>
    // 首个 Headers 事件决定 statusCode/headers, 之后 Bytes 事件组成 body 流
  }

  @override
  void close({bool force = false}) => rustNet.closePool(force: force);
}
```

映射关系:

- `RequestOptions.method/uri/headers/data` → `BridgeRequest`.
- `connectTimeout/receiveTimeout/sendTimeout` → Rust 超时参数.
- `followRedirects/maxRedirects` → Rust 重定向策略, 最终 URL 与重定向链回传.
- `validateStatus` 仍由 Dio 判断, Rust 只回传状态码.
- `cancelFuture` → `cancel(requestId)`, Rust 侧 abort 任务.
- 错误: Rust 的 error kind 映射为 `DioExceptionType.connectionTimeout / sendTimeout / receiveTimeout / badResponse / connectionError / cancel / unknown`.
- 流式请求体 (上传): `requestStream` 通过 frb 的字节流通道送入 Rust.

非 Android/iOS 平台或开关关闭时, 回退现有 `IOHttpClientAdapter`/`Http2Adapter`, 不做能力探测.

### 3.2 Rust 侧

新增 `rust/pili_net/` crate, 由 flutter_rust_bridge v2 生成桥接代码.

```
rust/pili_net/src/
  api.rs         // frb 暴露的接口: start_request, cancel, close_pool, set_config
  request.rs     // BridgeRequest -> reqwest::Request
  response.rs    // 响应事件流: Headers / Bytes / End / Error
  client.rs      // 连接池, 超时, 代理, 证书, HTTP/2/3 配置
  dns.rs         // hickory-resolver, 系统 DNS + DoH
  error.rs       // 错误分类
  runtime.rs     // tokio runtime 生命周期
```

技术选型:

| 能力 | 选型 | 说明 |
| --- | --- | --- |
| HTTP | `reqwest 0.12` (hyper 1.x) | HTTP/1.1, HTTP/2 默认, HTTP/3 实验 feature |
| TLS | `rustls` + `rustls-native-certs` | 使用系统根证书; 自定义证书校验以支持现有 `badCertificateCallback` 语义 |
| DNS | `hickory-resolver` | 系统 DNS + DoH (可选), 进程内缓存 |
| 解压 | `reqwest` 内置 gzip/brotli | 解压发生在 Rust 线程池, 不占 UI isolate |
| 异步 | `tokio` (multi-thread, 2-4 worker) | 限制 worker 数, 避免与 Flutter 抢核 |
| 桥接 | `flutter_rust_bridge 2.x` + `cargokit` | Android/iOS 自动交叉编译 |

Rust 不处理 Cookie (Dio 拦截器已注入 `Cookie` 头), 不处理签名, 不解析业务 JSON.

### 3.3 配置项

`set_config` 一次性下发, 变更时重建连接池:

- 代理: 系统代理 (桌面) 或手动配置 (移动端), 对应现有 `findProxy`.
- 证书: 是否允许用户证书/自签名 (对应 `badCertificateCallback`).
- HTTP/2 开关, HTTP/3 实验开关.
- 连接池: 每 host 最大空闲连接, idle timeout (对齐现有 15s).
- DNS: 系统 / DoH 地址.
- 超时默认值 (仍以每次请求的 `RequestOptions` 为准).

## 4. 分阶段实施

### Phase 0 - 技术验证 (1-2 周)

- 搭 `rust/pili_net` 骨架与 frb 代码生成, 跑通 Android arm64 上的一次 GET/POST 与流式响应.
- 验证 cargokit 与现有 `android/app/build.gradle.kts` (AGP 9, Kotlin 2.x) 兼容; 确认 16 KB page size 链接参数.
- 产出 APK, 记录每 ABI 的二进制增量.
- 退出标准: CI 能构建; 真机请求成功; 二进制增量 < 4 MB/ABI.

### Phase 1 - Android 适配器 (2-3 周)

- 实现 `RustHttpAdapter`, 覆盖 `lib/http` 全部调用形态: 普通 get/post, 流式下载, 上传, 取消.
- 错误映射, 超时, 代理, 证书, 重定向.
- 设置 > 网络新增 "Rust 网络内核 (实验)", 默认关闭; 开启后重建 Dio.
- 与现有栈做同接口对比测试与性能基准.
- 退出标准: 开关开启下主要页面 (首页, 动态, 评论, 搜索, 登录, 下载, 直播) 无功能回归; P50 不劣化; 无新增崩溃.

### Phase 2 - iOS 与桌面 (约 2 周)

- iOS 静态库 xcframework (device + simulator), 验证 App Store 链接要求.
- Windows/Linux/macOS 视需要接入; 桌面可继续用现有栈, 不阻塞.
- 退出标准: iOS 构建通过, 真机验证; 桌面构建不回归.

### Phase 3 - 增强 (2-3 周, 可选)

- HTTP/3 (QUIC) 实验开关, 弱网与网络切换场景验证: 暂缓. reqwest 0.12 的 `http3` 特性需要 `reqwest_unstable` cfg 且只有 prior-knowledge 模式; 实测 Bilibili API/CDN 域名未通告 Alt-Svc HTTP/3, 全局开启会使普通 HTTP/2 请求失败, 待 reqwest 稳定或服务端支持后再评估.
- DoH 支持: 已完成系统解析优先后的 DNSPod + AliDNS JSON 双提供方并行回退, 失败时陈旧地址与退避沿用; 手动代理开启时 DoH 经代理 CONNECT 转发. DoT 未包含.
- 预连接: 已完成 `PageUtils.toVideoPage` 前的 `NetworkPreconnect.warmForVideo()`: 20 s 节流, 3 s 超时, 不跟随重定向的 `HEAD https://api.bilibili.com/`, 同时预热 DNS/TCP/TLS 与连接池; 失败静默忽略并在 logcat 输出 `[NetworkPreconnect]`.
- 连接池参数调优与基准复测: 已启用 HTTP/2 自适应流控窗口 (`http2_adaptive_window`), 保持 90 s 连接池空闲复用, 30 s/10 s HTTP/2 keepalive 与 60 s TCP keepalive; 后续按真机日志继续复测. 按网络持久化 DNS 缓存未包含.

## 5. 构建与 CI

现状: 本机没有 Flutter/Dart SDK, 也没有 Rust 工具链, 所有构建走 GitHub Actions. 这决定了实施方式:

- **本机**: 安装 rustup 即可做 `cargo check`/`cargo test`; frb 代码生成需要 Dart SDK, 建议同时安装 Flutter SDK, 否则代码生成也放到 CI.
- **CI**: 在 `build.yml` 增加 `Swatinem/rust-cache`; 新增独立 job 跑 `cargo fmt --check`, `cargo clippy`, `cargo test` (不需要 Flutter).
- **Android**: cargokit 在 Gradle 中自动调用 cargo; 目标 `aarch64-linux-android`, `armv7-linux-androideabi`, `x86_64-linux-android`; NDK r27+ (16 KB page).
- **iOS**: `aarch64-apple-ios`, `aarch64-apple-ios-sim`, `x86_64-apple-ios`.
- **体积**: `opt-level = "z"`, `lto = true`, `strip = "symbols"`, `panic = "abort"`, 预计每 ABI 2-4 MB.
- **构建时间**: 冷缓存 +3-6 分钟, 热缓存 +1-2 分钟; 用 `rust-toolchain.toml` 锁定版本.

## 6. 测试与验证

1. **Rust 单测**: 用 `wiremock` 起本地 mock server, 覆盖状态码, 重定向, 超时, 取消, 压缩, 分块传输.
2. **Dart 适配器单测**: 本地 `HttpServer`, 验证 `ResponseBody` 组装, 错误映射, 取消.
3. **对比基准**: 同一批真实接口 (首页推荐, 动态, 评论, 搜索), 两套栈各跑 30 次, 记录 TTFB, 总耗时, CPU, 内存; 大响应单独测解压耗时.
4. **真机回归清单**: 登录/刷新 Cookie, 视频播放与下载, 直播弹幕, 代理, 弱网切换, 证书错误提示.
5. **灰度**: 设置开关 + 日志标记, 收集失败率与崩溃.

## 7. 风险与对策

| 风险 | 影响 | 对策 |
| --- | --- | --- |
| 构建复杂度上升 | CI 变慢, 本地无法构建 | cargokit 自动化; rust-cache; 独立 rust job 先行 |
| 包体积增加 | APK 变大 | opt-level=z + LTO + strip; 实测增量; 必要时只对 arm64 启用 |
| iOS 链接/审核问题 | 无法上架 | Phase 2 单独验证; 静态链接, 无动态框架 |
| FFI 调试困难 | 排障成本高 | 错误分类透传; 日志带 request id; Dart 侧保留原始错误 |
| 行为差异 (重定向, 代理, 证书) | 边缘场景回归 | 对比测试覆盖; 开关回退 |
| 双栈维护 | 长期成本 | Phase 3 后评估下线旧栈; 否则明确只保留一个默认栈 |
| Android 16 KB page | 新系统无法安装 | NDK r27+, 链接参数验证 |
| 低端机内存 | OOM | 限制 worker 数与缓冲块大小; 流式回传, 不整包驻留 |

## 8. 替代方案

- **保持 Dio, 换平台原生栈**: Android 用 `cronet_http` (Cronet, 支持 HTTP/3), iOS 用 `cupertino_http` (NSURLSession). 优点是零 Rust, 成熟稳定; 缺点是两端行为不一致, 无法统一 DNS/代理策略, 桌面无解, 且 Cronet 增大包体.
- **纯 Rust 全栈** (签名, Cookie, 重试, 解析全部进 Rust): 侵入 1 万行 API 模块, 收益主要在业务逻辑而非传输, 首期不做.
- **结论**: 适配器级 Rust 方案在可控侵入下收益最大; `cronet_http` 作为 Plan B, 若 Phase 0 发现构建或体积不可接受, 可退回该方案.

## 9. 工作量估算

| 阶段 | 内容 | 估算 |
| --- | --- | --- |
| Phase 0 | 骨架, 桥接, CI 打通 | 1-2 周 |
| Phase 1 | Android 适配器与验证 | 2-3 周 |
| Phase 2 | iOS 与桌面 | 约 2 周 |
| Phase 3 | HTTP/3, DoH, 预连接 | 2-3 周 |
| 合计 | | 5-8 周 (不含发布缓冲) |

## 10. 验收标准

- 功能: 主要页面, 登录, 下载, 直播弹幕无回归; 开关关闭时行为与现在完全一致.
- 性能: 主要接口总耗时 P50 降低 10% 以上; 大响应解压 CPU 降低 50% 以上.
- 稳定性: 请求失败率与崩溃率不高于基线.
- 可回退: 设置中一个开关即可回到 Dio 原生栈, 无需重装.

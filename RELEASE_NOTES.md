基于上游 2.2.1 的 fork 构建, 上游更新内容见 [2.2.1 Release](https://github.com/bggRGjQaUbCoE/PiliPlus/releases/tag/2.2.1).

## 空降助手

- 适配社区维护版 [BilibiliSponsorBlock](https://github.com/yingluom/BilibiliSponsorBlock), 默认接口切换到社区版服务.
- 原 bsbsb.top/bsbsb.cc 服务已失效, 仍在使用旧地址的配置会自动迁移.
- 安装令牌改为 UUID 格式, 并按新接口要求放在请求体中传递.
- 适配社区版片段数据格式, 并在查询时结合视频时长合并已绑定搬运视频的片段.
- 适配社区版的错误响应与片段操作类型, 并更新贡献统计与服务状态接口.
- 手动提交单次最多 5 个片段.

## 发评反诈

- 外部应用 "哔哩发评反诈" 未安装或启动失败时, 提示具体原因并回退到内置检查, 不再无响应.
- 修复视频/专栏/动态/音乐/回复等页面 sourceId 的传递.
- 匿名检查发送 buvid3, 降低触发风控的概率.

## 下载

- Android: 推荐 arm64-v8a; armeabi-v7a 供旧设备使用, x86_64 供模拟器使用. APK 使用 debug 签名, 若提示签名冲突请先卸载旧版本.
- Windows x64: 使用 `_x64_setup.exe` 安装, 或下载 `_x64_portable.zip` 免安装运行. 安装包未签名, SmartScreen 可能提示.
- macOS: 使用 `.dmg` 安装. 构建未签名/未公证, 首次打开如被 Gatekeeper 拦截, 请右键选择打开.
- Linux x64: 提供 `.AppImage`/`.deb`/`.rpm`/`.tar.gz`; AppImage 需先 `chmod +x` 再运行.
- iPadOS/iOS: 同一个 `.ipa` 同时支持 iPhone 与 iPad, 需使用 AltStore/Sideloadly 等工具自签安装; 构建未签名.
- 版本: Android 为 2.2.1-a04e21370+5659, 桌面与 iOS 为 2.2.1+5659, 基于提交 a04e21370.

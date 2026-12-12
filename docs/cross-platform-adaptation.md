# 全平台适配与远程开发计划

本文记录液态玻璃与图标的跨平台适配方案, 以及执行这些方案所需的远程开发环境.

状态: 计划草案, 暂不实施. 当前 iOS, macOS, Windows, Linux, Web 一律按各自默认外观正常显示, 不做平台特化.

## 1. 现状

### 1.1 运行时玻璃已经是全平台的

`LiquidGlassWidgets.initialize()` 在 `main.dart` 中无条件调用, `GlassEffect.isActive` 只看设置项 `enableGlassEffect`, 与平台无关; 唯一的平台分支是 Android 上的着色器预热. 因此各平台今天的状态是:

| 平台 | 玻璃渲染 | 需要做的事 |
| --- | --- | --- |
| Android | 完整 Impeller 玻璃 | 已适配 |
| iOS | 完整 Impeller 玻璃 | 无, 正常显示 |
| macOS | 完整 Impeller 玻璃 | 无, 正常显示 |
| Windows | 轻量玻璃 | 无, 正常显示 |
| Linux | 轻量玻璃 | 无, 正常显示 |
| Web (CanvasKit/Wasm) | 轻量玻璃 | 无, 正常显示 |

也就是说, 页面本身的液态玻璃不需要任何适配; 本文列出的都是"桌面图标"与"系统级真模糊"这两类只有平台 API 才能做到的事.

### 1.2 只有 Android 做了图标体系

`activity-alias` 切换, 预烘焙的不透明度档位 (60/75/90/100%), `AppIcon.kt` 通道, 这些都只存在于 Android 侧. 其他平台当前使用 `assets/icon/` 下的静态图, 由打包工具生成.

## 2. 暂不实施的事项

### 2.1 iOS 图标 (低优先级)

- 约束: SpringBoard 会把图标里的透明像素渲染成黑色, 即使是自行安装的 IPA 也一样, 所以"透出壁纸"在 iOS 上无法用透明 PNG 实现.
- 正规做法: iOS 26 的 Icon Composer 生成 `.icon` 包, 由系统渲染真正的 Liquid Glass; 多图标通过 `CFBundleAlternateIcons` + `setAlternateIconName` 切换, 不走 App Store 审核, 自签 IPA 同样可用.
- 前置条件: Xcode 26 与真机验证.

### 2.2 macOS 图标与系统材质

- 图标: `NSApplication.applicationIconImage` 接受运行时生成的 `NSImage`, 不透明度档位可以真正做成连续可调, 不必预烘焙.
- 模糊: 用 `NSVisualEffectView` (或 iOS 26 同源的 `NSGlassEffectView`) 取系统材质, 比应用内的 `BackdropFilter` 更接近原生观感.

### 2.3 Windows 图标与系统材质

- 图标: 快捷方式的 `.lnk` 可用 `IShellLink::SetIconLocation` 指向运行时写出的 `.ico`, 或对窗口用 `AppWindow.SetIcon` 设置任务栏图标.
- 模糊: `DwmSetWindowAttribute` 的 backdrop 类型 (Mica/Acrylic) 提供真正的窗口级模糊.

### 2.4 Linux 与 Web

- Linux: GTK 侧没有等价的系统模糊, 维持应用内渲染.
- Web: 只有轻量玻璃, 需要单独测 CanvasKit 与 Wasm 两条渲染路径的帧率.

### 2.5 各平台性能基线

每平台需要一份滚动帧率与首次进入耗时基线, 才能判断"轻量玻璃"是否已经足够, 以及是否需要像 Android 那样关闭部分折射.

## 3. 远程开发环境

| 主机 | 地址 | 用途 |
| --- | --- | --- |
| Mac | 内网地址 (见会话笔记) | macOS 26 构建, iOS/macOS 真机测试, Icon Composer |
| Android 手机 | 内网无线调试 | 安装与截图 |
| GitHub Actions | fork 仓库 CI | 无人值守构建 (`ios.yml`, `mac.yml`, `win_x64.yml`, `linux_x64.yml`) |

Mac 到位后, 2.1 与 2.2 可以不再依赖 CI 排队, 直接本机构建并在真机/桌面上迭代; 2.3 仍走 `win_x64.yml` 或本地 Windows.

## 4. 启动条件

- iOS/macOS 方向: 需要在 Mac 上确认 Xcode 版本与 iOS 26 SDK 可用, 并接受"自签 IPA 只在本人设备验证"的范围.
- Windows 方向: 需要确认快捷方式图标在打包安装器 (Inno Setup) 下的落地方式.
- 任何一项开工前, 先补 2.5 的基线数据.

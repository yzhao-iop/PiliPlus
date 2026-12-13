# 全平台适配计划

本文记录液态玻璃与图标的跨平台适配方案, 以及执行这些方案所需的远程开发环境.

状态: 范围已定, 待执行 (Android 收尾后按第 4 节顺序推进). 页面内的液态玻璃本身已经全平台可用; 尚未适配的是"桌面图标"与"系统级真模糊"这两类只有平台 API 才能做到的事. iOS/iPadOS 的图标切换在范围内, 只有 iOS 的图标透明度档位明确不适配, 并在应用内注明.

## 1. 现状

### 1.1 运行时玻璃已经是全平台的

`LiquidGlassWidgets.initialize()` 在 `main.dart` 中无条件调用, `GlassEffect.isActive` 只看设置项 `enableGlassEffect`, 与平台无关; 唯一的平台分支是 Android 上的着色器预热. 因此各平台今天的状态是:

| 平台 | 玻璃渲染 | 页面内玻璃 | 桌面图标 |
| --- | --- | --- | --- |
| Android | 完整 Impeller 玻璃 | 已适配 | 已适配 (5 款 × 4 档) |
| iOS / iPadOS | 完整 Impeller 玻璃 | 已适配 | 待做 (可切换, 透明度不适配) |
| macOS | 完整 Impeller 玻璃 | 已适配 | 待做 |
| Windows | 轻量玻璃 | 已适配 | 待做 |
| Linux | 轻量玻璃 | 已适配 | 待做 |
| Web (CanvasKit/Wasm) | 轻量玻璃 | 已适配 | 不适用 |

页面本身的液态玻璃不需要任何适配; 下面列出的都是图标与系统材质.

### 1.2 图标体系目前只有 Android 侧

`activity-alias` 切换, 预烘焙的不透明度档位 (60/75/90/100%), `AppIcon.kt` 通道, 这些都只存在于 Android 侧. 其他平台当前使用 `assets/icon/` 下的静态图, 由打包工具生成, 应用内切换无效.

## 2. 各平台方案

### 2.1 iOS / iPadOS

图标切换在范围内, 透明度档位不在范围内.

- 切换: `CFBundleAlternateIcons` 声明多套图标, 运行时用 `setAlternateIconName` 切换, 自签 IPA 同样可用, 不需要上架 App Store. 系统会弹一次"已更改图标"的确认框, 这是 `UIApplication` 的既定行为, 无法绕过.
- 透明度: SpringBoard 会把图标里的透明像素渲染成黑色, 所以"透出壁纸"的档位在 iOS 上无法用透明 PNG 实现. 因此 iOS 只提供款式切换, 不提供 60/75/90/100% 档位, 并在图标选择界面注明"调整透明度暂不适配 iOS".
- 真正的系统级液态玻璃图标需要 iOS 26 的 Icon Composer 生成 `.icon` 包, 属于后续增强, 不是切换功能的前置条件.
- 页面内的玻璃不接原生 `UIGlassEffect`: 最低版本与双实现成本都不划算. 长期备选方案单独记录在 `docs/glass-native-ios-plan.md`.

### 2.2 macOS

- 图标: `NSApplication.applicationIconImage` 接受运行时生成的 `NSImage`, 不透明度档位可以做成连续可调, 不必预烘焙.
- 模糊: 用 `NSVisualEffectView` (或 iOS 26 同源的 `NSGlassEffectView`) 取系统材质, 比应用内的 `BackdropFilter` 更接近原生观感.

### 2.3 Windows

- 图标: 快捷方式的 `.lnk` 可用 `IShellLink::SetIconLocation` 指向运行时写出的 `.ico`, 或对窗口用 `AppWindow.SetIcon` 设置任务栏图标.
- 模糊: `DwmSetWindowAttribute` 的 backdrop 类型 (Mica/Acrylic) 提供真正的窗口级模糊.

### 2.4 Linux 与 Web

- Linux: GTK 侧没有等价的系统模糊, 维持应用内渲染; 图标依赖 `.desktop` 文件, 只能在安装时落地, 应用内切换价值不大.
- Web: 只有轻量玻璃, 需要单独测 CanvasKit 与 Wasm 两条渲染路径的帧率; 图标由浏览器标签页与 PWA manifest 决定, 不做应用内切换.

### 2.5 各平台性能基线

每平台需要一份滚动帧率与首次进入耗时基线, 才能判断"轻量玻璃"是否已经足够, 以及是否需要像 Android 那样关闭部分折射.

## 3. 远程开发环境

| 主机 | 地址 | 用途 |
| --- | --- | --- |
| Mac | 内网地址 (见会话笔记) | macOS 26 构建, iOS/macOS 真机测试, Icon Composer |
| Android 手机 | 内网无线调试 | 安装与截图 |
| GitHub Actions | fork 仓库 CI | 无人值守构建 (`ios.yml`, `mac.yml`, `win_x64.yml`, `linux_x64.yml`) |

Mac 到位后, 2.1 与 2.2 可以不再依赖 CI 排队, 直接本机构建并在真机/桌面上迭代; 2.3 仍走 `win_x64.yml` 或本地 Windows.

## 4. 执行顺序

1. 先收尾 Android 侧: 图标切换, 透明度滑块, 设置项二级菜单, 卡顿排查. 二级菜单与控件的具体做法见 [glass-ui-refactor-plan.md](glass-ui-refactor-plan.md).
2. iOS/iPadOS: 补 `CFBundleAlternateIcons` 与 `setAlternateIconName` 通道, 图标选择界面在 iOS 上隐藏档位并注明不适配.
3. macOS: 图标运行时生成 + 系统材质.
4. Windows: `.ico` 与 Mica/Acrylic.
5. 每平台开工前先补 2.5 的基线数据.

## 5. 启动条件

- iOS/macOS 方向: 需要在 Mac 上确认 Xcode 版本与 iOS 26 SDK 可用, 并接受"自签 IPA 只在本人设备验证"的范围.
- Windows 方向: 需要确认快捷方式图标在打包安装器 (Inno Setup) 下的落地方式.

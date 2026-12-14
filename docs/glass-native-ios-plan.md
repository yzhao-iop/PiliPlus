# iOS 原生液态玻璃: 长期备选方案

本文记录"在 iOS 26+ 上改用系统原生 Liquid Glass"这一方向的完整计划. 它不是待执行项: 当前结论是保持 Flutter 统一 shader 实现, 本文只回答两个问题 —— 如果将来要做, 怎么做; 什么条件下才值得做.

状态: 长期观察, 不排期. 触发条件见第 4 节. 现行实现见 `docs/cross-platform-adaptation.md` 第 1.1 节.

## 0. 为什么默认不做

单代码库是第一优先级. 现状决定了接入原生就是永久性的双实现:

- iOS 最低版本 14.0 (`ios/Runner.xcodeproj/project.pbxproj`), 官方玻璃 API 要求 iOS 26.0.
- 应用内没有任何原生玻璃桥接: `lib/` 与 `ios/` 中不存在 `UIGlassEffect`, `UIVisualEffectView`, `UIGlassContainerEffect`, `PlatformView`, `UiKitView`. `ios/Runner/` 只有 `AppDelegate.swift`, `SceneDelegate.swift`, `PipPlugin.swift`.
- 全部玻璃面都是 `GlassQuality.standard` (20 处显式指定, 其余取默认值), 由同一份 shader 渲染; 44 处 `GlassEffect.isActive` 统一控制开关.
- 一旦接入, iOS 26+ 与 iOS 14-25 就是两套外观、两套动效参数、两套测试矩阵, 而 Android / Windows / Linux / macOS / Web 仍然是 shader 版.

收益只有"与系统材质像素级一致". 代价是长期维护两条渲染路径, 且两条路径的圆角、弹簧、材质参数永远无法完全对齐. 这笔账在当前阶段不划算.

## 1. 官方能力边界

| 能力 | API | 最低系统 | 限制 |
| --- | --- | --- | --- |
| 玻璃材质 | `UIGlassEffect` + `UIVisualEffectView` | iOS 26.0 | 采样所在窗口的背景, 不能离屏渲染 |
| 形状融合 | `UIGlassContainerEffect` | iOS 26.0 | 同一容器内的玻璃互相融合 |
| 交互形变 | `UIGlassEffect.isInteractive` | iOS 26.0 | 按压/拖拽的形变由系统驱动 |
| SwiftUI 形态 | `.glassEffect(_:in:)`, `GlassEffectContainer` | iOS 26.0 | 与 UIKit 同一底层 |
| 离屏玻璃 | 无 | - | 苹果未公开 |

结论: 原生玻璃只能以真实视图存在, 必须进入窗口层级. 这决定了桥接只可能是 `PlatformView` 一类方案, 也决定了它的 z 序限制.

## 2. 四个计划

### 2.1 计划 A: 等上游 (首选, 零成本)

如果 Flutter 或 `cupertino_ui` 内置了原生玻璃, 并且提供与 `GlassEffect.isActive` 等价的开关, 直接启用即可, 不需要自己写桥接.

- 检查点: 每次 Flutter 大版本升级, 或 `cupertino_ui` 发布说明提到 glass/material.
- 验收: 能在现有 44 处调用点上无改动切换, 动效参数仍由 `GlassMotion` 控制.
- 成本: 0. 风险: 可能永远不会来; 上游也可能只做 SwiftUI 侧, 与 Flutter 无关.

### 2.2 计划 B: 原生后端, 只覆盖系统级表面

范围限定在三类"永远位于最上层"的条状表面: 顶栏、底栏、底部面板. 页面内卡片、弹层、菜单、开关继续走 shader.

```text
GlassBackend (Dart 抽象, 只决定"这一面用哪条路径")
├── ShaderGlassBackend   现状, 全平台
└── NativeGlassBackend   iOS 26+, 仅系统级表面
```

需要建的东西:

- `ios/Runner/Glass/NativeGlassPlugin.swift`: `FlutterPlatformViewFactory` 返回 `UIVisualEffectView(effect: UIGlassEffect(style: .regular))`; 用 `@available(iOS 26.0, *)` 隔离, 低版本直接报告"不支持".
- Dart 侧 `NativeGlassSurface`: 包装 `UiKitView`, 只在 `Platform.isIOS && 原生侧报告可用 && Pref.useNativeGlass` 时启用.
- 尺寸、圆角、形状由 Flutter 传入; 圆角用 iOS 26 的 `UICornerConfiguration` 或 layer mask.
- 动效: `isInteractive` 只覆盖按压反馈; 展开/收起仍由 Flutter 驱动平台视图的 frame 与 alpha, 或者干脆不做形变.
- 回退: 任何一步失败 (视图未就绪、系统 Reduce Transparency、原生报告不可用) 立刻切回 shader, 用户不应看到空白.

已知限制:

| 限制 | 影响 |
| --- | --- |
| 平台视图与 Flutter 内容的 z 序不能自由穿插 | 只能用于最上层表面, 弹层/菜单不可用 |
| 每个平台视图一次合成开销 | 3 个条状表面可接受, 再多不建议 |
| 圆角裁切仍由 Flutter 侧 mask 完成 | 多一次离屏, 抵消一部分原生收益 |
| 原生材质参数无法与 `ios27` 预设逐项对齐 | 只能近似, 深浅色下会有可见色差 |

验收门槛 (全部满足才继续):

1. 同机同页面, 原生版帧时间 P75 不高于 shader 版 110%.
2. 与 shader 版并排截图, 差异只在材质细节, 不出现明显色差或边缘断裂.
3. 新增代码不超过 800 行 (Swift + Dart), 且不修改任何现有玻璃控件的公开 API.
4. 关闭开关后, 与今天完全一致.

### 2.3 计划 C: 全量原生桥接 (不建议)

范围: 所有玻璃面. 需要:

- 在 Swift 里重建 `GlassMotion`, `GlassRadii`, morph spring 与全部材质预设.
- 一套 Flutter 布局到原生视图的逐帧同步层.
- 每个弹层、菜单、开关都变成平台视图, 而 z 序问题无解.

结论: 与"单代码库"直接冲突. 只有 A 与 B 全部失败、且明确要求 iOS 优先时才考虑.

### 2.4 计划 D: 快照合成 (推测)

思路: 把 Flutter 背景截成纹理, 交给原生玻璃离屏渲染, 再把结果贴回 Flutter.

现状: 苹果没有公开离屏渲染 `UIGlassEffect` 的 API, `UIVisualEffectView` 必须位于窗口内采样背景. 结论: 等 API, 不投入.

## 3. 如果启动计划 B, 需要建的东西

1. 原生模块: `ios/Runner/Glass/NativeGlassPlugin.swift`, 在 `AppDelegate` 注册; 提供 `isAvailable` 能力查询.
2. 通道协议: `create` / `update` / `dispose`; 参数为宽高、圆角、样式 (regular/clear)、亮度、是否交互.
3. Dart 侧: `NativeGlassSurface` 与 `NativeGlassSupport.isAvailable`, 后者缓存原生查询结果, 避免每帧过通道.
4. 设置项: "使用系统原生玻璃 (iOS 26+)", 默认关, 只在原生报告可用时显示.
5. 降级: 系统开启 Reduce Transparency / Increase Contrast 时, 原生玻璃的表现与 shader 版不同, 需要决定跟随系统还是保持应用内设置.
6. 测试矩阵: iOS 14 / 18 / 26 三档, 深浅色, 减少动态效果, 分屏与旋转.

## 4. 重新评估的触发条件

任一成立才重新打开本议题:

1. Flutter 或 `cupertino_ui` 提供内置原生玻璃, 且能与现有开关和动效共存 (计划 A).
2. 苹果开放离屏玻璃渲染 API (计划 D).
3. 应用最低 iOS 版本提升到 26.0, 即放弃 iOS 14-25 用户.
4. shader 版在 iOS 上出现无法通过性能优化解决的瓶颈 (见 `docs/glass-performance-plan.md`).
5. 明确要求"iOS 上必须是系统原生材质", 并接受双实现维护.

## 5. 不做什么

- 不为原生玻璃拆分页面 UI 代码.
- 不维护第二套动效参数 (圆角、弹簧、时长).
- 不在 iOS 14-25 上伪装原生外观.
- 不把 `PlatformView` 引入弹层、菜单、开关.

## 6. 相关文档

- `docs/cross-platform-adaptation.md`: 各平台玻璃与图标现状.
- `docs/glass-performance-plan.md`: 统一 shader 路径的性能优化.
- `docs/glass-ui-refactor-plan.md`: 玻璃控件全量扫描与重构.

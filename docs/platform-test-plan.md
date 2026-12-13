# 平台测试计划: Android 为主, iOS / macOS 冒烟

本文回答一个问题: 在统一 shader 实现下, 日常是否只测 Android 就够. 结论是日常够, 发版前不够.

状态: L1 为日常流程; L2 / L3 在里程碑与发版前执行.

## 0. 结论

- **日常迭代只测 Android 就够**: 逻辑、布局、动效参数、状态机、圆角体系全部同源, Android 上能发现的问题在 iOS 上同样能发现.
- **发版前不能只测 Android**: 渲染后端、色彩空间、安全区、系统辅助功能、输入模型这五类差异只有目标平台能验证.
- **iOS / macOS 的编译不需要 Mac**: `build.yml` 已支持 `build_ios` 与 `build_mac` 输入, 在 macOS runner 上产出未签名 IPA 与 `.app`, 能抓住编译与打包问题.
- **真机冒烟才需要设备**: iOS 用 CI 产出的未签名 IPA 装到 iPad mini 7 上; macOS 需要一台 Mac.
- **iPhone 是已知缺口**: 手头只有 iPad mini 7, 没有 iPhone. iPad 覆盖 iPadOS 布局, 分屏与旋转; iPhone 的紧凑宽度与灵动岛安全区无法覆盖, 需要时用模拟器或借设备.

## 1. Android 覆盖不了什么

| 差异 | 可能的后果 | Android 能发现吗 |
| --- | --- | --- |
| Impeller Metal 与 Vulkan / GLES 的着色器转译 | 极端情况下编译失败, 或精度差异导致边缘发虚 | 否 |
| 广色域 P3 与 sRGB | 玻璃 tint 与 alpha 的观感不同 | 否 |
| 安全区 (刘海, 灵动岛, home indicator) | 弹层与菜单贴边或被遮挡 | 否 |
| 系统辅助功能 (减少动态效果, 降低透明度, 增强对比度) | 动效降级路径的观感 | 部分 |
| 输入模型 (触控与触控板, 鼠标, 键盘) | macOS 的悬停, 右键, 快捷键 | 否 |
| 字体度量 (SF Pro 与 Roboto / Noto) | 文本换行不同, 面板尺寸不同, 进而影响 B 方案按尺寸归一化的幅度 | 否 |
| GPU 与刷新率 | 掉帧与发热 | 否 |

前四项里, 着色器与色彩是"看不出来就没事"的类型; 安全区与辅助功能则是明确的布局或行为问题, 发版前必须过一遍.

## 2. 三层策略

### L1 每次改动 (Android, 约 10 分钟)

1. `flutter test` 跑现有 6 个纯逻辑测试.
2. CI 构建 Android APK.
3. 真机打开/关闭各类玻璃面, 深浅色各一遍.

### L2 里程碑与发版前 (CI, 不需要 Mac)

在同一次 `build.yml` 派发里打开 `build_ios: true` 与 `build_mac: true`:

- iOS: `flutter build ios --release --no-codesign`, 产出未签名 IPA.
- macOS: 产出 `.app`.
- 只验证编译与打包, 不验证渲染; 但能提前发现 iOS / macOS 独有的编译错误.

当前 `dispatch.py` 把这两项写死为 `false`, 需要时加一个参数即可.

### L3 发版前人工冒烟 (iOS 真机 / Mac)

- iOS: 装 CI 产出的未签名 IPA 到 iPad mini 7, 自签可用.
- macOS: 需要一台 Mac, 直接运行 `.app`.
- 按第 3 节清单逐项勾选.

## 3. 冒烟清单

每项只需 10-30 秒, 整张清单约 5 分钟.

- [ ] 冷启动, 首页滚动 10 秒, 观察掉帧与发热.
- [ ] 打开与关闭账号切换弹窗, 确认居中.
- [ ] 打开与关闭一个设置项弹窗, 确认居中.
- [ ] 大弹窗与小弹窗的弹出速度是否一致 (B + C 的验收点).
- [ ] 菜单, 浮层, 底部面板各打开关闭一次.
- [ ] 通知页里的设置与退出账号.
- [ ] 视频页: 弹幕设置, 跳过片段面板.
- [ ] 深色与浅色各切换一次.
- [ ] 系统开启"减少动态效果"后, 重跑弹窗与菜单.
- [ ] iPad mini 7: 横屏与竖屏, Split View / Stage Manager, 外接键盘与触控板.
- [ ] macOS: 窗口从最小拖到全屏; 触控板滚动; 右键菜单.
- [ ] 设置里动画速度设为 0, 再点同一行仍能弹出 (回归项).
- [ ] 关闭玻璃开关, 全部界面回到纯 MD3.

## 4. 自动化边界

- `test/` 下的 6 个测试是纯 Dart 逻辑, 与平台无关, 在 CI 的 Linux runner 上跑即可.
- golden test 不适合跨平台: 字体与渲染后端不同, 像素基线无法复用, 只能在单平台做回归.
- 可以给 CI 加一个 `flutter analyze` 步骤提前抓编译错误 (当前没有, 只能等构建跑完).

## 5. 成本

- 仓库是 public, GitHub 托管 runner 的分钟数免费, 包括 macOS.
- Android 构建约 5-10 分钟; iOS 与 macOS 各约 10-20 分钟.
- 因此 L2 适合里程碑, 不适合每次提交.

## 6. 相关文档

- `docs/glass-native-ios-plan.md`: 原生 iOS 玻璃的长期备选方案.
- `docs/cross-platform-adaptation.md`: 各平台玻璃与图标现状.
- `docs/glass-performance-plan.md`: 统一 shader 路径的性能优化.

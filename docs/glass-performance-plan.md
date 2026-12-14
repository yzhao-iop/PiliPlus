# 液态玻璃性能分析与优化方案

本文记录对液态玻璃渲染路径的一次完整代码级分析, 以及据此确定的优化方案.

状态: 分析完成, 方案已按"效果不减退"重写并确认. 作为目标保留, 等下一项完成后执行. 设备当前离线, 帧时间为推断值而非实测值, 第 0 步先补测量.

## 0. 硬约束

**观感一个像素都不降.** 本方案只做三类事:

1. 同一份工作少做几次 (合并捕获, 缓存静止结果).
2. 同一帧少建几个图层 (图层卫生, `RepaintBoundary`).
3. 同一帧少跑几次框架代码 (形变期间不重建, 不重新布局内容).

以下一律不做: 降低模糊半径或透明度, 关闭圆角裁剪, 去掉内容淡入与关闭模糊, 降低刷新率, 玻璃换实色, 减少玻璃面数量, 缩短动效时长.

## 1. 结论摘要

1. 静止时玻璃几乎不耗电: 没有常驻 ticker, 开关的交互着色器不跑背景捕获, `GlassGlow` 的弹簧在静止时停住. 耗电发生在滚动和动画期间.
2. 每帧成本 = 同时存活的玻璃面数量 × 面积. 每个面都独立走一次 `BackdropFilter` (捕获背景 + 模糊 + 饱和) 再画一次着色器, 没有合并.
3. 在不改观感的前提下, 收益来自三处: 页面切换期间重复栅格化整页, 弹层形变期间每帧重复栅格化内容, 以及玻璃面被无关更新带着重绘.
4. 现有自适应机制救不了主要开销: 所有面都是 `standard` 档, 质量上限只能降到 `minimal`, 而 `minimal` 仍然保留 `BackdropFilter`, 只去掉着色器. 本方案不依赖它.

## 2. 渲染路径事实

| 事实 | 依据 |
| --- | --- |
| 应用所有玻璃面都是 `GlassQuality.standard` | 逐文件 grep, 无一处 premium |
| standard 档 = `LightweightLiquidGlass` | `adaptive_glass.dart:426` |
| 每面每帧: 一次 `BackdropFilterLayer` + 一次着色器绘制 | `lightweight_liquid_glass.dart:889-919` |
| `blur: 0` 的面完全不建背景层 | 同上, `alwaysNeedsCompositing` 与 `paint()` 都以 `effectiveBlur > 0` 为条件 |
| ios27 预设: blur 0.6, frost 8, saturation 2.1, 浅色白纱 53% | `liquid_glass_settings.dart:416` |
| `useOwnLayer: true` 在 standard 档被忽略, 不产生额外图层 | `adaptive_glass.dart:456`, 只用于 premium 分支 |
| 开关的 thumb 是 `blur: 0` 的 `GlassEffect`, 且没有 `backgroundKey` | `glass_switch.dart:1037,1092`, 捕获 ticker 不启动 |
| 顶栏是整条 `ImageFilter.blur(σ=20)` | `glass_surface.dart:180` |
| 页面切换整页 `ClipRSuperellipse(Clip.antiAlias)` + 每帧 `MaskFilter.blur` 阴影 | `glass_page.dart:800-810,822-845` |
| 弹层每帧重建包装链, 内容是缓存的 | `glass_popover_internal.dart:1172-1405,1525-1585` |
| 关闭弹层时内容每帧 `ImageFiltered(blur)` | `liquid_morph_physics.dart:1324-1345` |
| `ProgressiveBlur` 已预载但全应用未使用 | `main.dart` 预载, `lib` 无引用 |
| 120Hz 显示模式是默认 (auto) | `main.dart:161-171` |

## 3. 逐场景成本

| 场景 | 同时存活的玻璃面 | 每帧额外开销 |
| --- | --- | --- |
| 首页滚动 | 顶栏霜化 + 导航栏 + 搜索栏 = 3 | 3 次背景捕获 |
| 设置页滚动 | 顶栏霜化 + 可能一个 FAB = 1-2 | 14 个开关不产生背景层 |
| 弹层展开 | 页面 1-3 个 + 弹层 A/B 两个 blob | 最多 5 次捕获 + 内容 saveLayer |
| 页面 push/pop | 整页裁剪 + 新页内玻璃 | 每帧模糊阴影, 裁剪是否离屏待实测 |
| 视频页 | 播放器本身不做玻璃 | 只在使用底部面板时才有 |

面积换算: 1440x3168 物理像素下, 顶栏约 36 万像素, 导航栏约 36 万, 搜索栏约 18 万. 滚动时三者合计约 90 万像素每帧做两遍滤波, 属于中等负载, 不是理论上的瓶颈. 真正的浪费更可能来自重复栅格化 (整页, 内容) 和无关重绘, 必须实测才能定论.

## 4. 现有机制为什么不够

- `adaptiveQuality: true` 已开启, 但质量上限只降不升; 降到 `minimal` 后 `_FrostedFallback` 仍然用 `BackdropFilter`, 省掉的只是着色器, 而这一步本身就减效果, 本方案不用.
- 用户可调的透明度只改玻璃颜色的 alpha 和霜的透明度, 不改面数.
- 动效速度只改时长, 不改每帧成本.
- `LiquidGlassScope` / `backgroundKey` 捕获路径全应用未启用, 所以静止时没有捕获开销, 但也拿不到"静态背景只模糊一次"的收益.

## 5. 优化项

### 第 0 步: 测量 (必做, 先于任何改动)

设备离线期间无法实测, 所以先补一套只读诊断, 随 debug/profile 构建发布:

1. `GlassPerfProbe`: 用 `SchedulerBinding.addTimingsCallback` 记录 UI 与 raster 的 P50/P90/P99, 仅在 debug/profile 且开关打开时生效, release 零开销.
2. 复用包内 `GlassPerformanceMonitor`, `rasterBudget` 设为 8.333ms (120Hz).
3. 每个 `LightweightLiquidGlass` 的 `alwaysNeedsCompositing` 为真时计数, 暴露"当前存活玻璃面数量与总面积", 在诊断页显示.
4. 场景脚本: 首页滚动 10s, 设置页滚动 10s, 连续开关 20 次弹层, 连续 push/pop 20 次, 视频页打开底部面板.
5. 耗电: 同一脚本下 `dumpsys batterystats` 前后差值, 玻璃开/关各跑一次, 固定亮度与音量.

产出: 一张"场景 -> P50/P90/P99 raster, 最大帧, 玻璃面数量"的表, 用来决定后面每一项做不做, 以及做多少.

### W1 页面切换: 整页只栅格化一次

现状: 切换期间整页被裁剪并滑动, 每一帧都在重新栅格化页面内容, 外加一次全页模糊阴影.

1. 阴影一次性预渲染成 `ui.Picture` / `ui.Image`, 每帧只 `drawImage`, 像素与现在完全一致.
2. 切换期间给页面加 `RepaintBoundary` (若当前没有走快照), 让裁剪与滑动只作用于缓存纹理, 页面内容不再逐帧重画.
3. 确认 `ClipRSuperellipse` 没有引入额外的 saveLayer; 若引入, 换一个等价实现.
4. 圆角、阴影、视差、时长全部保留.

### W2 弹层形变: 内容只栅格化一次

现状: 每帧给内容包一层 `Opacity` (强制 saveLayer), 关闭时再加一次 `ImageFiltered` 内容模糊; 包装链每帧重建, 内容本身是缓存的.

1. 把 `GlassMaterializeScope`, `LiquidStretch`, `GlassGlow`, `Stack` 这些不变量提出每帧, 每帧只改 `Positioned` 的偏移、尺寸与半径; 内容通过 `AnimatedBuilder.child` 传入. 观感不变, 框架侧每帧工作大幅减少.
2. 给内容加 `RepaintBoundary`: 每帧的 `Opacity` 与 `ImageFiltered` 作用于缓存纹理, 而不是重新栅格化内容. 像素不变.
3. 评估把 blob A 与 blob B 合并成一次背景捕获 (需要包内改动): 两次捕获同一片背景, 合并后像素一致, 少一次捕获. 先测量再决定.
4. 弹层打开期间页面是静止的, 评估"一次捕获复用整段形变" (包内 `backgroundKey` 路径): 视觉不变, 但单次捕获本身可能带来一次卡顿, 必须实测.
5. 333ms 时长、内容淡入、关闭模糊、`MorphSpeed.fast`、`blurRampDuration: Duration.zero` 全部保留.

### W3 顶栏与滚动: 图层卫生

现状: 顶栏是整条 σ=20 模糊, 滚动时背景在变, 无法复用.

1. 保留 σ=20 与染色, 不降模糊.
2. 图层卫生: 导航栏、搜索栏、FAB 各自独立 `RepaintBoundary`, 让列表更新、图片解码、点赞状态变化不带着玻璃面重绘. 这一项通常比调参收益大, 且完全无损.
3. 检查顶栏霜化是否被父级重建带着重绘 (滚动时 `isScrolledUnder` 翻转会重建 flexible space).
4. 若实测顶栏仍是最大头, 再讨论"半分辨率模糊"这类像素近似方案, 需要你点头.

### W4 功耗

1. 不做刷新率上限.
2. 减少每帧 GPU 工作 (来自 W1-W3); 静止时零工作 (已满足, 加断言守住).
3. 着色器预热从"首帧后 3s"改为"首帧后等到一次空闲 (无动画、无滚动) 再预热", 不与首屏动画抢帧, 观感不变.

### W5 内存与退出后卡顿

1. 20 次 push/pop 循环前后对比 `dumpsys meminfo` 的 PSS, 查是否有单调增长.
2. 重点看 `BackdropFilterLayer` 与着色器程序是否被页面缓存持有.
3. "退出后手机微微卡顿"若实测是热降频, 归入 W4; 若是内存, 归入本项.

## 6. 验收标准

| 场景 | 目标 |
| --- | --- |
| 首页滚动 | P90 raster <= 8.3ms (120Hz), 无 > 33ms 的帧 |
| 设置页滚动 | 同上 |
| 弹层开/关 | 同上, 且首帧不再有可感知停顿 |
| 页面 push/pop | 同上 |
| 视频底部面板 | 同上 |
| 耗电 | 同一脚本下玻璃开/关的耗电差不超过 1.5 倍 |
| 观感 | 同一场景、同一滚动位置、同一时刻的改前/改后截图必须逐像素一致; 动画另录屏对比 |

## 7. 执行顺序与发布

1. 第 0 步测量: 一个提交, 不改变任何观感.
2. W3 图层卫生: 一个提交, 无损, 先拿最容易的收益.
3. W1 页面切换: 一个提交, 附切换帧时间对比与截图.
4. W2 弹层形变: 一个提交, 附开/关帧时间对比与截图.
5. W4 / W5: 按测量结果决定, 各自独立提交.
6. 每步都写进 `RELEASE_NOTES.md` 的"性能"一节, 用可验证的说法 (例如"页面切换帧时间从 X 降到 Y"), 不写空话.
7. 全部完成后发 1.1.2.

## 8. 明确不做

- 不降模糊、不降透明度、不关圆角、不缩短动效.
- 不关内容淡入、不关关闭模糊.
- 不降刷新率.
- 不把玻璃换成实色.
- 不减少玻璃面数量.
- 不切到 premium 档, 不在滚动内容里用纹理捕获.
- 不启用 `LiquidGlassScope` 的整页捕获.
- 不给播放器本体加玻璃.

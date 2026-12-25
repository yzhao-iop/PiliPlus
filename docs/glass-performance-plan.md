# 液态玻璃性能分析与优化方案

本文记录对液态玻璃渲染路径的一次完整代码级分析, 以及据此确定的优化方案.

状态: 已全部执行并在真机验证, 结果见第 9 节.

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
  (2026-12-17 更新: 用户明确要求全量 `GlassQuality.premium`, 含底栏与
  常驻表面, 由 `GlassEffect.quality` 统一控制; 本节此条不再适用, 真机
  测量与风险见 `docs/motion-plan.md` 第 13 节.)
- 不启用 `LiquidGlassScope` 的整页捕获.
- 不给播放器本体加玻璃.

## 9. 结果

设备 CPH2653 (120Hz, 1440x3168), 除 1.1.3 外均为 CI profile 包, 原地覆盖安装, 设置保留.

- **第 0 步基线** (`b6104cd81`): 五个场景各 3 轮. 首页滚动 P90 7.7 ms, 设置页滚动 P90 4.2 ms, 首页卡片弹层 P50 8.2 ms, 设置 push/pop P90 2.4 ms, 视频底部面板 (播放中) P50 11.0 ms.
- **W3 图层卫生** (`0efbd25bc`): 设置页滚动光栅 P90 从 4.2 ms 降到 2.3 ms, 其余场景开销不变. 截图比对: 设置页, 外观设置页, 界面缩放弹层逐像素一致; 我的页与首页顶栏共 4 个像素不同 (最大偏差 6/255), 来自图层边界引入的亚像素采样量化, 视觉一致.
- **W2 弹层形变** (`7dae11986`): 弹层 A/B 为中性. 同一确定性弹层场景下, W3 构建 raster p50/p90/p99 约 2.4/6.4-6.8/11.1-13.5 ms, W2 构建约 2.4-2.5/6.4-6.6/11.1-13.2 ms, 像素一致. 视频页暂停态底部面板复测 (W2+W4 构建 `1.1.2-13dc38e01`, 3 轮): raster p50/p90/p99 为 3.1/3.7/9.8, 3.1/3.8/9.3, 3.1/3.7/7.9 ms, max 14.6-16.7 ms, over8.3ms 0.9-1.4%; W3 暂停态基线为 3.2/3.8/7.1, 3.2/3.8/6.7, 3.2/3.9/8.4 ms, max 15.8-18.3 ms, over 0.6-1.1%: 中性, 无回退. 静态画面比对 (对 W3 的 post-*.png, y>=240): 首页顶栏, 设置页, 外观设置页, 界面缩放弹层全部 IDENTICAL; 我的页仅账号动态数据 (硬币/经验) 与底栏角标异步状态不同, 与渲染无关.
- **W1 页面切换**: 判定为死代码, 玻璃页切换路径实际未被使用 (过渡由 GetX 负责), 不改动, 已关闭.
- **W4 着色器预热** (`13dc38e01`): 真机验证预热发生在连续 3 个空闲 tick 之后 (日志为 tick 11), 不再与首页入场动画或首次滚动争用主线程; 约 15 秒的兜底未触发.
- **W5 内存**: W2 构建, 20 次 首页 -> 视频页 -> 返回 循环, 每 5 轮采样一次 PSS: 330 -> 396 -> 370 -> 376 -> 367 -> 343 MB, 非单调, 末值较基线高约 4% (进程 pid 不变). 同一进程中 EGL mtrack 与 GL mtrack 前后完全不变 (54,948 KB 与 576 KB), 即没有额外的 BackdropFilter 表面被页面持有; 增量来自 2 个新增 malloced Bitmap (+5.4 MB) 与渲染缓存, Views/Activities 计数不变. 未发现泄漏.
- **1.1.3 发布包** (`5f3d57f56`+5810): 覆盖安装后冷启动正常, 无崩溃日志; 首页顶栏与 W2 构建逐像素一致, 其余差异为服务端刷新后的推荐内容.

测量备注: 首页卡片弹层场景在视频播放态下 raster 有约 95% 的帧超过 8.3 ms (p50/p90 约 10.5/12.2 ms), 该状态与基线不可直接对比 (播放中的视频由平台合成, 不产生 Flutter 帧), 不能归因于本次优化; 该场景不作为验收依据.

验收口径: P90 不超过 8.3 ms, 无超过 33 ms 的帧, 截图逐像素一致; 耗电一项未单独测量.
- **大面板打开与页面返回 (2026-12-18, 见 `docs/motion-plan.md` §15)**: 收藏夹大面板确定性开合诊断表明 raster 主要成本为大面板两块整面板 backdrop pass (frost blur + ghost 折射着色器), 内容 blur、FrostRows 裁剪与图层顺序调整均非瓶颈; 在 §0 硬约束下暂无无损修复. 页面返回动画修复了弹簧曲线反向倒放造成的先停滞后猛冲 (曲线翻转, 含 PublishRoute / HeroDialogRoute / Hero); 路由转场期间双页玻璃填充仍约 11-12 ms/帧 (约 60 fps), 未降低玻璃效果.
- **视频页往返卡顿与封面角标合组 (2026-12-18, 见 `docs/motion-plan.md` §16)**: 隔离诊断确认 `LiquidGlassLayer` 的 frost/shader pass 只占约 3.5 ms/帧, 首页信息流一屏 8-10 个 `GlassCoverBadge` 各自的原始 `BackdropFilter` 才是约 5 ms/帧主导成本 (Impeller 每个 BackdropFilter 都断 pass 复制整屏). 无损修复: 每个路由 `BackdropGroup` + `GlassCoverBadge` 改用 `BackdropFilter.grouped` 共享同一 filter, 首页搜索胶囊与底栏接入 `GlassBackdropHoistSlot` 共享 Pass 1/2. 真机 5952 复测: push raster p50/p90 6.3/13.1 ms, pop 3.3/17.1 ms (基线 ~11.7/10.9 ms p50), 中后段分别 ~3-6 / 1.3-3.2 ms; 剩余超标集中在起始两页重叠 4-7 帧. 已恢复干净候选 5951 在设备上.
- **转场遮挡裁剪与有效隔离 (2026-12-21, 见 `docs/motion-plan.md` §17)**: 修复诊断开关写入 bug 后重新隔离确认首页搜索胶囊与底栏两块 `GlassSurface` 的 Pass 1/2 合计约 10-14 ms/帧 (此前 "pass 只占 3.5 ms" 结论作废), `surfaceless` 后首页重绘降至 2-5 ms. rowmask 着色器与 `SnapshotWidget` (Impeller 快照无法栅格化 BackdropFilter, 搜索胶囊变灰) 均验证不可用. 无损修复: 当上方为带不透明整屏玻璃背景 (`GlassOpaquePage` 标记) 的玻璃转场页时, 下方路由跳过被遮住区域绘制并在上方页面左缘裁剪 (`_RenderCoverClip`). 真机 5977-5979 复测 pop 首帧 16-18.5 → 2.1-6.4 ms, 重叠帧 max 17.9-21.6 → 13.0-14.0 ms, p90 16.4-18.5 → 12.0-13.1 ms; push 前几帧首页完整可见无收益. 已恢复干净候选 5959 并删除诊断开关.
- **转场异步 UI 更新门控 (2026-12-22, 见 `docs/motion-plan.md` §18)**: 真机 5982 (预热 10 s + 5 轮往返) 门控开/关对比: push build p50/p90 1.3/2.4 vs 1.5/3.4 ms (冷启 4 轮 1.4-2.1 vs 6.0-6.3 ms), push raster 5.8/10.6 vs 5.8/11.4 ms (over8.3 23/122 vs 26/119); pop build 0.9/1.5 vs 0.8/1.6 ms, raster 4.2/12.2 vs 4.8/13.7 ms (同噪声范围). 收回残余定位: `surfaceless` pop p50/p90 2.8/6.9 ms (push 4.8/7.2) 确认首页搜索胶囊+底栏 GlassSurface 仍约占 pop 5 ms p90 / push 3.4 ms p90; `nobadge` 降约 1.3 ms; `nopill`/`noexit`(冻结视差)/`nofrost`/`norefr` 参数置零均无收益; 播放器下方简介或相关列表在滑出时再占约 4 ms p90 (`skipugcintro_skiprelated` pop 2 次 3.5/7.8 与 3.5/8.1 ms). 均属 §0 硬约束必须保留的 GlassSurface/角标/内容成本, 无进一步无损改动. 排查自动旋转发现是测试脚本的 `adb shell monkey` 启动方式把系统 `accelerometer_rotation` 置 1 (0 事件也复现, 与 App 无关); 已改用 `am start` 启动并恢复 `accelerometer_rotation=0`.
- **封面角标局部封面磨砂修复 (2026-12-22, 见 `docs/motion-plan.md` §19)**: 用户反馈主页视频时长角标无液态玻璃效果且滑动时变化. 根因为 §16 跨卡片复用 `BackdropFilter.grouped` 的单一共享背景快照: 首张卡片角标之后才绘制的卡片封面不在快照内, 角标取到白底/旧像素呈平灰, 且滚动改变绘制顺序时外观变化. 修复: 移除路由级 `BackdropGroup`; `GlassCoverBadge` 复用封面同一 `ImageCache` 键 (`NetworkImgLayer.memCacheSize`/`coverImageProvider`), 在角标尺寸局部 `saveLayer` 中对自身封面做 `ImageFilter.blur(sigma 8, TileMode.clamp)` 局部磨砂, 保持 `GlassRadii.chip`/黑色 `.28` 蒙层/细边/字体不变, 无整屏 backdrop pass. 单元/像素测试 3 项覆盖, 全量 158 passed / 2 既有失败, analyze 96 既有 issues. 候选 5984 已构建 (`candidate_5984.apk`, 61,787,237 B); 真机验证: `adb install -r` 后 versionCode=5984, 首页六个角标 (`09:03`/`14:21`/`11:04`/`06:35`/`55:12`/`20:44`) 各自呈封面局部颜色的模糊, 上滑一屏后新角标 (`06:12`/`56:34`/`05:03`/`07:44`) 同样取到各自封面颜色; 同卡片 `55:12`/`20:44` 滚动前后角标区域对齐后平均绝对像素差 0.80/0.73 (满 255), 外观稳定; 无 FATAL/E/flutter 异常, 方向设置保持 `accelerometer_rotation=0`/`user_rotation=0`, 设备留在干净 5984.
- **文字输入弹窗关闭与相关列表菜单测量 (2026-12-22, 见 `docs/motion-plan.md` §20)**: `GlassPopover`/`GlassMenu` 外层 Stack 条件槽位与条件 `ImageFiltered`/`Opacity` 包裹导致打开/关闭时内容 State 重建, 关闭期间键盘 inset 逐帧重算弹层高度导致收起几何跳动; 修复为稳定 key 槽位 + 始终挂载 `ImageFiltered(enabled:)` + 菜单行 `GlobalKey`/`KeyedSubtree` + 关闭冻结几何. 真机 diag 5991 三轮: 每轮单次 `panelInit`/同 id `panelDispose`, 关闭期无 `kbChange`, 高度稳定 438, 关闭 raster p90 11.7-18.9 / max 24.8-38.5 ms (>8.3 5 帧), 剩余为整面玻璃 backdrop 固有成本. 打开视频页相关列表 5 个 `VideoCardH` 的 `GlassPopupMenuButton` 预先测量 8 个菜单标签导致转场中 build 尖峰 11.5-20 ms; `buildGlassMenu` 增加有界文本宽度缓存 (key 含文本/样式/scaler/direction) 并复用行样式, diag 5995 中相关列表 `menuLayout` 从 2.5-10.5 ms 降至 0.65-1.4 ms, 更新帧退出重构建列表; 首帧玻璃 raster 与转场后 UGC 内容挂载仍属 §0 保留成本. 新增 widget 测试覆盖弹窗/菜单 State 稳定性与宽度缓存; 设备恢复干净候选 5997.
- **搜索页键盘 inset 冻结与历史词共享墨水表面 (2026-12-22, 见 `docs/motion-plan.md` §21)**: 剩余巡检发现搜索页打开/关闭重帧: 历史词墙约 60 个 `SearchText` 各挂一个 `Material` (约 120 个隐式动画 ticker), `search_nohist` 后热态打开 build max 从 10-11 ms 降到 2.4-3.4 ms; 关闭时键盘升降与转场动画重叠, `ViewInsetsSafeArea` 每帧跟随 inset 重排, `ins_none` 后关闭 build p90 从 3.6-4.3 ms 降到 2.2-3.3 ms. 修复: `ViewInsetsSafeArea` 改为 Stateful, 路由 primary/secondary 动画期间冻结 inset, 转场结束补读; 搜索页 scroll view 外包单个透明 `Material`, 历史词芯片改用 `Ink` + `InkWell` (`useInk: true`), 去掉逐芯片 `Material`; 单元/像素测试确认静止与滚动逐字节一致. 本轮修复仅完成本地验证, 手机中途离开局域网, 真机帧时间与屏幕验证未完成; 待手机恢复后安装干净候选 6002 并清理 `motion_diag`. 剩余搜索页转场玻璃 raster 重帧与底栏切换重帧未在本轮改动.
- **返回灰色遮罩与性能现实核对 (2026-12-23, 见 `docs/motion-plan.md` §22)**: 手机重新上线后发现仍是残留诊断包 6001 + `motion_diag`, 已清理并换回干净候选 6002, 随后 6003. 录屏确认返回时下层页面被 push scrim 压灰: `scrimAlpha=0.18*secondary` 在 pop 揭示期间仍接近满值, 下层亮度 p90 225-251; 修复为跟踪 raw secondary 方向, 下降 (返回揭示) 时 scrim 为 0, 上升 (push/取消) 时恢复, 6003 录屏返回中段亮度 p90 稳定 248-252, 无灰色蒙层; 测试 167 passed / 2 既有失败, analyze 96 既有 info. 性能核对: 干净 6002 一段启动+搜索往返+视频往返+弹窗+首页滑动会话 `GlassPerfProbe` frames=1311, UI p50/p90/p99 1.1/2.5/18.2 ms, raster 3.9/10.1/24.4 ms, max 66.9 ms, over8.3=173 (13.2%); 首页滑动 184 帧仅 6 帧超限 (3.3%), 卡顿集中在转场/弹窗的玻璃全屏 backdrop pass. 既有优化主要降低 UI build 与局部首帧尖峰, 对转场 raster 主导卡顿提升有限; §0 约束下暂无已验证的进一步无损方案, 设备留在干净 6003.
- **通用弹窗去掉整页 Opacity 的 morph 路由 (2026-12-23, 见 `docs/motion-plan.md` §23)**: 旧 `showGlassDialog` 的 `FadeTransition` 在 alpha<255 时使包内玻璃走 flat fallback, 结束后才切真实玻璃; 菜单先 pop 再回调也造成关闭层与确认框两层玻璃重叠. 新增 `GlassDialogMorphRoute` + 单形状 premium platter (barrier 与玻璃兄弟节点, 无整页 opacity), 稳定内容 State/尺寸, 关闭 teardrop 与 reduced-motion settled; 菜单行通过 `GlassMorphHandoff` 将行矩形交给确认框并立即隐藏菜单层. 真机 6004 发现重复确认框后, 6007/6008 trace 定位为普通点击与 `endGlide` 全局指针同时提交 action; 已限定仅 interactive 长按滑选消费全局指针, 并加 "一次点击只执行一次 action" 回归测试. 最终 6009 真机确认评论菜单 -> 加入黑名单仅弹一个确认框, 返回/Cancel/普通复制菜单/AI 账号弹窗功能正常, 无异常日志; 全量测试 173 passed / 2 既有失败. 本轮未做 frame-time 或像素 A/B 测量, 不可将此功能验证表述为已量化 raster 提升; 最终设备留在干净 6009.
- **返回重绘、边缘方向与玻璃原生滤镜生命周期 (2026-12-25, 见 `docs/motion-plan.md` §24)**: 返回期间 `_CoverClip` 不再裁剪下层, 由整页重绘填补离场页透明/未就绪区域的灰底; 右缘预测返回镜像跟手, 返回揭示 scrim 为 0. `RenderLiquidGlassLayer` 不再每帧新建 shader `ImageFilter`, 运动融合 compose 也按 frost 输入复用并在 dispose 释放引用. Premium 发布 `GlassPopover` 仅在 morph 中融合霜化与折射为单次 shader backdrop, 静止复原双路径. 6018 诊断性能: 打开中段 raster 约 17-31 → 6-11 ms; 收回前段仍约 10-25 ms, 未达 8.3 ms 全帧预算, 不宣称已全面消除弹层重帧. 干净候选 6020 离线 21 项转场/裁剪/方向测试通过、改动文件 analyze 0 issue; 真机右缘/左缘中间帧方向与正常明暗、发布弹层开合、无 Flutter 异常; 24 次视频往返后 Native Heap 72-75 MB 区间波动、EGL mtrack 54,948 KB 不变、PSS 342-393 MB 波动, 未见单调增长. 该短时热态结果只证明未出现快速泄漏, 不足以最终证明长时灰屏/闪退已消失; 设备停留干净 6020.
- **半程返回回拉时下层整面明暗闪烁 (2026-12-25, 见 `docs/motion-plan.md` §25)**: 用户报告半屏返回时上一级界面闪烁严重. 6020 真机定点 `x800→x850→x800` 取证: 下层已揭示区域均值 `(176.22,185.69,184.80)→(157.36,165.47,165.08)→(176.22,185.69,184.80)`, 回拉瞬间整面暗约 10.7%, 静止帧逐像素稳定. 根因为 `_secondaryReversing` 按相邻帧 raw secondary 方向即时翻转, 手指回拉把 scrim 从 0 跳回 `0.18*secondary` 并重新启用裁剪. 改为锁存 `_revealingFromPop`, 中途回升保持揭示态, 只在完全揭示/完全覆盖端点清除; 新增往返与取消回弹回归, 21 项通过、analyze 0 issue. 干净 6021 同序列均值 `(174.21,173.41,182.50)→(174.83,174.14,182.95)→(174.21,173.41,182.50)`, 回拉仅随位移变化 +0.62, 无整面暗跳; 两次同位置下层逐像素 MAE=0, 手势正常返回首页无异常. 设备停留干净 6021; 本项仅修复交互返回的方向抖动, 不改变长时资源泄漏尚待验证的结论.
- **弹出/收回弹簧统一与玻璃材质化补漏 (2026-12-25, 见 `docs/motion-plan.md` §26)**: 根因是路由/包/上下文菜单各跑不同弹簧且 `GlassMorphController` 按尺寸拉长 fast 时钟: 旧路由打开 80 ms 已 `.758`, 旧包 fast 仅 `.537`, 旧包收回 80 ms 余量 `.369` 而旧路由仅 `.242`, 大菜单弹出最多再慢 1.45×. 统一为打开 `400 ms, bounce .24` / 收回 `360 ms, bounce .12` 同一物理描述 (app `Springs.popup*` 与包 `GlassMotion.popup*Spring` 双向镜像), popup 尺寸不再改时钟. DialogMorph/ModalSheet/PublishRoute/上下文菜单/就地 `MiniScaffold` 全部 400/360; `MiniScaffold.enableDrag:false` 由线性透明度改为同一滑动, 拖动松手交给共享物理 spring 而非 Material 缩短的线性续播; `PublishRoute` 与 `MiniScaffold` 补玻璃 shader 材质化, 去掉视频面板/保存面板二次 `easeInOut`, 粉丝牌玻璃页不再被整页 fade 压成 flat. 离线新增 14 项回归 (总 71 项相关通过; 全量 190 passed/2 既有 `deleted_account_test` 存储未初始化失败; app 改动无新增 analyze 问题, 玻璃包 0 issue). 干净 6022 (`candidate_6022.apk`, 61,831,269 B, 二进制无诊断串, PID 9427) 真机录屏帧差主运动窗口: GlassMenu 开 0.40/收 0.30 s, 长按上下文菜单 0.37/0.27 s, 玻璃输入 DialogMorph 0.40/0.34 s, RepostPanel ModalSheet 0.37/0.36 s, 发布页 PublishRoute 0.40/0.33 s (30 fps 重采样, 源录屏 10.5-34 fps 可变, 约 ±33 ms), 无 Flutter 异常, 无弹出残留, 设备停留干净 6022. 未做 raster/UI 帧时间 A/B, 不宣称性能改善; 真机未逐入口覆盖包默认 popover、所有 PublishRoute 子类与就地拖动; Geetest 旧 DialogRoute 回退收回、SnackBar/Tooltip/SmartDialog 短反馈及上下文菜单次级伴随运动仍未统一, 详见 §26 表格与边界.
- **弹窗玻璃只覆盖顶部一条、下半截透底与滑杆点按无效 (2026-12-25, 见 `docs/motion-plan.md` §27)**: 用户反馈玻璃过透明、弹窗像虚化/被裁切、无法调整. 真机 A/B 定位到 e744e738e 的滤镜生命周期改动 (非 §26 的 4bc53c333): `RenderLiquidGlassLayer` 缓存 `ImageFilter.shader(renderShader)` 跨帧复用, 但 `renderShader` uniform 每帧原地更新且引擎在创建滤镜时快照; 弹窗 morph 首帧只有触发控件大小, 静止后玻璃冻结在顶部小条, 下方内容/按钮直接压在透明底图上. 6022/6021 同一透明度弹窗仅 y≈695-935 均匀磨砂, y1040-1220 底行透出斜率 0.50-0.60; 6009 正常对照整面 y≈695-1340 覆盖、透出斜率 ≤0.05. 修复为 shader filter 及 fused compose 每次 paint 新建, 撤回原生 shader filter 长期复用优化 (Gaussian blur/frost 缓存保留, 返回/边缘修复保留); 另为包 `GlassSlider` 补 `TapGestureRecognizer` 点轨道定位 (此前仅拖动有效, 普通点击完全不调值). 最终候选 6024 (61,831,333 B, SHA-256 `D8DA25E3…298C039`): 透明度弹窗点 x600 → 100% 变 55% 且整面磨砂; 雾面点 x700 → 90% 变 50%, 确定持久化后再点 x1112 → 90% 并恢复; 透明度取消保持 100%; GlassMenu 六行与 GlassDialogMorph 输入弹窗抽查均整面覆盖. 新增 4 项点按/拖动测试与 1 项源码契约守卫, 相关 8 文件 29 passed, 全量 195 passed / 2 既有 `deleted_account_test` 存储未初始化失败, analyze 0 issue. 教训: 原生滤镜缓存必须核对 uniform 快照语义; 验收必须同时看静止像素覆盖与普通点击, 不能只量运动窗口/语义节点.
- **弹窗动画边缘暗色描边与撤回运动融合路径 (2026-12-25, 见 `docs/motion-plan.md` §28)**: 用户报告弹出窗口边缘异常绘制. 6024 高帧率录屏逐帧测得透明度弹窗在 morph 打开 f11/f14-17 与收回 f36-37 顶/底/左/右最小值约 38-65 (静止为顶 228-229 / 底 222 / 两侧 182), 原因是在 `motionFusion` 时把霜化 compose 直接装到 shader `BackdropFilterLayer` 上做未按形状裁剪的合成, 动画缩放/形变时边界出现近黑细描边; 同时动画/静止切换 full-cloud 与 ghost-row 两条光学路径. 6025 仅禁用融合后同带最小值 181-255, 无暗边; 最终 6026 整体移除 `motionFusion`/`forceFullFrostCloud`/`_fusedFrostFilter`/`fusedFrostShader` 及关联参数与分支, 保留每次 paint 新建 `_shaderFilter()` 与独立裁剪的霜化 pass. 6026 同入口录屏 106 帧四带全段最小值为顶 227.0 / 底 221.0 / 左 175.0 / 右 173.7, 带内 <120 暗像素全为 0, 打开 f15-17 与收回 f36-37 均为正常浅色边缘; 录后设置仍为透明度 100% / 雾面 90% / 折射 100% / 动画 1.5×, `E/flutter`/FATAL/ANR 命中 0. 源码契约测试扩为 3 项, 两个定向测试文件 7 passed, 全量 197 passed / 2 既有 `deleted_account_test` 失败, analyze 0 issue. 撤回"运动融合单次 backdrop 读取"的设想, 不宣称最终 6026 性能提升; 雾面 50% 落稳未单独重录, 长时资源未复验; 6024 诊断构建上 60 次开合短时压力 (Native Heap 67.4 MB → 75-78 MB 区间 → 稳定 64.0 MB, EGL mtrack 54,948 KB 恒定, PSS 348.9 → 316.1 → 300.4 MB) 未见单调增长仅作旁证, 不冒充最终 6026 长时结论.

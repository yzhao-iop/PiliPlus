# 弹出窗口液态玻璃折射: 分析与方案

状态: 已被全量 premium 切换取代 (2026-12-17). 用户明确要求所有玻璃面
(含底栏) 统一使用 `GlassQuality.premium`, 该档自带真实背景折射, 因此不再
需要本文方案 A 的自研单 pass 镜片叠层; 实施记录与真机测量见
`docs/motion-plan.md` 第 13 节. 2026-12-18 真机复测发现: premium 在
`frostOpacity: 1.0` 时进入 full-cloud 快路径只剩虚化, 未见真实折射; 已改为
ghost 路径 + 平面 face lens, 并把雾面程度 / 玻璃透明度 / 折射强度拆成三项
独立设置, 详见 `docs/motion-plan.md` 第 14 节. 本文保留作为背景分析与备选方案.

原状态: 待确认, 未实施. 本文回答"为什么二级弹出窗口没有底栏那样的
液态玻璃折射", 以及在不违背观感不降与 120 Hz 帧预算前提下的落地方案.

## 0. 结论

不是 shader 写不出来. 底栏的水滴镜片和弹层玻璃用的是两套渲染路径:

- **底栏**: 自研 `shaders/droplet_lens.frag`, 在按压期间以
  `ImageFilter.shader` 叠加一层真实折射: 圆角矩形 SDF 边缘折射 (
  `band = min(10dp, h * 0.18) * press`, 位移 `-14dp * press`), 边缘带内
  7 点光谱色散 (`0.5`), 外加高光描边与内阴影. 只在 `press > 0.01` 时
  创建, 覆盖面积仅一个胶囊.
- **弹窗/对话框/菜单/底面**: 全部是 `GlassContainer` 的
  `GlassQuality.standard` 档 (`LightweightLiquidGlass` +
  `lightweight_glass.frag`), 使用 `ios27Light` / `ios27Dark` 预设.
  standard 档的实时路径不绑定背景纹理 (`uBackgroundSize == 1`), shader
  只走 PATH B: 输出半透明染色、边缘高光与阴影, **没有任何背景采样与
  折射位移**. 模糊来自外层独立的 `BackdropFilterLayer` (blur + saturation).
  也就是说, 现在不是"折射弱", 而是弹窗路径里根本没有折射这一步.

## 1. 为什么现在是这样

1. **折射只在包的 premium 档**. `adaptive_glass.dart` 中
   `GlassQuality.premium` 且 Impeller 可用时才走 `LiquidGlass` +
   `liquid_glass_render.frag` (几何位移贴图、Snell/近轴透镜、3 点色散、
   rimLight/rimShade); 其余一律降级到 `LightweightLiquidGlass`.
   应用目前 27 处显式 `GlassQuality.standard`, 无一处 premium.
2. **premium 与既定性能约束冲突**. `docs/glass-performance-plan.md` §8
   明确"不切到 premium 档": premium 每个面持有独立合成层与背景纹理/几何
   捕获, 滚动面板与大尺寸对话框在 120 Hz 下成本高; 而弹窗形变场景在播放
   视频时 raster 已接近预算.
3. **ios27 预设本身也不是水滴风格**. 该预设为 premium 调校:
   `refractiveIndex 1.24`, `chromaticAberration 0`, 近轴透镜带只作用于
   边缘; 即使切 premium, 观感也是克制的 iOS 27 材质, 不会像底栏那样
   "水滴感"强.
4. **入场动效只有缩放/模糊/淡入**. `GlassMaterializeTransition` 做的是
   scaleFrom + 内容高斯模糊 + 淡入淡出, 没有折射形变; 底栏是按压时镜片
   膨胀、色散边缘出现.

## 2. 实现难在哪里

- **不难的部分**: 圆角矩形 SDF、边缘带折射、光谱色散、屏幕坐标到物理
  像素的换算、Impeller `ImageFilter.shader` 接入与透明度裁剪, 底栏
  `droplet_lens.frag` 已经跑通.
- **需要新做的部分**:
  1. 形状参数化: 胶囊之外还要支持 `GlassRadii.platter` (28) / `card`
     (16) / `chip` (8) 与底部面板的"仅上圆角", 且随弹层尺寸自适应
     边缘带宽度.
  2. 性能: 色散 7 点采样只能限制在边缘带内; 大尺寸对话框/面板若整面
     叠加第二层 `BackdropFilter`, 每帧多一次背景捕获, 需要实测并保证
     raster P90 <= 8.3 ms.
  3. 动效编排: 折射强度需要绑定路由动画/预测性返回进度/按压进度,
     静止时必须归零或零成本, 并遵循减弱动效.
  4. 与现有 standard 模糊层的叠放次序 (镜片在模糊玻璃之上还是之下),
     以及预测性返回手势中的连续性.

## 3. 方案 A: 单 pass 镜片叠层 (推荐)

复用底栏思路, 为弹层增加"仅在交互期间绘制"的折射镜片, 静止时零额外
开销, 不切 premium, 不改现有 standard 底.

- **Phase 1 (低风险, 先做)**:
  - 从 `droplet_lens.frag` 抽出通用 `shaders/glass_lens.frag`: 圆角
    矩形/上圆角 SDF、`uOrigin`/`uHalfSize`/`uRadius`、`uBand`、
    `uRefract`、`uDispersion`、`uRim`、`uInnerShadow`、`uProgress`.
  - 新增 `GlassLensOverlay`: 在 `GlassContainer` 之上以
    `ClipPath(platter)` + `BackdropFilter(ImageFilter.shader)` 绘制;
    仅当 `GlassEffect.isActive && ImageFilter.isShaderFilterSupported &&
    !isMotionDisabled` 且进度 > 0 时挂载; 非 Impeller 回退到现状.
  - 接入动效:
    - 对话框/菜单/弹出面板入场 300 ms 内镜片带随 `MotionCurves.sheet`
      从 0 展开到满再收回, 退场反向; 预测性返回进度直接驱动镜片强度.
    - `GlassOptionRow` / `SettingOverlayRow` / 菜单行按压时围绕行胶囊
      做小范围水滴镜片脉冲, 松手归零 (面积小, 成本低).
    - 底部面板仅上边缘带折射 + 入场/退场, 滚动过程中不启用.
  - 保持 `GlassRadii` 取圆角; 测试覆盖减弱动效/无 shader/零 ticker
    静止态.
- **Phase 2 (可选, 先测量再决定)**: 若希望静止态也有明显折射, 把弹窗
  单 pass 化 (用镜片 shader 同时完成模糊/饱和/染色, 替换 standard 的
  双层), 先做像素对比和 120 Hz 真机测量; 滚动底部面板继续保留 standard.

工作量估计: Phase 1 约 1-2 天 (shader + widget + 四个接入点 + 测试),
真机调参与性能验证约半天. 风险可控.

## 4. 方案 B: 弹出层切 premium 档 (不推荐作为默认)

临时把对话框/菜单的 `GlassQuality.standard` 改为 `premium` 可在真机
看到包的完整透镜与色散, 但: 与"观感不降 + 不切 premium"的不变量冲突,
大面板滚动时背景重捕获成本高; 且 ios27 预设色散为 0, 水滴感仍不如
底栏; 非 Impeller 平台表现不一致. 仅建议作为 Phase 1 的观感参考,
不作为发布路径.

## 5. 验收标准

- 新镜片仅在入场/退场/按压/预测性返回手势期间存在, 静止与滚动时
  不新增背景捕获.
- CPH2653 120 Hz: 对话框开关、菜单开关、视频底部面板、预测性返回
  拖动 raster P90 <= 8.3 ms, 无 > 33 ms 帧.
- 减弱动效与不支持 `ImageFilter.shader` 时与现状一致; 玻璃关闭路径
  完全不变.
- 底栏水滴折射与现有 standard 玻璃截图不回归.

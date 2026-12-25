# 全应用动效与动画性能提升计划

状态: 两轮实现完成, 自动化验证通过, 真机链接修复与性能复测通过 (见 §6, §8).

范围: 在 PiliPlus 1.1.4 (Flutter 3.47.9) 的液态玻璃预设之上, 建立统一动效
基础层, 升级核心交互动效, 并同步做不回退画质的动画性能优化. 玻璃关闭时的
Material 路径保持原样.

## 1. 动效基础层 (`lib/common/motion/`)

| 文件 | 内容 |
| --- | --- |
| `motion_clock.dart` | `MotionClock`: 把 `Pref.glassMotionScale` / `GlassMotion.durationScale` 统一映射为应用自绘动效的速度系数. 默认值 `1.5` 为参考节奏 (`referenceScale`), 映射为 `1.0`; `0` ("关闭") 映射为 `0`, 所有自定义动效直接落到终态并跳过 ticker; 玻璃未启用时恒为 `1.0`, 不触碰玻璃设置. |
| `reduced_motion.dart` | 双重减弱动效信号: `MediaQuery.disableAnimations` (Android "移除动画") 与平台 `AccessibilityFeatures.reduceMotion` / `disableAnimations` (iOS "减弱动态效果"). `MotionAccessibilityHost` 监听平台变化, 并把平台标志同步映射到 `MediaQuery.disableAnimations`, 让框架与 `liquid_glass_widgets` 内部动效同样降级; `shouldReduceMotion` / `isMotionDisabled` 同时考虑辅助功能与时钟 `0`. |
| `springs.dart` | `MotionSpring` (标称稳定时长 + 回弹量, 转成 `SpringDescription`), `Springs` 调色板 (`snappy`/`smooth`/`bouncy`/`jelly`/`tap`/`sheet`/`dock`/`page`/`hero`/`press`), `SpringCurve`/`MotionCurves`, `SpringFollower` (拖动/重定向保留速度), `AnimationControllerSprings.springTo`, `SpringRectTween`. |
| `pressable_scale.dart` | `PressableScale`: 基于 `Listener` 的按压缩放, 不参与手势竞技场; 45 ms 延迟防误触, 超过 `kTouchSlop` 或多指取消, 松手按当前速度回弹. 减弱动效/停用/时钟 `0` 时直接返回子组件 (零包装/零 ticker/零定时器). |
| `appear_in.dart` | `AppearScope` + `AppearIn` / `RiseIn`: 列表首屏/刷新的一次性交错上升淡入. 按稳定 id 记录会话内已出现项, 滚出再滚回、滑块复用、发生滚动/分页后均不重播; 子组件始终挂在 `AnimatedBuilder.child`, 动画前后树形一致, 图片不重挂载; 会话切换 (刷新成功 `CommonListController.listSession`) 才重播. 减弱动效时直接返回子组件. |
| `spring_slide.dart` | `SpringSlide`: 弹簧滑入/滑出, 中途翻转可见性保留动量; 减弱动效时静态定位, 无 ticker. |
| `page_transition.dart` | `MotionPageRoute` (继承 `GetPageRoute`), `GlassSpringPageTransition`, `GlassSpringPageTransitionsBuilder`, `MotionRouter`. 详见 §2. |
| `motion_hero.dart` | `MotionHero` / `fromHero` / `createEndRectTween`: 弹簧 Hero 矩形补间, 源/目标圆角形变 (`ClipRRect` 插值), 飞行中安全区过渡, 减弱动效时退化为普通子组件 (不做飞行). |

所有自定义动效在减弱动效或速度 `0` 下都不创建/不调度 ticker; 玻璃关闭时
仍走原有 Material 动画路径 (时长、曲线不变).

## 2. 视觉动效升级

### 2.1 页面转场与返回手势 (`lib/common/motion/page_transition.dart`, `lib/main.dart`)

- 玻璃启用、`Pref.pageTransition` 为默认 `Transition.native` 且非
  iOS/macOS/Fuchsia 时, 入栈页面从右侧滑入 (`MotionCurves.page`, 临界阻尼
  不撞边), 旧页面向左退让 `28%` 并叠加最多 `18%` 黑色遮罩; 入栈与退场均为
  300 ms (与 GetX 默认一致, 返回不再额外加速或拖慢), 均受 `MotionClock` 缩放.
  其它 `Pref.pageTransition` 选项、玻璃关闭路径、桌面/iOS 路径继续走 GetX
  原有 transition 分支.
- 兼容 GetX: 不修改 GetX 源码. `MyApp.build` 通过 `MotionRouter.install` 把
  `Routes.getPages` 装入 GetX 路由树, `GetMaterialApp` 传入 `getPages: null`
  并接管 `onGenerateRoute` / `onGenerateInitialRoutes`; 内部复用 GetX 的
  `PageRedirect` (中间件、参数、重定向、unknownRoute) 后构造
  `MotionPageRoute` (`GetPageRoute` 子类), 所以 `Get.toNamed` / `Get.offNamed`
  历史与参数行为不变. 同时覆盖 `canTransitionTo` 以让出栈页面参与视差, 并
  覆盖 `popGestureInProgress` 报告拖拽返回状态.
- 左侧 24 px 边缘拖拽返回: 自定义
  `HorizontalDragGestureRecognizer` 只在左边缘且路由可 pop 时接收; 拖动直接
  驱动路由 controller, 松手值 < 55% 或右滑速度 > 650 px/s 触发 pop, 否则用
  `Springs.page` (300 ms) 带速度弹回. 收尾使用会话号避免组件销毁后回调.
- 模态/发布页/图库 (非 GetX `PageRoute`): `PublishRoute` (300 ms),
  `HeroDialogRoute` (进入 300 ms / 返回 300 ms) 在玻璃启用时使用
  `MotionCurves.sheet`/`MotionCurves.smooth` 与 `MotionClock` 时长; 玻璃关闭
  时保持原时长与曲线. 窗口类转场统一保持 stock 300 ms 节奏, 只有底栏水滴
  与底栏退场使用较慢的软弹簧.
- Android 预测性返回 (Predictive Back): `AndroidManifest.xml` 开启
  `android:enableOnBackInvokedCallback="true"`. `GlassSpringPageTransition`
  传入所属 `PageRoute` 并注册 `WidgetsBindingObserver`, 处理系统
  `flutter/backgesture` 的 `startBackGesture` / `updateBackGestureProgress` /
  `cancelBackGesture` / `commitBackGesture`: 手势期间直接把 `1 - progress`
  写入路由 controller 并线性跟手 (不叠加弹簧曲线), 当前页右滑同时下层目标页
  随 `secondaryAnimation` 视差/遮罩淡出而显露, 即返回时可见将要返回的界面;
  取消时 `forward()` 弹回, 提交时从当前进度直接 `navigator.pop()` 并从手指位置
  连续退场 (覆盖 Flutter 默认 `reverse(from: upperBound)` 会导致的瞬间跳回).
  系统返回键 (`isButtonEvent`) 不拦截, 走普通 pop. 玻璃关闭路径与其它 route
  仍按原路径.

### 2.2 按压回弹

- `VideoCardV` (`0.96`), `VideoCardH` (`0.975`), 设置页 `normal_item` /
  `switch_item` / `popup_item` (`0.985`) 包在 `PressableScale` 中; 弹出菜单
  兄弟节点在缩放之外.
- 玻璃包内 `GlassButton` / `GlassPillButton` / `GlassIconButton` 已带
  press-scale 与饱和动画且读取 `GlassAccessibilityData.reduceMotion`, 本次
  `MotionAccessibilityHost` 把平台减弱动效同步进 `MediaQuery.disableAnimations`
  后它们也随系统降级; Material fallback 不改动. 自绘 FAB (GlassExtendedFab)
  复用 `GlassPillButton`, 不重复包 `PressableScale`.

### 2.3 列表卡片交错入场

- `CommonListController.listSession` (`ValueNotifier<int>`) 仅在刷新成功且
  列表被替换时自增, 分页不触发; `onClose` 中释放.
- 推荐页 `lib/pages/rcmd/view.dart` 与热门页 `lib/pages/hot/view.dart`:
  `ValueListenableBuilder` 包 `AppearScope(session: controller.listSession)`,
  子 `CustomScrollView` 作为缓存 child 不随 session 重建; 卡片用 `RiseIn`
  包住 `VideoCardV`/`VideoCardH`, id 取 `bvid`/`aid` (回退 index).
  刷新时同位置子组件 State 不变, 图片不重载; 滑动、回滚、分页不重播.
- 其它列表页可按同一模式接入; 首轮只改首页推荐与热门两个主列表, 第二轮已接入订阅/稍后再看/关注列表 (见 §8), 避免一次扩大改动面与性能风险.

### 2.4 底部导航与胶囊指示器

- `FloatingNavigationBar` 使用贯穿式玻璃胶囊 (圆角取
  `GlassRadii.capsule`), 按 `liuran001/WeChat-LiquidGlass` 的
  `DropletDragController` / `Spring` / `DropletPanel` / `LiquidGlassPanel`
  逐项移植水滴选中动效:
  - 引入 `lib/common/motion/damped_spring.dart` (`DampedSpring`), 复刻参考的
    五个独立弹簧: `value` (阻尼比 1.0, 刚度 1000, 阈值 0.001, 单位为 tab
    槽), `velocity` (0.5, 300, 0.01), `press` (1.0, 1000, 0.001), `scaleX`
    (0.6, 250, 0.001) 与 `scaleY` (0.7, 250, 0.001); 半隐式欧拉积分子步
    ≤ 1/240 s、单帧步长钳制 64 ms, 满足阈值时吸附目标并停表. 按压进入沿用参考
    参数; 收回经 `retune` 改为较软的释放弹簧 (press 刚度 260 / 阻尼比 1.0,
    scaleX 140 / 0.72, scaleY 160 / 0.76), 保持 value/velocity 连续, 半程
    收回时间约 120 ms、整体稳定约 650-690 ms (原参考约 80-90 ms / 520-670
    ms), 避免气泡松手瞬间快速收缩带来的生硬感.
  - 位置速度按参考采样: 仅在真实时间累计 ≥ 8 ms 时由 `value` 变化率采样,
    除以 `max(1, tabCount - 1)` 归一为每 tab 每秒; 形变公式逐字对应参考
    `scaleX = scaleXSpring / (1 - along)`、`scaleY = scaleYSpring *
    (1 - across)`, 其中 `v = velocity.value / 10`, `along = clamp(v * 0.75,
    ±0.2)`, `across = clamp(v * 0.25, ±0.2)`.
  - 按下/切换/拖拽均驱动 `press = 1`, `scaleX = scaleY = 78 / 56 ≈ 1.393`;
    按在 droplet 上才起按, 点击其它 tab 时由选中变化触发按压与镜片; 参考的
    host 增长 (`grow = 1 + 8dp * p / barWidth`) 施加于底栏玻璃/真实 tab/
    droplet 整体. 松手仅在 `value` 距目标进入 `max((N - 1) * 0.025, 0.001)`
    后才把 press/scale 弹回 1/0 (释放阶段走较软的弹簧).
  - 横向拖拽用 `animateTo` 让 `value` 弹簧跟随手指, 不再直接 `jumpTo` 或注入
    甩动速度; 松手取 `round(value.target)` 吸附并触发切换, 取消时回到当前选中.
  - 视觉由单一 `shaders/droplet_lens.frag` (`ImageFilter.shader` 绑定
    `BackdropFilter`) 完成全部镜片光学, 不再叠加第二个背景滤镜: 静息 droplet
    为槽宽 × 56 dp 圆角胶囊 (dark 白 10% / light 黑 5%) 随 press 淡出; 整个
    droplet 叠加 3.1% 黑按压染色, 绘制 1.1× 放大 (每个 tab 绕自身中心缩放)
    且按各自真实选中/未选中图标与文字样式着色的 tab 副本 (不再把全部 tab 染成
    选中色; 副本内容缓存为 AnimatedBuilder child); 镜片对底栏内的玻璃与副本做
    圆角矩形 SDF 边缘折射 (band = 10dp * p, 位移 -14dp * p) 与 7 点光谱色散
    (aberration 0.5), 对溢出底栏的页面区域 (胶囊凸出上下的窄条) 用 5 点模糊 +
    1.5 饱和度 + 40% `surfaceContainer` 染色并只取样一次 (不做色散); 同一着色器
    内还计算 1 dp 白色高光描边 (12.2% * p) 与内阴影 (半径 8dp * p, 黑 15% * p,
    二次衰减), 取代原先 `CustomPaint` 的 `MaskFilter.blur` 内阴影. 着色器
    按 Flutter `ImageFilter.shader` 全屏 backdrop 坐标契约 (`u_size` 物理尺寸 /
    `u_viewLogical` 逻辑尺寸, bar 原点由 `localToGlobal` 传入) 把 droplet 画在
    屏幕正确位置. 真实 tab 不再缩放, 且在 droplet 激活时用 even-odd 裁剪路径从
    droplet 区域裁掉 (`_OutsideCapsuleClipper`, 不再每帧 `Path.combine`), 避免
    被页面模糊/染色产生图标残影、阴影和颜色突变. 底栏交互层只保留 1.2 dp 白色
    描边 (深色 12% / 浅色 18% * p), 移除会造成点击瞬间整条底栏泛白的 plus 白色
    wash 与径向 bloom. 无 Impeller shader 时回退到相同分层但不做折射.
  - `GlassAmbientBackground` 由顶部 primary → 中部 canvas → 底部 tertiary 的
    渐变改为纯 `canvasColor` 纯色背景 (全应用生效): 原渐变在暗色模式下呈现
    "上下亮、中间黑", 亮色模式下也会轻微染整页, 现与非玻璃态背景一致.
  - 玻璃菜单项 / 设置行 (`GlassOptionRow`, `SettingOverlayRow`) 的按压 wash
    不再瞬间出现 (`Duration.zero`), 改为与其他状态一致的 150 ms easeOutCubic
    渐入渐出.
  - 所有目标项保留 `FloatingNavigationDestination` 选中态动画; `Ticker` 在
    弹簧静止且无 pending release/drag 时停止. `MotionClock` 速度设置缩放物理
    步长; 减弱动效/速度 0 时直接跳到选中位置, 无 ticker、无镜片与 host 膨胀,
    拖动改为即时移动到最近 tab. `_NavigateDestinationBuilder` 的选中动画
    时长默认 420 ms 纳入时钟缩放.
- `main/view.dart` 底栏显隐由 `AnimatedSlide` 改为 `SpringSlide` (弹簧, 保留
  动量), 减弱动效时静态定位; 出现用 `Springs.dock` (420 ms, bounce 0.32),
  消失改用新的 `Springs.dockHide` (680 ms, bounce 0.18), 通过 `SpringSlide.hideSpring`
  传入, 让底栏下滑退场明显更缓. 同步模式 (`barHideType=sync`, 默认) 原先用
  `FractionalTranslation` 直接线性跟随 `barOffset`, 甩动时约 100 ms 整条底栏
  即消失; 现改由 `SpringFractionalTranslation` (`lib/common/motion/spring_slide.dart`)
  用 `SpringFollower` 以弹簧追随 `barOffset / Style.topBarHeight`, 隐藏方向用
  `Springs.dockHide`、回退方向用 `Springs.dock`, 输出钳制在 `[0, 1]` 避免回弹
  越过停靠位, 减弱动效时仍直接定位无 ticker.
- `GlassTabBar`: 点击切换改用 `SpringCurve.smooth` + `Springs.page.duration`
  (300 ms, 恢复原 TabController 默认节奏) 并按 `MotionClock` 缩放; 拖拽切页
  仍由 `TabController` 驱动, 指示条拉伸逻辑保留; 减弱动效直接设 index.
- `RefreshIndicator_`: 减弱动效时不播收回动画, 初始化时长按 `MotionClock` 缩放.

### 2.5 弹层 / 对话框 / 底部面板

- `glass_dialog.dart`: 玻璃对话框使用 `MotionCurves.sheet` 与
  `Springs.sheet` (300 ms, 经 `MotionClock` 缩放), 退场反转曲线; 减弱动效时
  时长 `0` 且 `_GlassDialogEntrance` 直接输出完整 platter (保留从触点展开的
  `GlassMaterializeTransition` 玻璃材质形变).
- `glass_bottom_sheet.dart`: 同样统一 `AnimationStyle` (正常进入 300 ms
  `MotionCurves.sheet`, 退出 220 ms 缩短), 减弱动效时长 `0` 并跳过材质形变包装.
- `GlassProgress`: 减弱动效时给包内无限进度指示传静态 value, 停掉重复动画;
  Material fallback 不变.
- `ExpandablePanel`: 减弱动效时直接返回展开/收起结果, 不建动画控制器.

### 2.6 Hero 封面飞行与圆角形变

- `MotionHero` 已接入: 图片网格 (`image_grid_view.dart`) ↔ 图库
  (`gallery_viewer.dart`), 文章页图片 ↔ 图库, 收藏夹/订阅/动态/我的收藏与
  订阅卡片 ↔ 收藏夹/订阅详情 (圆角统一取 `Style.mdRadius`).
- 图库侧 `preferForFlight: true`, 飞行中在动画 `ClipRRect` 内绘制未裁剪大图,
  圆角从卡片 10 px 平滑过渡到 0; 矩形补间使用 `Springs.hero` 欠阻尼轻回弹;
  GoRouter/旧 `fromHero` 调用点保留导出兼容.
- 减弱动效时 `MotionHero` 返回原 child, 不做 Hero 飞行.
- 视频卡片 → 播放器页封面 Hero 本次未接入: 播放器页含平台视图与复杂生命周期,
  飞行中重建封面风险高, 留待单独验证.

### 2.7 加载骨架 / 跑马灯 / 展开收起

- `Skeleton`: 改为 `TickerProviderStateMixin` + `WidgetsBindingObserver`;
  应用进入后台暂停, 减弱动效或时钟 `0` 时释放 controller 并直接返回子组件
  (无 `ShaderMask`); 动画只通过 `ShaderMask` 的 shader 移动, `AnimatedBuilder.child`
  缓存骨架树, 不重建整棵占位子树.
- `M3ELoadingIndicator`: 应用后台 / `TickerMode` 关闭时暂停, 恢复时从当前值
  续播; 减弱动效时释放 controller, 渲染静态 `RawM3ELoadingIndicator` (无
  ticker); 生命周期恢复不再从 0 重启.
- `Marquee`: render object 接收 `motionDisabled` 并在运行时响应变化; 减弱动效
  时取消 ticker 并居中静止; 滚出/被覆盖由 `TickerMode`/`ContextSingleTicker`
  自动暂停; 不可见或未溢出时不启动 ticker.
- `AnimatedHeight` / `AnimatedMultiHeight`: 时长经 `MotionClock` 缩放; 减弱动效
  时直接 `snapToEnd` (无 ticker), 运行时切换为减弱动效也会即时吸附.

## 3. 动画性能优化

- **GlassBackdropGroup**: 首页 (`lib/pages/home/view.dart`) 把搜索胶囊与
  `GlassTabBar` 这组互不重叠的顶栏玻璃面放入
  `GlassBackdropGroup(enabled: GlassEffect.isActive)`, 共享一次背景捕获;
  不包裹 Navigator/页面栈/重叠玻璃, 不改变布局、圆角、模糊与颜色.
- **不启用 `GlassScaffold` / hoisted 迁移**: 评估后放弃. 现有页面使用普通
  `Scaffold` + 多点独立 `GlassSurface`, 迁移到 `GlassScaffold` 会改变背景
  层、边缘渐隐与滚动内容布局, 无法保证静态截图逐像素一致; `hoisted` 还要求
  premium 档, 与当前 standard 路径不符. 用 `GlassBackdropGroup` 做局部无损
  共享即可.
- **`liquid_glass_widgets` 1.27.0 → 1.30.0 评估**: 上游 1.30.0 与本地 1.27.0
  有 63 个文件差异及新增文件, 并包含本地补丁需要重新合并的改动; 其中 iOS
  27 亮度/外观行为有可见变化, 违反"静态画面尽量逐像素一致"的验收口径;
  Android 侧可量化的收益有限. 本次保持 1.27.0, 不动 `third_party` 与
  `pubspec.lock`, 留待单独升级验证.
- **无限重复 ticker 审计**: `AnimationController.repeat(` 在 `lib/` 中只剩
  `Skeleton` 一处, 已接入生命周期与减弱动效暂停/释放; `M3E` 的 Spring 循环
  与 `Marquee` ticker 同样受 `TickerMode` (Navigator 非当前路由/离屏自动
  静音) 与生命周期控制; `RefreshIndicator` 只有交互期间运行.
- **重建与图层卫生**: `Skeleton`、`SpringSlide`、`PressableScale`、`AppearIn`、
  `MediaQuery` 过渡等均把子树放到 `AnimatedBuilder.child` 或常量子树,
  避免逐帧重建整棵卡片; 既有 `RepaintBoundary` (底栏指示器等) 保持.
- **不降画质**: 未降低模糊半径、透明度、圆角、刷新率, 未减少玻璃面数量, 未
  修改 PNG/截图静态外观. `GlassRadii` 约束保持不变.

## 4. 测试与静态检查

新增 59 个测试 (全部通过):

- `test/common/motion/springs_test.dart`: 时钟映射/零速/夹取, 弹簧数学与曲线
  端点/过冲, `SpringFollower` 动量/重定向/吸附/dispose, `springTo` 零时长同步
  完成, `SpringRectTween`/裁切补间.
- `test/common/motion/reduced_motion_test.dart`: `MediaQuery.disableAnimations`,
  显式 scope, 平台 `reduceMotion` / `disableAnimations` 监听与 MediaQuery 映射.
- `test/common/motion/pressable_scale_test.dart`: 减弱/停用零包装, 延迟下压,
  快速点击/拖动取消, 子组件 State 保持, dispose.
- `test/common/motion/appear_in_test.dart`: 交错节奏, 刷新会话重播且不重挂载,
  滚动/复用不重播, 新 id 吸附, 减弱动效直接子组件, 待触发定时器 dispose.
- `test/common/motion/spring_slide_test.dart`: 弹簧显隐/中途重定向, 减弱动效
  静态定位, dispose.
- `test/common/motion/page_transition_test.dart`: MotionRouter 生成/未知路由/
  幂等安装, 转场平移与遮罩, 边缘拖拽 pop/回弹/内侧忽略, 减弱动效, builder,
  dispose.
- `test/common/motion/floating_navigation_bar_test.dart`: 胶囊随选中移动/拉伸,
  减弱动效吸附, 行程中 dispose.
- `test/common/motion/widgets_motion_test.dart`: Skeleton/M3E 生命周期与
  `TickerMode` 暂停恢复, 减弱动效静态化无帧调度, Marquee 减弱暂停恢复与
  dispose.
- `test/pages/common/common_list_controller_test.dart`: 刷新自增 `listSession`、
  分页不自增、空刷新也开会话、`onClose` 释放.

静态检查:

- `flutter analyze lib/common/motion test/common/motion test/pages/common`:
  0 issues.
- 全仓 `flutter analyze`: 98 个既有 info/warning (未改动的旧文件, 如
  `glass_dialog.dart` 既有 `use_null_aware_elements`, `refresh_indicator.dart`
  既有 `prefer_const_declarations`, 其余历史警告), 无新增 error/warning; 本次
  改动文件未新增问题.
- `flutter test test/common/motion test/pages/common`: 59/59 通过.
- 全量 `flutter test`: 84/86 通过; 2 个既有失败 (`test/utils/accounts/
  deleted_account_test.dart` 期望 `GStorage.setting` 已初始化而抛出
  `LateInitializationError`), 与本次改动无关且单独运行同样失败.
- WSL 环境缺少 GTK3/X11 开发头文件, `cnativeapi` 的宿主原生资产 hook 无法
  编译; 测试通过 `FLUTTER_NATIVE_ASSETS=false FLUTTER_DART_DATA_ASSETS=true`
  跳过宿主 code-asset 编译, 仅影响测试宿主, 不影响 Android 构建.

## 5. 基线参考 (`docs/glass-performance-plan.md` §9)

本次未改动玻璃模糊/透明度/圆角/玻璃面数量, 静态外观理论上保持不变, 但
`GlassBackdropGroup` 共享背景捕获的采样一致性仍需真机截图比对确认. 既有
基线 (设备 CPH2653, 120 Hz, CI profile 包, 原地覆盖):

| 场景 | 既有基线 |
| --- | --- |
| 首页滚动 | P90 raster 7.7 ms |
| 设置页滚动 | P90 raster 4.2 ms (W3 后 2.3 ms) |
| 首页卡片弹层 | P50 8.2 ms |
| 设置 push/pop | P90 2.4 ms |
| 视频底部面板 (播放中) | P50 11.0 ms; 暂停态 W2+W4 P90 3.7-3.8 ms, max 14.6-16.7 ms |
| 验收口径 | 120 Hz P90 raster ≤ 8.3 ms, 无 > 33 ms 帧, 静态截图逐像素一致 |

## 6. 真机验证状态

- **CPH2653 设备 (第二轮)**: 设备已通过无线 adb 在线, 完成 `adb install -r`
  覆盖安装 profile 包 (正常包名 `com.example.piliplus`, versionName
  `1.1.4-profile` / versionCode 5900, 61.5 MB), 应用启动正常, 日志无异常.
  `b23.tv` 短链通过显式 VIEW Intent 在站内解析并打开视频页; 空降助手设置页
  显示官方服务器状态正常, 服务器地址已迁移到 `https://bsb.prts.cc`, 备用
  地址为旧版社区服务器, 本地数据库保留. 未清空设备日志.
- **第一轮历史状态**: 会话期间无线调试设备曾为 offline, `adb reconnect
  offline` 后从设备列表消失, 历史直连地址 `192.168.100.246:40353` 超时; 第一
  轮真机测量/截图比对因此延后, 第二轮补测数据见 §8.
- **本地构建**: WSL Flutter 3.47.9 + Android SDK 37/NDK 28.2 本地 profile arm64
  构建通过: `flutter build apk --profile --target-platform android-arm64`
  成功产出 `app-profile.apk`, 正常包名 `com.example.piliplus`,
  版本名 `1.1.4-profile` / versionCode 5900 (第二轮 61.5 MB; 第一轮 62.3 MB);
  Rust `pili_net` aarch64 编译与 Gradle `assembleProfile` 均成功. 构建副本位于
  `/home/yzhao/pili-motion` (未改动工作树与 `pubspec.lock`).

## 7. 已知延后项

1. 视频卡片 → 播放器页 Hero 飞行 (平台视图/生命周期复杂).
2. Android 预测性返回 (`enableOnBackInvokedCallback`) 全局迁移.
3. `liquid_glass_widgets` 1.30.0 升级与本地补丁合并.
4. `GlassScaffold` / hoisted 玻璃面迁移 (需先做像素一致性验证).
5. 其它二级列表页的交错入场接入: 第二轮已接入订阅, 稍后再看, 关注列表;
   其余二级列表仍可按同一模式逐步接入.
6. 真机首页卡片弹层, 视频底部面板复测与玻璃共享背景截图逐像素比对 (第二轮
   已在 CPH2653 完成首页滚动, 设置页滚动, 设置 push/pop 复测, 见 §8).

## 8. 第二轮优化与真机验证 (2026-12-17)

- **列表入场扩展**: 订阅页 (`lib/pages/subscription/view.dart`), 稍后再看
  (`lib/pages/later/child_view.dart`) 与关注子页
  (`lib/pages/follow/child/child_view.dart`) 接入
  `ValueListenableBuilder(listSession)` + `AppearScope` + `RiseIn`, id 分别取
  `SubItemModel.id` / `VideoCardHLater.bvid` / `FollowItemModel.mid`; 刷新重播,
  滚动与复用不重播, 减弱动效直接输出子组件.
- **GlassTabBar 帧内分配**: 选中滑块 `BoxDecoration` (渐变, 边框, 阴影) 从
  `AnimatedBuilder` 内移到 build 阶段只构造一次, 避免标签切换每帧重建装饰对象;
  静态外观与动画轨迹不变.
- **站内链接回归修复**: `UrlUtils.parseRedirectUrl` 按原 URL 直接 HEAD 探测
  (不再给 `b23.tv/<id>` 追加结尾斜杠, 否则返回 200/JSON -404 而无 Location),
  支持相对 Location; `PiliScheme` 新增 `bili2233.cn` 短链 host. 新测试
  `test/utils/url_utils_test.dart` 与 `test/common/motion/router_integration_test.dart`
  覆盖探测 URL 与真实路由名解析.
- **空降助手更新**: 默认服务器改为官方 `https://bsb.prts.cc`, 旧版社区
  worker 作为默认备用; 自动迁移旧社区主服务器/失效域名; HTTP 层按服务器类型
  选择官方 (`/api/skipSegments`, `/api/userInfo`, `userID`) 或社区
  (`/api/segments`, `/api/contributionStats`, `token`) 方言; 新增 AIGC 四个
  整片类别 (`aigc_voiceover`/`aigc_script`/`aigc_video`/`aigc_overall`) 与
  `Pref.blockSettings`/`Pref.blockColor` 按索引迁移, 保留用户设置与颜色;
  实现 `mute` 片段真实静音/恢复 (含 `Pref.blockMute` 开关), `full`/`poi`
  不参与跳过, 未知分类与动作安全忽略, 并保留本地数据库与投票/提交/搬运绑定.
- **GlassPerfProbe 复测 (CPH2653, 120 Hz, profile 1.1.4-profile+5900, 正常包名
  覆盖安装, 未清设备日志; 单轮 1800 帧滚动窗口)**:

| 场景 | UI p50/p90/p99 | raster p50/p90/p99 | raster max | over 8.3 ms | glass |
| --- | --- | --- | --- | --- | --- |
| 首页滚动 (连续快滑 17 s) | 0.6-0.7 / 1.7-2.0 / 7.0-7.3 ms | 4.2-4.5 / 8.5 / 11.3 ms | 21.1 ms | 12.5-14.7% | 3 (43.3-47.0 万px) |
| 设置页滚动 (18 s) | 0.7 / 1.3 / 1.6-1.8 ms | 1.2-1.4 / 1.6 / 2.3-3.4 ms | 10.8 ms | 0.1-0.2% | 3 (64.2 万px) |
| 设置页连续 push/pop (22 s) | 0.8 / 1.6 / 12.4 ms | 1.5 / 1.9 / 8.0 ms | 12.4 ms | 0.3% | 3 |

  设置页滚动 P90 从既有基线 4.2 ms 降至 1.6 ms, push/pop P90 从 2.4 ms 降至
  1.9 ms; 首页在快速连续滑动下 P90 8.5 ms, 略高于既有基线 7.7 ms 与 8.3 ms
  预算, 该轮为单轮快滑脚本, 尚未做多轮/慢速滑动对照; 首页卡片弹层与视频
  底部面板本轮未复测, 共享背景的静态截图逐像素比对仍待补做.
- **测试与检查**: 全量 `flutter test` 通过 100 项, 2 项既有失败
  (`test/utils/accounts/deleted_account_test.dart` 的 `GStorage.setting` 未初始化,
  与本次改动无关); 本轮新增 14 项 (`url_utils_test` 2, `router_integration_test`
  1, `sponsor_block_server_test` 2, `sponsor_block_test` 5,
  `sponsor_block_pref_test` 4); 改动文件 `dart analyze` 无新增 error/warning
  (仅余既有 info).

## 9. 微信式水滴底栏 (WeChat-LiquidGlass 源码移植, 2026-12-17)

- **实现**: 依据 `liuran001/WeChat-LiquidGlass` 0.2.3 源码 (`DropletDragController`,
  `Spring`, `DropletPanel`, `LiquidGlassPanel`, `LiquidGlassInstaller`) 重做
  `FloatingNavigationBar`, 取代首版近似实现 (移除 `_DropletTabScale` 真实 tab
  缩放与 `Springs.droplet*` 旧令牌):
  - 新增 `lib/common/motion/damped_spring.dart` (参考 `Spring` 精确积分) 与
    `test/common/motion/damped_spring_test.dart` (5 项: 临界阻尼无过冲,
    欠阻尼过冲回摆, 换目标保留速度, 大步长钳制/子步稳定, snapTo 即停).
  - `FloatingNavigationBar` 内部 `_DropletMotion` 驱动五个弹簧 (位置/速度/
    按压/双轴缩放), 速度由 `value` 每 ≥ 8 ms 采样并以 tab 数归一; 位置欠阻尼
    拉伸公式、78/56 = 1.393× 按压膨胀、8 dp / barWidth host 增长、2.5% 范围
    释放阈值、拖拽弹簧跟随与最近 tab 吸附均与参考一致; 真实 tab 保持 1×.
  - 视觉层重写: 静息槽宽胶囊 (dark 10% 白 / light 5% 黑) 随 press 淡出;
    按压时仅对 droplet 溢出底栏的页面区域做 4 dp 模糊 + 1.5 饱和度与 40%
    `surfaceContainer` 染色, 底栏内保持原玻璃面; 整个 droplet 叠加 3.1%
    按压暗化, 再绘制清晰 1.1× 放大且选中着色的全部 tab 副本, 最后经新着色器
    `shaders/droplet_lens.frag` (仅 SDF 边缘折射 10dp*p / -14dp*p 与 7 点
    色散 0.5, 不再对图标/副本做饱和度) 渲染; 叠加 1dp 白色高光 12%*p、
    内阴影 15%*p 与底栏 6%*p 白色 wash + 12%*p 径向 bloom + 深浅主题描边.
    真实 tab 在 droplet 激活时从 droplet 区域裁剪掉, 消除被模糊的图标残影、
    阴影和颜色突变. `pubspec.yaml` 注册 shader; 非 Impeller 环境回退为相同
    分层但不做折射. 着色器按 Impeller `ImageFilter.shader` 的 BackdropFilter
    全屏物理坐标契约映射 (`u_size`/`u_viewLogical` + `localToGlobal`), 修复
    首轮集成时的全屏错位与整屏输出.
  - 减弱动效/速度 0 时无 ticker、无镜片、无 host 缩放, 拖动即时吸附; 正常
    路径在弹簧静止且无 pending release/drag 时自动停表.
- **测试与检查**:
  - `test/common/motion/floating_navigation_bar_test.dart` 重写为 8 项: 静息
    胶囊宽度/无镜片, 按住膨胀到 78/56 与 host 增长/镜片出现/释放复位, 非
    droplet 处按下不触发, 点击切换的按压-位移-释放, 拖拽弹簧跟随与吸附,
    减弱动效点击跳变无 ticker, 减弱动效拖拽即时吸附, 行进中 dispose 正常.
  - `test/common/motion` 67/67 通过; 全量 `flutter test` 124 passed, 2 项既有
    失败 (`test/utils/accounts/deleted_account_test.dart` 的 `GStorage.setting`
    未初始化, 与本次改动无关); `flutter analyze` 改动文件 0 issue.
- **真机构建与验证** (CPH2653, 正常包 `com.example.piliplus`, profile
  `1.1.4-profile+5900`, `adb install -r` 原地覆盖, 未清设备日志, 动画缩放 1.0):
  - WSL profile arm64 构建成功, APK 76.5 MB, sha256
    `7201069ff327ec3491346991f4e5a25461bcb7a43b960d420167dea83d426260`,
    复制到 `C:/Users/jnmjt/AppData/Local/Temp/motion-apk/PiliPlus_android_1.1.4-profile_arm64-v8a.apk`.
  - 静息: 首页 droplet 为 83.3 dp 槽宽胶囊, 玻璃底栏正常.
  - 按住首页 1 s (`input motionevent DOWN`): 水滴膨胀至约 116 × 78 dp
    (含 host 1.031× 约 120 × 80 dp), 明显凸出底栏上下缘; 镜片内显示
    磨砂 + 表面染色 + 1.1× 放大选中色副本, 高光/内阴影可见.
  - `input swipe 386 3007 720 3007 1600` 从首页拖向动态: 中途截图 (v5b_drag_mid)
    可见水滴跟手位移并横向拉伸, 边缘折射明显、左右下角 7 点色散彩虹边、镜片内
    同时显示放大着色的首页/动态 tab 副本, 页面仍停留首页; 松手吸附到动态
    (v5b_drag_end) 且页面切到动态.
  - `input tap 1053 3007` 从动态切到我的: 切换瞬间/接近落位仍处于按压镜片
    状态 (v5b_tap_mid), 落位后镜片收回、静息胶囊停在我的 (v5b_tap_end);
    随后点首页恢复 (v5b_final).
  - 截图存 `C:/Users/jnmjt/AppData/Local/Temp/motion-verify/` (`v5b_rest.png`,
    `v5b_press.png`, `v5b_drag_mid.png`, `v5b_drag_end.png`, `v5b_tap_mid.png`,
    `v5b_tap_end.png`, `v5b_final.png` 及对应 `*_crop.png`); `logcat` 最近
    800 行无 `E/flutter` / FATAL EXCEPTION / AndroidRuntime / 着色器报错;
    应用最终停留在首页 tab, 进程存活.
- **备注**: 用户设备 Hive 设置 `floatingNavBar=true`, `enableMYBar=false`,
  `enableGlassEffect=true`, `glassMotionScale=1.5` (默认参考节奏). 非悬浮底栏
  (MD3 `NavigationBar` / 旧 `BottomNavigationBar`) 未改动, 仍是 Material 原动画.

## 10. 水滴底栏反馈修正与真机验证 (2026-12-17)

针对用户连续反馈 (点击时图标/阴影突变、全应用点击突然变色、暗色模式上下亮中间黑、
过渡仍略卡顿、气泡收缩过快、底栏消失过快, 以及 "返回窗口也改慢/各种窗口切换都慢了")
完成第六轮修正, 并将方案重新划分为 "窗口快速切换 + 底栏专属软弹簧":

- **重新划分动效策略 (窗口恢复快速)**: 较慢的软弹簧只保留在底栏水滴释放与底栏退场;
  上一版把页面/弹层转场整体拉长导致返回与各类窗口切换变慢, 现统一回到 stock
  300 ms 节奏: `Springs.page` / `Springs.sheet` / `Springs.hero` 由 450/420/420 ms
  改为 300 ms; `MotionPageRoute` 入栈 300 ms / 返回 300 ms (原 450/380, 曾短暂改
  240 ms 后按反馈回调); `HeroDialogRoute` 300/300 ms (原 420/240); `glass_dialog`
  与 `PublishRoute` 300 ms (原 420); `glass_bottom_sheet` 进入 300 / 退出 220 ms
  (原 420 / 300); `GlassTabBar` 点击切换 300 ms (原 380, 曾短暂 220 ms 后回调);
  边缘拖拽取消弹回 300 ms. 减弱动效与 `MotionClock` 缩放保持不变.

- **背景纯色化**: `GlassAmbientBackground` 去掉顶部 primary → canvas → 底部
  tertiary 的整页渐变, 改为纯 `canvasColor` 并包 `RepaintBoundary`; 暗色模式不再
  "上下亮、中间黑", 亮色模式也不再给整页染色. `main.dart` / `glass_surface.dart` /
  `simple_scaffold.dart` 注释同步.
- **点击变色与阴影**: `_BarHighlightPainter` 删除造成按下瞬间整条底栏泛白的 plus
  白色 wash 与径向 bloom, 仅保留 1.2 dp 描边; droplet 高光/内阴影并入
  `shaders/droplet_lens.frag` 同一次着色器输出, 不再叠加第二层 `CustomPaint`
  模糊; 镜片内 tab 副本按各 tab 真实选中/未选中样式着色 (不再全部染成选中色),
  并以缓存的 `AnimatedBuilder` child 每 tab 绕自身中心缩放; 真实 tab 在 droplet
  激活时用 even-odd 路径 `_OutsideCapsuleClipper` 裁掉. `GlassOptionRow` /
  `SettingOverlayRow` 按压 wash 由瞬间出现 (`Duration.zero`) 改为与其他状态一致
  的 150 ms easeOutCubic.
- **着色器性能**: 底栏外溢区域 (胶囊凸出上下的窄条) 不再使用全屏 BackdropFilter
  双层滤镜, 合并进单一 `droplet_lens.frag`: 溢出分支仅 5 点十字模糊 (一次采样 +
  四邻域 × 0.15, 半径 4 dp) + 1.5 饱和度 + 40% `surfaceContainer` 染色; 镜片带
  内中心 1 采样、边缘 7 点光谱色散; 消除 9 点模糊 × 7 色散约 1.7M 采样/帧的
  性能回归. 非 Impeller 环境无 shader 时仍回退为相同分层但不做折射.
- **气泡收缩**: 新增 `DampedSpring.retune` 保留当前值与速度只换弹簧参数;
  `FloatingNavigationBar` 按压进入沿用参考硬弹簧 (press 1000/1.0, scale 250/0.6,
  250/0.7), 释放阶段改为较软弹簧 (press 260/1.0, scaleX 140/0.72, scaleY
  160/0.76), 半程收回 ~117-125 ms (原 ~83-92 ms), 整体稳定 ~650-692 ms (原
  ~517-667 ms); 释放过程速度连续无跳变.
- **底栏消失**: 新增 `Springs.dockHide` (680 ms, bounce 0.18); `SpringSlide`
  新增 `hideSpring` 参数使 `.instant` 模式进入用 `Springs.dock`、退出用
  `Springs.dockHide`; `.sync` 模式 (用户实际默认) 不再直接线性跟随 `barOffset`,
  新增 `SpringFractionalTranslation` (`SpringFollower` 驱动): `target =
  barOffset / Style.topBarHeight`, 隐藏方向用 `dockHide`, 回退用 `dock`, 输出
  钳制 `[0, 1]`, 减弱动效/速度 0 时直接定位无 ticker.

### 10.1 测试与检查

- `test/common/motion/damped_spring_test.dart` 新增 `retune` 保速度软弹簧测试;
  `spring_slide_test.dart` 新增 `hideSpring` 显隐速度对比与
  `SpringFractionalTranslation` 滚动跟随/部分偏移收敛/减弱动效静态定位/中途
  dispose 测试.
- `test/common/motion` 73/73 通过 (新增窗口 300 ms 节奏与底栏软退场对比、预测性
  返回手势跟手/显示目标页/取消/平滑提交测试); 全量 `flutter test --no-pub`
  130 passed, 2 项既有失败
  (`test/utils/accounts/deleted_account_test.dart` 的 `GStorage.setting`
  未初始化, 与本次改动无关); `flutter analyze --no-pub` 改动目录 0 issue; 已恢复
  被 WSL pub 改动的 `pubspec.lock`.

### 10.2 真机构建与验证

- WSL profile arm64 构建成功: build10 76,523,854 B, sha256
  `77cf3af711d5b5c1f3fe1b99b819610635a88cc0591f928b24d0e729903df0cd`;
  build11 (窗口节奏回调) 76,524,339 B, sha256
  `03008913a8a1d3341544185ed3f49608a0abbb6410f9ce3260f7cdafe46fbccc`;
  两者均 `adb install -r` 覆盖安装成功; 未清设备日志; 动画缩放 1.0.
- 暗色模式首页 (cmd uimode night yes): 状态栏/页面背景均为纯 `#1a1b1f` 附近
  (sample (26, 27, 31)), 无上下亮中间黑; 按住首页 0.6 s 时 droplet 正常膨胀,
  远离 droplet 的底栏像素与静息一致 (差异 0-10 RGB, 仅 host 1.031× 缩放导致
  边缘少量位移), 无整条泛白; 松开后干净复位.
- 亮色模式按住/松开录屏 (1440x3168 120 fps): 按压态 droplet 膨胀并显示清晰
  1.1× 副本与高光; 松手后变形量 (底栏区域与静息帧差异) 在 +58 ms 约 66%,
  +117 ms 约 39%, +175 ms 约 20%, +300 ms 约 8%, ~700 ms 回到静息, 收缩平滑
  无突变; 截图/抽帧在 `C:/Users/jnmjt/AppData/Local/Temp/motion-verify/v8/`
  (`rest2_bar.png`, `down2_bar.png`, `rel2_sheet.png`).
- `.sync` 模式底栏隐藏 (首页 `input swipe 720 2500 720 700 90` 快速上滑):
  逐帧跟踪 首页图标下移 (720 宽缩放坐标): +39 ms 19 px, +64 ms 48 px, +104 ms
  72 px; 画面约 +200 ms 已大部滑出, +250 ms 仅剩顶缘细条, ~250-300 ms 完全
  移出 (原线性跟随在扫过 52 dp 阈值后约 40 ms 内即消失), 弹簧约 680 ms 收敛;
  回滑时底栏以 `Springs.dock` 跟随回到停靠位且不越过上缘; 抽帧见
  `hide_sheet2.png`. 验证后已恢复设备 night mode 为 `custom_schedule` (亮色),
  应用停留首页顶部, 进程存活; logcat 最近 1000 行无 `E/flutter` / FATAL /
  AndroidRuntime / 着色器报错.
- 窗口切换回归 (build11/build12): 1440x3168 录屏逐帧测量首页卡片→视频页入栈过渡
  约 257 ms (300 ms 窗口); build11 曾把返回设为 240 ms (实测 224 ms), 按用户
  "返回不必更快, 之前合适" 反馈在 build12 回调为与入栈一致的 300 ms; 返回后应用
  停留首页, 进程存活, 设备 night mode 保持 `custom_schedule`.
- GlassPerfProbe (优化后单着色器版本, 120 Hz): 动态页按压保持/取消循环 28 次
  raster p50 3.5 / p90 4.3 / p99 5.4 / max 6.7 ms, over8.3 ms 0% (ui 1.5/2.5/
  3.1 ms), 较移植基线 p50 3.8 / p90 4.9 / p99 5.8 ms 提升约 8-12%; 首页内容
  较重时按压 ~9.2 ms p50, 与首页滚动基线 (p50 4.5 / p90 8.8 ms, over8.3 14.2%)
  一致, 属底栏镜片额外背景通道对滚动列表的固有开销, 未进一步降质优化.
  (`input motionevent CANCEL` 用于按压循环, 避免选中 tab 抬起触发刷新.)

## 11. Android 预测性返回与返回时长回调 (2026-12-17)

- **用户反馈**: 询问能否使用 Google 当前规定的返回方案 (手势返回过程中显示将要
  返回的界面, 即 Android Predictive Back), 并指出返回不应比之前更快, 之前的
  速度是合适的.
- **实现**:
  - `android/app/src/main/AndroidManifest.xml`: `enableOnBackInvokedCallback`
    由 `false` 改为 `true`, 接入系统 `flutter/backgesture` 预测性返回通道.
  - `GlassSpringPageTransition` 新增 `route` 参数 (`MotionPageRoute` 传 `this`,
    `GlassSpringPageTransitionsBuilder` 传 `route`), State 混入
    `WidgetsBindingObserver`, 实现 `handleStartBackGesture` /
    `handleUpdateBackGestureProgress` / `handleCancelBackGesture` /
    `handleCommitBackGesture`: 仅当事件非按键 (`!backEvent.isButtonEvent`) 且
    `route.isCurrent && route.popGestureEnabled` 时接管, 把手势进度
    `1 - progress` 写入路由 controller; 手势与提交/取消期间改用原始线性进度
    (不叠加 `MotionCurves.page`), 当前页跟手右移并露出下层目标页 (下层按原始
    `secondaryAnimation` 视差与遮罩淡出), 取消时弹回, 提交时从当前进度直接
    `navigator.pop()` 并在动画 dismissed 后 `navigator.didStopUserGesture()`,
    避免 Flutter 默认 `reverse(from: upperBound)` 在松手瞬间把页面跳回全开;
    系统返回键事件不拦截, 走普通 pop.
  - 返回时长回调: `MotionPageRoute._popNominal` 240→300 ms,
    `HeroDialogRoute.reverseTransitionDuration` 240→300 ms (与进入一致),
    `GlassTabBar` 点击切换 220→300 ms (`Springs.page.duration`, 恢复原
    TabController 默认节奏); 窗口类转场统一为 300 ms stock 节奏.
- **测试**:
  - `test/common/motion/page_transition_test.dart` 新增预测性返回测试: 推送
    第二页后经 `flutter/backgesture` 发送 `startBackGesture` +
    `updateBackGestureProgress(0.4)`, 断言目标页可见且当前页按原始进度线性位移
    0.4; 发送 `cancelBackGesture` 弹回; 再拖到 0.7 发送 `commitBackGesture`,
    断言 16 ms 后位移继续 >0.7 (无回跳) 并最终 pop 到目标页.
  - `test/common/motion` 73/73; 全量 130 passed / 2 项既有失败
    (`deleted_account_test.dart`); analyze 改动文件 0 issue.
- **构建与真机**:
  - WSL profile arm64 构建成功 (build12, 预测性返回): 76,538,422 B, sha256
    `dce65d747cc41af759378873552ff927ab505878da0dd8eabc6f8e0c9c08a419`,
    已复制到 `C:/Users/jnmjt/AppData/Local/Temp/motion-apk/PiliPlus_android_1.1.4-profile_arm64-v8a.apk`.
  - 设备无线 ADB 旧 serial 离线后, 按用户提供端口 42943 扫描局域网找到
    `192.168.100.128:42943` 并 `adb connect`; build12 `adb install -r` 成功,
    启动 `com.example.piliplus/.MainActivity` (pid 24148), 手势导航 (`navigation_mode=2`),
    动画缩放 1.0, night mode 保持 `custom_schedule`.
  - 真机预测性返回: 首页点击首个视频卡片进入视频页, 全分辨率录屏 (1440x3168,
    `screenrecord --bit-rate 12M`) 配合 `input swipe 2 1600 1300 1600 1200`
    从左边框返回, 录屏抽帧可见视频页按手势进度跟手右移, 左侧露出下层首页卡片
    列表 (下层视差与遮罩), 松手提交后平滑完成返回并停在首页; 短滑
    `input swipe 2 1600 160 1600 500` 未过阈值时同样先显示目标页预览, 松手后
    弹回视频页且状态完整; `KEYCODE_BACK` 正常 pop 回首页.
  - logcat 最近 4000 行无 E/flutter/FATAL/AndroidRuntime/shader 错误; 未清空
    设备日志; 临时录屏 `/sdcard/rec_pb*.mp4` 已删除; 设备停留在首页, 应用进程
    存活; 未推送远程.

## 12. 弹出窗口玻璃统一与预测性返回扩展 (2026-12-17)

- **用户反馈**: 玻璃模式下很多二级弹出窗口逻辑仍不统一, 要求对全仓弹出窗口做
  全量检索; 随后指出观感不够好, 并追问为什么弹窗没有底栏动画那样的液态玻璃
  折射 (分析与方案见 `docs/glass-popup-refraction-plan.md`, 结论见该文第 0 节:
  底栏走自研 `droplet_lens.frag` 折射, 弹层走包 standard 档的 PATH B 无折射;
  不是实现困难, 而是当前路径与性能约束下尚未接入).
- **全量扫描 (lib, 含新封装外)**:
  - 统一入口: `showGlassDialog` 84 处, `GlassAlertDialog` 101 处,
    `GlassSimpleDialog` 47 处, `GlassDialogBody` 52 处,
    `showGlassModalBottomSheet` 30 处, `GlassPopupMenuButton` 41 处,
    `showAppContextMenu` 10 处 / `showAnchoredMenuOr` 30 处,
    `showConfirmDialog` 54 处, `GlassSheetSurface` 7 处, 应用日期/时间选择器
    5 / 3 处.
  - 裸 API 残留: `PopupMenuButton` 0 (全部经 `GlassPopupMenuButton`, 玻璃关闭
    回退保留在适配器内), `showModalBottomSheet` 0 (仅一处注释),
    `showDialog` 仅 `dialog/dialog.dart` 玻璃关闭分支与
    `common_dyn_page.dart` 比例滑块回退; 裸 `showDatePicker` / `showTimePicker`
    0 (均由应用封装委派 Material).
- **实现**:
  - **预测性返回扩展到模态路由**: `page_transition.dart` 新增
    `GlassPredictiveBackScope`, 对非按键 `flutter/backgesture` 事件把
    `1 - progress` 写入任意 `TransitionRoute` 并覆盖提交路径 (从当前进度
    `Navigator.pop()`, 动画 dismissed 后再 `didStopUserGesture`, 不回跳);
    接入 `showGlassDialog` (玻璃开/关都包), `showGlassModalBottomSheet`
    (开/关分支), `HeroDialogRoute` 与 `PublishRoute` (覆盖视频底部面板).
  - **菜单统一**: `VideoPopupMenu`、播放器底部控制 6 个菜单、直播底栏/顶栏 3 个
    菜单全部改用 `GlassPopupMenuButton` (读取 `PopupMenuItem` 文本/图标并复用
    `buildGlassMenu`, 玻璃关闭回退原 `PopupMenuButton`). 修复 GlassMenu 覆盖层
    期间系统返回会直接弹出底层页面的问题:  pinned 包 `GlassMenu` 新增
    `onOpen` 回调; `GlassPopupMenuButton`, 设置页 `PopupListTile`, 动态
    `AuthorPanel` 三点菜单注册 `PopEntry` 并在打开期间把 `canPopNotifier`
    置 false, 返回时关闭菜单; `pop_scope.dart` 自定义 `PopScope` 仅在自身
    阻止 pop 或已 pop 时回调, 避免视频页 `plPlayerController.onPopInvokedWithResult`
    在其他 pop entry 否决时误执行 `Get.back()`.
  - **对话框统一**: `showConfirmDialog` 由三方包 `GlassDialog.show` 原生 platter
    改为应用 `showGlassDialog` + `GlassAlertDialog` + `GlassDialogBody`
    (取消/确认同一行); `GlassAlertDialog` / `GlassSimpleDialog` 玻璃分支默认
    标题改为 16sp `titleMedium` + `GlassTypography.platterTitle`, 标题/内容
    边距对齐 28 (12 platter + 16 body), `GlassDialogBody` 标题允许换行;
    新增共享 `glassListTileTheme(context)` (44dp 行高, 24 圆角, 16/8 内边距,
    12 图标间距, 主/次文字与图标色) 并应用到玻璃 Alert platter,
    GlassSimpleDialog, 模态底部面板, `GlassSheetCard` 与 `GlassSheetSurface`.
  - **选择器与定时**: 新增 `lib/common/widgets/date_picker.dart` (玻璃路径用
    `GlassDialogBody` 包裹透明 `CalendarDatePicker`, 关闭时委派 Material);
    重写 `time_picker.dart` 为玻璃/ Material 双路径 (玻璃路径 24h/上下午滚轮,
    选中带 `GlassRadii.chip`); 5 处日期 / 3 处时间调用改用应用封装;
    `shutdown_timer_service` 的定时面板改 `GlassSheetCard`, 自定义时间弹窗改
    `GlassAlertDialog` + `GlassDialogBody`.
  - **其他入口**: 极验 WebView 弹窗与播放器截图预览覆盖层改 `showGlassDialog`;
    视频底部面板 `medialist` / `episode_panel` / `note` / `ai_conclusion` /
    `pgc intro_detail` / `member` / `view_point` 改用 `GlassSheetSurface`
    (仅上圆角 `GlassRadii.platter` 玻璃, 关闭时保持原 Material); `GlassSheetCard`
    补上 `ListTileTheme`.
- **测试**:
  - `test/common/motion/page_transition_test.dart` 新增 `GlassPredictiveBackScope`
    2 项: 对话框与模态底部面板各自验证 0.4 线性跟手 (animation 0.6)、取消恢复
    并清 user gesture、0.7 提交后 16 ms 继续收缩不回跳并最终关闭.
  - `test/common/motion` 75/75; 全量 `flutter test --no-pub` 132 passed / 2 项
    既有失败 (`deleted_account_test.dart`); 全仓 `flutter analyze --no-pub`
    96 infos, 0 error/warning (均既有, 无新增; `pubspec.lock` 未变).
- **构建与真机**:
  - WSL profile arm64 构建成功 (build15): 76,543,693 B, sha256
    `c2ba75cabdaabc866b8b4ec9b0eeaa60601864678151554fefb56b6364dec3fb`, 已复制
    到 `C:/Users/jnmjt/AppData/Local/Temp/motion-apk/PiliPlus_android_1.1.4-profile_arm64-v8a.apk`.
  - 设备 CPH2653 (`192.168.100.128:42943`) `adb install -r` 成功, 启动 pid 24555;
    未清设备日志.
  - 真机验证: 视频页右上角玻璃菜单打开正常; 左边缘返回手势后仅关闭菜单并停留在
    视频页 (修复前会连视频页一起弹出); 点击缓存打开下载面板玻璃底部面板, 短滑
    返回取消并保留面板, 长滑返回提交平滑关闭回到视频页; `KEYCODE_BACK` 正常.
    截图在 `C:/Users/jnmjt/AppData/Local/Temp/motion-verify/v9/`
    (`b15_menu_open*.png`, `b15_menu_back*.png`, `b15_sheet*.png` 等). logcat
    最近 1200 行无 E/flutter / FATAL / AndroidRuntime / shader 错误; 应用已回到
    首页, 进程存活; 未产生设备临时录屏.
  - 未做: 日期/时间选择器与自定义定时弹窗未在真机逐项点开验证, 仅通过静态
    分析与 analyze; 弹窗折射方案未实施, 见 `docs/glass-popup-refraction-plan.md`.

## 13. 全量 premium、弹层掉帧与统一打开动效 (2026-12-17)

- **用户反馈**:
  - 首页视频三点菜单消失 (已修: `VideoPopupMenu` 的 `Obx` 闭包内读取
    `MineController.anonymity.value`, 玻璃菜单不再提前返回空).
  - 要求所有玻璃面 (含底栏) 统一改用 `GlassQuality.premium`, 折射并入液态
    玻璃百分比设置.
  - 切换 premium 后"又开始掉帧": 指动画与卡片展开, 而非滚动/页面切换; 具体
    指出首页三点菜单打开非常卡、设置页"应用图标"行打开非常卡; 并强调
    "很多打开过渡并没有统一, 我说的统一动效".
  - 最后要求先把手机装回稳定版 `856abe617` 以便断连, 之后离线自行修复.
- **稳定版回装**:
  - `git archive 856abe617` 解包到 WSL 构建快照 `/home/yzhao/pili-motion`,
    修正 CRLF 脚本与 PATH 后构建 profile arm64 build 5910
    (61,615,729 B, 1.1.4-profile), `adb install -r` 成功 (versionCode 5910,
    包名 `com.example.piliplus`, 启动器别名不变), 存为
    `C:/Users/jnmjt/AppData/Local/Temp/motion-apk/PiliPlus_1.1.4_stable_856abe617.apk`.
    随后设备断连 (`adb devices` 为 offline), 手机保持稳定版.
  - 快照恢复为工作树源码后继续下面的离线修复.
- **premium 统一与折射设置**:
  - `GlassEffect.quality = GlassQuality.premium`, 全仓 27 处显式
    `quality: GlassEffect.quality` (含底栏、弹层、面板), `main.dart`
    `adaptiveQuality: false` 防止运行时被自适应降回 standard.
  - `Pref.glassRefraction` (默认 1.0) + `GlassEffect.refraction =
    opacity * refractionSetting`; `glassOverlaySettings` 的 `_faded` 同时
    缩放 `frostOpacity`、`glassColor.a` 与 `refractiveIndex` (按超 1.0 的
    部分缩放, 0 为平面霜化, 1 为预设 1.24), 液态玻璃页新增"折射强度"滑杆
    (玻璃开启时用 popover 预览, 关闭时回退对话框).
  - 首页玻璃背景分组: `MainView` 的 `_MainGlassBackdropGroup` +
    `HomePage` `Column(verticalDirection: up)` 让 feed 先绘制并共享 backdrop
    读取; 真机滚动 build 5903 frames=1147 raster p50/p90/p99 =
    3.6/9.0/14.1 ms, over 8.3 ms 14.7% (旧 premium 7.2/17.0/36.3 ms, 43.8%).
- **弹层打开掉帧分析与无损优化**:
  - 真机测量 (build 5905-5907, 首页三点菜单打开, 120 Hz 预算 8.3 ms):
    - 全 premium: 打开期 raster 多次 12-42 ms (29.5/23.2/19.5/15.3/12.6/
      15.4/12.0/16.5 ms 尖峰), UI 1-6 ms; 仅菜单 overlay 层重绘.
    - 禁用内容 warp 与关闭模糊后: 打开 16.7→10.0 ms, 稳态 ~11-12 ms;
      warp+模糊约占打开早期 5-8 ms, 稳态 1-2 ms.
    - 叠加 composed frost 后: 稳态 ~9-12 ms, 早段 18.7→9.0 ms.
  - **composed frost** (`liquid_glass_layer.dart`): weighted frost 不论
    shared 与否统一用 `ImageFilter.compose(outer: blur, inner: weight)` 单个
    `BackdropFilterLayer` (blendMode src), 去掉额外 `dstIn` weight 层; 每次
    弹层少一次全屏合成 pass, 约省 1 ms, 像素一致.
  - **嵌套玻璃修复** (`lib/common/widgets/glass_surface.dart`): 选中态
    `GlassRadioMark` / `GlassCheckMark` 使用 `GlassSurface`
    (`GlassContainer(useOwnLayer: true)`), 在 popover / dialog / sheet 内容里
    又挂一层 premium `LiquidGlassLayer`. 其 `BackdropFilter` 位于父玻璃
    pass 内部, 且打开动画期还包在内容 `Opacity` saveLayer 中, 每帧触发嵌套
    子 pass; 设置页"应用图标" popover 恰有一个选中 radio, 因此尤其卡. 现在
    `GlassSurface` 检测到祖先 `InheritedLiquidGlass.avoidsRefraction == true`
    时改走 `AdaptiveGlass.vibrancy` (包内为嵌套玻璃准备的染色+边缘高光,
    无第二次 backdrop 读取, 与包内 `GlassButton`/`GlassEffect` 既有行为一致);
    标记本身是 88% 不透明主题色圆点, 观感变化极小.
  - **GlassMenu 内容缓存** (`glass_menu_internal.dart`): 可交互列表的
    `Column` 加 `RepaintBoundary` (位于 `Opacity` 内层), 对齐 `GlassPopover`
    的 content cache; 打开/关闭形变每帧只合成缓存纹理, 不再重录整列.
  - **两形状几何快速路径** (`shaders/liquid_glass_geometry_blended.frag`):
    弹层打开/关闭时触发鬼影 + 弹体共 2 个形状, 原实现每像素中心 + 4 邻域各
    调一次 `sceneSDF`, 每次含 2 个 `sdfSquircleGrad` (共 10 次高代价梯度
    SDF, 多次 `exp2/log2`), 且单形状的 flat interior 提前返回不适用于
    `numShapes == 2`. 现在先用 2 个普通 SDF 求 `dMin`, 利用平滑并集
    `sd ∈ [dMin - uBlend/4, dMin]` 与 `|∇sd| <= 1` (与既有单形状提前返回
    同一假设, 另留 1.1 余量): 深内部与远外部直接输出与既有单形状相同的
    `encodeGeometryData` 常量 (normal 0 / rimDist=thickness / alpha 1 或 0),
    仅边缘带与平滑并颈部执行完整 5 次 `sceneSDF`. 弹层面积约 90% 落入
    快速路径; 视觉逐像素一致 (内部法线本就为 0, 远外部 alpha 本就为 0).
  - 观测: 10-12 ms 稳态仍来自 frost + shader 两次 backdrop 读取与全屏拷贝,
    属于 premium 路径固有成本; 未降低模糊/透明度/时长, 未减少玻璃面, 未
    改用纹理捕获 (会让 `uFrost=0` 改变观感, 明确不做).
- **统一打开动效**:
  - 根因: `main.dart` 与液态玻璃设置页把 `Pref.glassMotionScale` (默认 1.5
    参考节奏) 原样写入 `GlassMotion.durationScale`, 而 `MotionClock` 对应用
    路由动效又除以 1.5 → 默认档 popover/menu 弹簧被拉长 1.5× (约 480-520
    ms, 再乘弹层尺寸 stretch 最多 1.45), 而 dialog / bottom sheet / 页面
    路由是 300 ms, context menu 是 333×1.5=500 ms; 多处打开节奏明显不一致.
  - 修复: 新增 `MotionClock.packageScaleFor` (与 `scaleFor` 同一映射:
    `userScale / 1.5`, 0 直接瞬切, 上限 4/1.5), `main.dart` 与设置页写入
    `GlassMotion.durationScale = MotionClock.packageScaleFor(value)`;
    `MotionClock.durationScale` 直接读取归一后的值, 不再二次除以 1.5.
    默认档全部落到同一节奏: popover/menu fast 弹簧 ~319 ms (大弹层因
    sizeStretch 约 2-8% 更长), dialog / bottom sheet 300 ms, context menu
    333 ms, 页面 push 300 ms; 任意速度档位按同一倍率同步缩放. 副作用:
    默认 1.5 档下弹层打开比之前快约 1/3, 与注释设计意图 (~319 ms) 一致,
    也缩短了掉帧窗口.
  - 剩余 SmartDialog 弹窗 (检查更新, 存储权限提示) 改走 `showGlassDialog`,
    与其余玻璃对话框共用同一打开/预测性返回; 无痕模式提示条与播放器手势
    提示仍是 SmartDialog 的短时 toast 语义, 保留.
- **测试与静态检查**:
  - `test/common/motion/springs_test.dart` 新增 `packageScaleFor` 映射
    (默认 1.5→1.0, 0→0, 0.75→0.5, 2→4/3, 上限 8/3) 与 `scaleFor` 一致性.
  - 全量 `flutter test --no-pub`: 138 passed / 2 既有失败
    (`test/utils/accounts/deleted_account_test.dart`, 与基线一致).
  - `flutter analyze --no-pub`: 96 issues, 0 error/warning (均既有).
- **提交**: 本地提交 `fix(glass): Smooth premium popup openings and unify
  motion tempo` (分支 `feat/motion-and-animation-perf`, 未推送; 未加
  Co-Authored-By).
- **构建与验证状态**:
  - WSL profile arm64 build 5911: 61,652,697 B, sha256
    `0e3cff1c4973cf591b1a3ab02ac7c1a52165d1102495fcb39809f0b9e454b9a1`,
    已复制到
    `C:/Users/jnmjt/AppData/Local/Temp/motion-apk/PiliPlus_1.1.4_profile_5911_premium-perf.apk`.
    构建过程成功编译全部 shader (impellerc).
  - 设备 `192.168.100.128:42943` 处于 offline, 构建 5911 未安装; 手机仍为
    稳定版 856abe617 (build 5910).
  - 待真机验证: 重连后 `adb install -r` 5911, 录屏/`GlassPerfProbe` 复测
    首页三点菜单与设置页"应用图标"打开期 raster 帧时间; 核对 popover 内
    选中标记由折射玻璃改为 vibrancy 的观感, 两形状几何快速路径的弹层边缘
    与并颈截图对比, 以及默认档打开节奏 (弹层约 320 ms 与对话框/页面 300 ms).
    上述性能收益与像素一致性目前基于代码推导与离线测试, 尚未真机复测.

## 14. 真机验证 5911、返回键修复与折射重做 (2026-12-18)

- **真机验证 build 5911** (CPH2653, 安装后 `versionCode=5911`):
  - 设置"应用图标" popover 打开 (预热后重置, 进入其它设置再打开): 243 帧,
    ui p50/p90/p99 = 0.6/1.3/10.3 ms, raster = 1.5/5.4/16.2 ms,
    rasterMax 16.6 ms, over 8.3 ms 16 帧 (6.6%); 对照 (同路径不打开) 207 帧
    1.5/1.9/7.1 ms, over 1.0%. 增量 36 帧 / +14 超标帧 / 峰值 +1.8 ms,
    popover 最慢帧 <= 16.6 ms. 录屏形态干净 (约 190 ms 形变), 选中 radio 为
    vibrancy 蓝环白心, 无嵌套 pass 痕迹.
  - 首页三点菜单: 冷启动基线 231 帧 (over 27.7%, max 26.7 ms); 单次打开
    +21 帧 (全部 > 8.3 ms), 关闭 +22 帧; 55 轮循环 (1800 帧窗口)
    raster p50/p90/p99 = 11.0/13.5/20.0 ms, rasterMax 28.8 ms,
    over 8.3 ms 96.6%; ui p50/p90/p99 1.1/2.6/5.6 ms. 录屏形变约 262 ms,
    无异常; logcat Flutter 报错 0. premium 弹层固有 ~11 ms 稳态.
- **返回键双处理修复** (真机复测发现, 已修):
  - 首页三点菜单打开时按返回: 菜单关闭且 `MainApp` 也响应了被否决的 pop
    (`_MainAppState extends PopScopeState` 的 `onPopInvokedWithResult`
    无保护), 切标签或直接退出到桌面. 修复: 包内新增
    `utils/glass_overlay_presence.dart` (`GlassOverlayPresence.hasOverlay`),
    `GlassMenu`/`GlassPopover` 的 `overlayChildBuilder` 外包
    `GlassOverlayPresenceScope` (形变退场结束前保持 true), `MainApp` 在有
    弹层时跳过 `_onBack()`. 真机 5921 验证: 菜单打开按返回只关菜单, 停留首页.
  - 设置行 popover (`NormalItem`/`SetSwitchItem` 直接使用的 `GlassPopover`)
    未注册 `PopEntry`, 按返回把下面设置页 pop 掉. 修复: 两个 widget 的
    State 实现 `PopEntry`, 打开时 `canPopNotifier=false`, `onPopInvoked` 关闭
    popover. `glass_popup_menu_test.dart` 新增两项 (共 7 项通过).
- **折射重做 (用户反馈: "完全变成了虚化, 而不是实际的折射效果")**:
  - 根因: `_faded` 把 `frostOpacity` 设为 `opacity` (默认 1.0) →
    `_resolveFrostOpacity() == 1.0` → 大弹层进 full-cloud 快路径, Pass 1b
    整块模糊; `frostAt` 的 `uFrost.x >= 1` 分支只读 blur cloud, 位移只作用在
    模糊云上 → 纯虚化, 折射滑杆几乎无效. 包本身对 overlay platter 也强制
    `frostOpacity: 1.0`. 只有 ghost 路径 (`uFrost.x < 1`, 偶数行保留锐利
    背景) 或 `frost == 0` 清晰路径才读到位移后的真实背景.
  - 原型 5912-5920 真机对比: 5920 之前尝试过"倒角带单独移除霜层/绕过面层
    矩阵"的清晰折射环, 用户反馈 "边缘为什么也没有雾面, 这样的割裂感就非常
    重"; 最终改为整块统一材质, 边缘不做特判.
  - 最终 (5921):
    - `GlassEffect` 三个独立设置: 玻璃透明度 `glassOpacity` 只缩放
      `glassColor.a` (染色/面层存在感); 新增 雾面程度 `glassFrost` (默认 0.6)
      映射为 `frostOpacity = frost` 且 `frostClamp = 预设 * frost` (定向
      lighten/darken 随雾面同比减弱), `frost = 0` 改走清晰路径 (`frost: 0`,
      `chromaticAberration: 0.12`, Pass 1a `blur: 0.3`); 折射强度
      `glassRefraction` 只缩放 `refractiveIndex` 超出 1.0 的部分 (不再乘
      透明度). `frost` 命中预设基线 0.5/0.65 时微调 0.006, 且上限 0.97,
      避免触发大弹层 ramp / full-cloud 快路径丢失折射. 共享参数:
      `blur: 0.3` (ghost 16-tap 路径), `thickness: 40` (倒角带约 13pt).
    - shader `liquid_glass_render.frag`: 新增 face lens, 平面区域按
      `rel = geometryUV - 0.5` 向中心采样 `displacement += -rel *
      uGeometrySize * (0.03 + 0.05 * rr) * clamp((n-1)/0.24, 0, 1)`, 使整个
      玻璃面 (含中心) 以 3%-10% 的非均匀放大弯曲背景; 与倒角位移叠加, 缩放
      随折射强度. 真机截图与无菜单背景互相关实测内部采样位移: 右中区域
      (-12, +8) px (预测 -11, +8), 左上区域 (18, 30) px
      (预测 15.5, 27.8), 与公式一致.
    - 设置页 (`glass_setting.dart`): 新增"雾面程度"滑杆 (0-100%, 支持拖动
      实时预览), 折射强度副标题去掉"随透明度按比例变化", 底部说明同步改为
      三者独立作用整块玻璃; `SettingBoxKey.glassFrost = 'glassFrost'`,
      `Pref.glassFrost` 默认 0.6.
  - 真机观感 (5921): 菜单与底栏中心/边缘同一雾面密度, 无清晰边框割裂; 背景
    彩色内容以柔化 ghost 透出, 四角与倒角弯折可见; 0% 雾面为通透折射玻璃,
    100% 为近乎纯磨砂, 由用户自行测试选择.
  - 性能 (5921, 首页三点菜单 30 轮开合循环, 1800 帧窗口):
    raster p50/p90/p99 = 11.2/14.3/21.7 ms, rasterMax 40.0 ms,
    over 8.3 ms 96.3%, ui 1.2/2.7/6.0 ms; 相对 5911 (11.0/13.5/20.0,
    max 28.8, 96.6%) 约 +0.3/+0.8/+1.7 ms, 仍为 ghost 16-tap + FrostRows
    路径; 未在真机单独测 0% 清晰路径性能.
- **测试与静态检查**: `flutter test --no-pub`: 140 passed / 2 既有失败
  (`deleted_account_test.dart`); `test/common/widgets/glass_popup_menu_test.dart`
  更新 GlassEffect 三项独立缩放用例; `flutter analyze --no-pub` 96 infos,
  0 error/warning.
- **构建**: WSL profile arm64 build 5921 (61.6 MB),
  `C:/Users/jnmjt/AppData/Local/Temp/motion-apk/PiliPlus_1.1.4_profile_5921_test.apk`,
  已 `adb install -r` 到设备 (`versionCode=5921`, 包名 `com.example.piliplus`).
- **未验证/待办**: 设置页三项滑杆在真机 UI 上的实际拖动预览 (仅代码审查 +
  单元测试); 深色模式下的雾面/折射观感与 0% 清晰路径真机性能; 提交与推送.

## 15. 返回曲线修正、动效放慢与大窗口性能诊断 (2026-12-18)

- **用户反馈**: 弹出速度稍微有点快且大窗口也偏快; 大框弹出比较卡顿; 返回
  上一级的动画比较卡、有顿挫感.
- **动效节奏放慢** (保留各档统一缩放与减弱动效路径):
  - 小弹层/菜单 (`GlassMorphController` `MorphSpeed.fast`): 打开频率由
    `1.35x` 降为 `1.15x` (打开弹簧 `stiffness 382.2, damping 29.67`, 原
    `527/34.8`), 关闭仍为 `1.35x` (`590/41.9`); 稳定时间约 `360 ms` (原
    `~319 ms`). `GlassConfirmationDialog` 的 fast 倍率同步为 `1.15`.
  - `GlassMotion.morphDuration` 333 → 380 ms; `menuCloseDuration` 保持
    356 ms; `bottomRiseDuration` / `dialogRiseDuration` 360 ms.
  - `Springs.sheet` 300 → 360 ms (`bounce 0.28` 不变), `MotionCurves.sheet` /
    `dialog` 随之放慢; 对话框与发布页沿用该时钟.
  - 视频详情页内嵌 `MiniScaffold.showBottomSheet` (合集/简介等大窗口) 在
    玻璃开启时默认套用 `glassSheetAnimationStyle(context)` (360 ms /
    返回 220 ms, 曲线与反向翻转曲线), 与全局底部面板同一节奏.
- **返回上一级顿挫根因与修复**:
  - `GlassSpringPageTransition` 此前直接把 `MotionCurves.page` 这个临界阻尼
    弹簧曲线作用在路由原始进度上. 弹簧曲线前快后慢, 反向 pop 时原始进度
    从 1 → 0, 等价于把曲线倒放: 前 150 ms 只移动约 14 % (前 50 ms 约
    2 %), 最后约 50 ms 内猛冲 32 % 以上并戛然而止, 即使帧率足够也呈明显
    卡顿与顿挫. 预测性返回/边缘拖拽走线性路径, 未受此影响.
  - 修复: 主/次 `Animation` 改为在 State 中持有的 `CurvedAnimation`
    (`curve: MotionCurves.page`, `reverseCurve: MotionCurves.page.flipped`);
    pop 时出栈页与下层揭示页都按运动方向 ease-out, 起始即响应、末尾平滑
    减速. 手势期间仍读原始值线性跟手.
  - 同类反向曲线问题一并修复: `PublishRoute` (底部/右侧发布与视频简介面板)、
    `HeroDialogRoute` 淡入淡出、`showGlassModalBottomSheet` 内部
    `GlassMaterializeTransition` (`_SheetMaterialize` 持有翻转 `CurvedAnimation`).
  - `MotionHero` / `fromHero`: 弹簧缓动从 `SpringRectTween` 移到 `Hero` 的
    `curve: MotionCurves.hero` / `reverseCurve: MotionCurves.hero.flipped`,
    `createEndRectTween` 改回普通 `RectTween` (保留居中裁切), 修复 Hero 飞行
    返回时同样倒放弹簧的问题. `SpringRectTween` 类保留供既有测试/复用.
  - 测试: `page_transition_test.dart` 新增 pop 主页面与次页面按翻转曲线
    运动两项用例 (共 15 项通过).
- **设置滑杆预览与分体通知**:
  - `GlassEffect` 拆分 `revision` (光学参数) 与 `activeRevision` (仅总开关;
    `notifyActiveChanged()` 同时递增两者); 仅依赖开关状态的组件改用
    `activeRevision`, 光学组件包 `GlassOpticsBuilder` 并在当前路由非顶层时
    跳过预览帧. 修复设置页拖动透明度/雾面/折射滑杆时整页重绘卡顿: 真机
    5929 UI 帧 p50/p90/p99 由 10.2/11.3/15.7 ms 降至 2.0/3.4/4.3 ms,
    raster 3.4/7.1/11.8 ms, 超标 5.2 %, 实时预览与取消回滚保持.
- **大窗口 (收藏夹底部面板) 打开卡顿诊断** (确定性暂停视频态, 15 轮开合,
  120 Hz, `GlassPerfProbe`):
  - 干净基线 5929: raster p50/p90/p99 = 12.0/30.9/59.9 ms, 超 8.3 ms
    72.2 %; 放慢节奏后的 5935: 10.3/29.4/58.4 ms, 58.4 % (帧数增多).
  - 诊断构建 (仅快照临时改动, 未保留在代码中): 关闭全部玻璃 backdrop pass
    (`noshader+nofrost`) 降至 4.3/16.7/39.3 ms; 仅关闭 shader 10.2/25.6/
    47.0; 仅关闭 frost blur 9.4/21.9/43.8; 关闭内容 materialize blur
    (sigma=0) 无改善; 关闭 `FrostRows` 行裁剪改整块 frost 无改善.
  - 结论: 大面板打开时 raster 主要受两块整面板 backdrop pass (frost blur
    sigma 8 逻辑像素 + ghost 16-tap 折射着色器) 的 GPU 填充成本限制, 静态
    缓存/图层顺序调整无法带来可测收益. 在"不降模糊/不降透明度/不缩短动效"
    的硬约束下本次未找到无损修复; 保留 `_buildContent` 把每帧可见度
    `Opacity` 移到 materialize `RepaintBoundary` 外层的图层卫生改动
    (语义等价, 实测中性).
  - 两形状几何快速路径
    (`shaders/liquid_glass_geometry_blended.frag` `sceneSDFTwo`): 当
    `k <= 0` 或 `|d0 - d1| >= k` 时两形状 blend 退化为 `min(d0, d1)`,
    与完整 `sceneSDF` 数学等价, 复用为四个渐变采样点, 减少非并颈区域的
    重复 SDF 计算.
- **真机验证 build 5937** (CPH2653, 正常包名, profile arm64):
  - 视频详情页合集行 (原 `MiniScaffold.showBottomSheet` 面板): 点击后
    `GlassSheetSurface` 面板正常弹出、可关闭, 无视觉异常.
  - 返回动画路由帧诊断 (快照临时 `[RouteTiming]` 日志, 4 轮 首页 ↔ 视频
    详情): push raster p50/p90/p99 = 12.2/17.8/24.6 ms, pop =
    11.6/25.7/39.3 ms; 动画期间稳定在约 11-12 ms/帧 (受 8.3 ms 预算限制,
    实际约 60 fps), 起始 1-3 帧另有 UI 10-21 ms 与 raster 25-47 ms 尖峰
    (下层主页面玻璃首次显露 + 页面切换状态更新). 曲线修复后位移在整个
    300 ms 内平滑减速分布, 不再先停滞再猛冲; 进一步提升到 120 Hz 需要
    降低转场期间双页玻璃填充成本或接受视觉取舍, 本次未改动玻璃效果.
- **测试与静态检查**: `flutter test --no-pub`: 142 passed / 2 既有失败
  (`deleted_account_test.dart`); `flutter analyze --no-pub`: 96 issues,
  0 error/warning.
- **设备状态**: 已重新安装干净 build 5937 (`PiliPlus_1.1.5_profile_5937_motion.apk`),
  诊断构建仅短暂验证后覆盖, 未留在设备; 系统屏幕亮度/自动亮度设置未改动.

## 16. 视频页进入/返回卡顿诊断与封面角标 backdrop 合并 (2026-12-18 诊断与修复, 2026-12-21 真机复测)

- **用户反馈**: 进入视频播放页与返回都非常卡顿; 上一节的返回曲线修复只改善了
  位移节奏, 未解决帧率问题.
- **路由转场帧诊断** (CPH2653 120 Hz, 1440x3168, profile build 5937-5949,
  `[RouteTiming]` 按进程 PID 过滤统计, 首页卡片与视频详情页往返):
  - 干净基线: push raster p50/p90 约 11.7-11.8/19-25 ms, pop 约
    10.9-11.1/21-26 ms, 大量帧超过 8.3 ms (约 45-85 %), 起始 2-4 帧可达
    20-40 ms; ui/build p50 仅 1-2 ms, 瓶颈在 raster/GPU.
  - 同机设置页 push/pop raster p50 约 5.4/3.2 ms, 说明卡顿集中在视频详情
    页往返经过首页的双页玻璃合成, 而非路由位移本身.
  - 关闭全部玻璃但保留同一弹簧转场 (`glassoff springonly`): push 4.4 ms,
    pop 2.2 ms, GlassPerf raster p50/p90 1.7/4.4 ms; 即纯页面位移与视频内容
    很轻, 约 9 ms/帧来自玻璃路径.
- **逐项隔离** (诊断 build 5945-5949, 仅快照临时开关):
  - 跳过 Pass 1 blur/frost (`nopass1`): push 9.3 / pop 8.6 ms; 跳过 Pass 2
    折射着色器 (`nopass2`): 11.2 / 9.6 ms; 去阴影 (`noshadow`): 12.5 / 11.8
    ms; 关闭 frost (`nofrost`): 11.4 / 10.2 ms; 关闭折射 (`norefr`): 12.2 /
    11.4 ms.
  - `nopass1+nopass2+noshadow` 仍为 push 8.3 / pop 7.5 ms, 相比 `glassoff`
    仍余约 5 ms/帧; `surfaceless` (GlassSurface 直接渲染 fallback) pop 7.7 ms;
    `opaque_pages` (页面不透明、去掉 Ambient) 11.4 / 10.3 ms; `nopill` 无稳定
    收益. 说明 LiquidGlassLayer 的 frost/shader pass 之外还有主导成本.
  - 首页 hoist 实验: 在首页信息流 `Stack` 与玻璃 chrome 之间插入
    `GlassBackdropHoistSlot`, 日志确认搜索胶囊与底栏 2 个成员加入同一
    `GlassBackdropGroup`、`hoisted=2`、Pass 2 共享 (`share=true count=2`);
    仅 hoist 时 raster 仍约 11 ms, 主导成本在别处, 但保留该无损共享层.
  - 源码排查发现首页 2 列信息流一屏可见 8-10 个 `GlassCoverBadge`
    (`lib/common/widgets/badge.dart`), 每个都是原始 `BackdropFilter`
    (`sigma 8`), 不在 `LiquidGlassLayer` pass 内, 因此之前的 `nopass` /
    `surfaceless` / `nopill` 开关都绕不过它; 只有 `glassoff` 时它才退回纯色
    `PBadge`. Impeller 下每个 `BackdropFilter` 即使只覆盖小角标也会打断
    render pass 并复制整屏 backdrop, 一屏约 10 个即约 10 次整屏复制, 与剩余
    约 5 ms/帧吻合.
- **无损修复** (提交 `71b6a3dd8`):
  - `GlassCoverBadge` 改用 `BackdropFilter.grouped(filter: _coverBadgeBlur)`,
    并继续复用顶层同一 `ui.ImageFilter` 实例 (引擎合并要求 filter 相同);
    封面角标在网格/列表中互不重叠, 符合 `BackdropGroup` 使用条件.
  - `GlassSpringPageTransition` 的 State 为每个路由持有一个 `BackdropKey`,
    在 `AnimatedBuilder.child` 外以 `BackdropGroup(backdropKey: ...)` 包住
    页面子树: 同一页的角标共享一次 backdrop 读取与模糊; 转场期间同时可见的
    两页使用不同 key, 不会把重叠区域合并成同一结果; 玻璃关闭、非原生转场或
    减弱动效不走该分支时 `.grouped` 找不到 group, 自动退回未分组模糊, 与原
    行为一致.
  - 首页保留 `GlassBackdropHoistSlot` 并导出 `GlassBackdropHoistSlot`:
    搜索胶囊与底栏共享同一 `GlassBackdropGroup`, 将 Pass 1 blur/frost 收进
    共享层并共享 Pass 2 key, 设计上把两个浮层玻璃的整屏复制由 4 次减为 2 次.
  - 测试: 新增 `test/common/widgets/glass_cover_badge_test.dart` (角标继承
    外层 BackdropGroup key 且共享同一 filter; 无 group 时 key 为 null);
    `test/common/motion/page_transition_test.dart` 新增路由 BackdropGroup
    key 稳定用例.
- **真机复测 (build 5952 诊断包, 3 轮首页卡片 ↔ 视频详情, PID 过滤)**:
  - 修复后 (含角标合组 + hoist): push raster p50/p90/p99/max =
    6.3/13.1/16.3/17.3 ms (over8.3 = 21/66), pop = 3.3/17.1/21.4/23.8 ms
    (over8.3 = 21/70); build p50 1.5 / 0.7 ms. 基线为 push ~11.7-11.8 /
    pop ~10.9-11.1 ms p50, 稳态帧时间明显进入 120 Hz 预算: push 中后段
    约 3-6 ms, pop 中后段约 1.3-3.2 ms.
  - 剩余超标帧集中在转场起始两页大面积重叠的 4-7 帧 (push 首 5 帧约
    9-17 ms, pop 首 7 帧约 20→9 ms); 对照单轮 `nobadge` (push 7.4 / pop
    2.0 ms, pop 首帧仍 16-19 ms) 与 `glassoff springonly` (push 5.8 / pop
    2.0 ms, pop 全程 2-4 ms), 角标合组已消掉持续开销, 起始尖峰来自两页
    玻璃面重叠本身, 在保留所有玻璃面的硬约束下不再处理.
  - 控制台 GlassPerf 3 轮窗口: raster p50/p90/p99 = 2.9/10.4/21.4 ms,
    over8.3 = 49/371 (13.2 %, 含启动 141 ms 异常帧); `nobadge` 5.7 %、
    `glassoff springonly` 1.6 %.
- **构建与设备状态**:
  - 干净候选 build 5951 (profile arm64):
    `C:/Users/jnmjt/AppData/Local/Temp/motion-apk/candidate_5951.apk`.
  - 含上述修复与诊断开关的 build 5952:
    `C:/Users/jnmjt/AppData/Local/Temp/motion-apk/diag_group_5952.apk`.
  - 手机重新上线后通过局域网自扫端口连上 `192.168.100.139:38027`
    (CPH2653, Android 无线调试端口自动扫描); 短暂安装 5952 完成上述复测后
    已删除 `motion_diag` 开关文件并 `adb install -r` 覆盖回干净候选 5951
    (versionCode=5951 已确认), 设置保留; 未留下诊断包或开关.
- **测试与静态检查**: `flutter test --no-pub`: 145 passed / 2 既有失败
  (`deleted_account_test.dart`); `flutter analyze --no-pub`: 96 issues (均为
  既有 info), 0 error/warning.

## 17. 视频页转场遮挡裁剪与有效隔离复测 (2026-12-21)

- **用户反馈**: 上一轮修复后 "打开视频界面还是有点卡", 需要继续检测并修复.
- **诊断开关工具修复**: 此前 `run_variants1.py` 通过 `adb shell sh -c
  'echo ... > motion_diag'` 写开关, 设备 shell 解析后文件只有换行, 导致
  5945-5967 期间所有变体结果实际都是基线; 改为本地临时文件 + `adb push`
  后在快照诊断包 5968-5979 上重新隔离 (仅快照临时开关, 未进仓库):
  - `hidepushed` (隐藏被推入的视频页, 只画首页): push raster 首 12 帧
    [3.4, 12.2, 15.8, 12.5, 11.9, 9.1, 9.1, 7.6, 5.8, 6.0, 3.9, 3.9] ms,
    pop [5.6, 22.0, 14.1, 11.6, 9.6, 8.1, 5.1, 3.4, ...] ms;
    `hidepushed_glassoff_springonly` push 多在 1.5-2 ms (最高 ~8),
    pop 最高 7.8 后 1.3-2.0 ms → 纯位移与视频页内容很轻.
  - `hidepushed_surfaceless` (关闭 `GlassSurface`, 保留首页信息流角标):
    push max 7.5 / 多在 2-5 ms, pop [3.7, 4.5, 2.2, 1.9, 2.4, 2.1, ...] ms
    → 首页搜索胶囊与悬浮底栏两块 `GlassSurface` 是首页每帧重绘的主导成本.
    `nopass1` / `nopass2` 各减少约 4-10 ms; `nobadge` 中等 (push max 12.3,
    pop max 10.8); `noshare` (禁用同组 Pass 2 共享)、`norows` (整面 frost)、
    `frostone` (整云快速路径)、`nopill`、`opaque_pages`、`noambient`、
    `noshadow`、`norefr` 均无稳定收益; `noscene`/`hidefirst` 会让首页无法
    命中点击, 不作测量.
  - 因此上一节 "LiquidGlassLayer pass 只占约 3.5 ms" 的判断不成立: 在首页
    重绘时 Pass 1 frost/blur 与 Pass 2 backdrop+shader 合计约 10-14 ms/帧,
    角标合组仍保留 (约 2-3 ms).
  - **放弃的无损尝试**:
    - rowmask: 新写着色器让奇数物理行直接采样模糊结果替代 `FrostRows`,
      相位对齐与相关性验证通过, 但转场无收益, 发动态大面板开合反而变慢
      (打开稳态 9.5-10 ms vs 基线 3-8 ms, 关闭峰值 19-29 ms vs 20-27 ms),
      未移植.
    - `SnapshotWidget`: push raster p50 0.6 ms / pop max 10.8 ms, 但 Impeller
      下 `OffsetLayer.toImageSync` 无法正确栅格化 `BackdropFilter`: 慢速转场
      截图显示搜索胶囊变成纯灰 (127,127,127 vs 实时磨砂 238,236,239), 底栏
      失去磨砂, 即使 `noshare` 仍如此, 丢弃.
    - `GlassEffect` 的 `captureImage` 路径需要一块不含玻璃且非 `RepaintBoundary`
      无法快照的首页内容边界, 信息流内嵌角标 `BackdropFilter`, 且转场中每次
      位移都需重建捕获, 投入与风险过大, 本轮不做.
- **无损修复 (遮挡裁剪)**: 当本路由上方是"带不透明整屏玻璃背景的玻璃转场页"
  且其上无其他路由时, 下方路由只绘制上方页面尚未覆盖的左侧区域:
  - `GlassAmbientBackground` 在激活时通过 `GlassOpaquePage.mark(ModalRoute.of
    (context))` 标记所在 `PageRoute` (仅真正画了整屏不透明 canvas 背景的页面,
    如 `SimpleScaffold` / `GlassPageBackground`; 透明页不会被裁剪).
  - `MotionPageRoute` 覆写 `didChangeNext` 用 `WeakReference` 记录上方路由;
    仅当上方是 `MotionPageRoute`、`usesGlassSpring`、`opaque`、已标记且自身
    `secondaryAnimation == 0` 时启用. 裁剪宽度取上方页面的实际
    `primary = next.popGestureInProgress ? rawSecondary : _secondary.value`,
    覆盖"上方页面左缘 = (1 - primary) * 屏宽"的区域, 留 2 px 安全边避免
    上方页面抗锯齿边缘露出下层像素; 手势线性拖动与弹簧回弹均使用同一路径.
    `secondaryAnimation` 为 `ProxyAnimation` 且不是 `TrainHoppingAnimation`
    时才生效, 避免连推两页时误裁剪.
  - `_CoverClip` / `_RenderCoverClip` (RenderProxyBox): 可见比例 <= 0 时直接
    不画子树 (保留 element/state), 部分覆盖时用 `pushClipRect` 裁剪, 比例为 1
    时与原绘制路径完全一致. 以 `Stack` 外层固定节点存在, 不改变子树结构.
  - 效果: 返回时视频页完全盖住首页的首帧不再绘制首页 (16-18 ms → 2-6 ms),
    重叠阶段仅绘制未遮住的首页条带; 进入/返回过程中被遮住的玻璃
    `BackdropFilter` 整屏 pass 不再执行.
- **真机复测** (CPH2653 120Hz 1440x3168, `192.168.100.157:36977`, profile
  arm64, 诊断包 5977/5978 精确 primary, 5979 加 `GlassOpaquePage` 标记校验,
  每轮 tap 首页卡进入 + 返回):
  - 返回 pop: 基线首 12 帧约
    [17.2-18.5, 17.9-21.6, 16.4-21.2, 11.7-16.1, 9.1-10.4, 5.8-6.6, ...]
    ms, max 17.9-21.6, p90 16.4-18.5; 裁剪后首 12 帧约
    [2.1-6.4, 13.0-13.4, 12.0-13.9, 11.8-13.2, 9.5-12.9, 4.8-10.2, ...]
    ms, max 13.0-14.0, p90 12.0-13.1; 首帧下降约 12-15 ms, 重叠帧下降约
    4-7 ms. 加标记后的 5979 复测同样从 max 21.6 / p90 18.5 降到 max 13.9 /
    p90 12.7 ms, 确认视频页通过 `SimpleScaffold` → `GlassAmbientBackground`
    被正确标记.
  - 进入 push: 起始帧首页仍几乎完整可见, 无遮挡可裁, 前 3-4 帧仍约
    13-18 ms; 中后帧随覆盖比例增大有所下降 (p90 约 13-15 ms, 偶发 18-20 ms
    来自视频页异步加载触发的 UI build 尖峰, build p50 ~1.5 ms / p90 ~6-8 ms),
    整体为中性到小幅改善. 在保留首页两块 GlassSurface 的硬约束下, 起始几帧
    的整屏 backdrop pass 暂无无损消除办法.
  - 验证后已恢复干净候选 5959 (versionCode 5959, `adb install -r`) 并删除
    `/sdcard/Android/data/com.example.piliplus/files/motion_diag`.
- **测试与静态检查**: 新增 `test/common/motion/cover_clip_test.dart`
  (不透明标记页覆盖时不画下层并在外来页面左缘裁剪, 完成后恢复整页绘制;
  无标记透明页不裁剪); `flutter test --no-pub`: 152 passed / 2 既有失败
  (`deleted_account_test.dart`); `flutter analyze --no-pub`: 96 issues (均为
  既有 info), 0 error/warning.

## 18. 转场异步 UI 更新门控与收回卡顿定位 (2026-12-22)

- **用户反馈**: 打开视频界面 "还是有点卡"; 追加 "不止是弹出动画卡, 而且
  收回动画更卡" 与 "这都是待解决的问题"; 另询问 "为什么一直开我手机的自动
  旋转".
- **自动旋转核查**: 开测前读取 `accelerometer_rotation=0` (关闭),
  `user_rotation=0`. 测试过程中发现该项变为 1; 逐项隔离证实是测试脚本用
  `adb shell monkey` 启动 App 造成的: 即使 `monkey ... 0` (0 个事件) 且
  目标换成 `com.android.settings`, 执行后系统 `accelerometer_rotation` 也从
  0 变 1; 纯等待、`input tap`、`am start` 启动均保持 0. 应用本身不写该设置:
  `setting.hive` 中 `horizontalScreen=false` (启动仅 `portraitUpMode()`),
  源码与本次会话全部脚本均无 `settings put`/方向键写入. 已把所有测试脚本的
  monkey 启动改为 `am start -W -n com.example.piliplus/.icon.Smoked75`, 并
  `settings put system accelerometer_rotation 0` 恢复原状, 之后用 `am start`
  完成多轮开合验证该项始终为 0/0. 此前用户多次看到的自动旋转被打开即为该
  monkey 启动方式所致, 后续自动化不再使用 monkey.
- **诊断环境**: 手机换到 `192.168.100.245`; 原配对失效 (adb 证书
  `CERTIFICATE_UNKNOWN`), 用户给出配对端口/配对码重新 `adb pair` 后经 mDNS
  连接; 无线调试端口会随开关变化 (由会话自动扫描/用户给出端口). 诊断包 5982:
  `nodefer` (关闭门控), `traceintro` (ITRACE 分段计时), 既有 `skip*`/玻璃
  隔离开关与 `coverclip`. 每次变体独立冷启动首页内容不同, 单轮方差大; 采用
  启动后预热 10 s + 同会话 5 轮往返 (~120 帧) 的预热统计对比.
- **打开卡顿根因确认**: ITRACE 显示 `UgcIntroPanel.build` 内直接构造各段
  Widget 仅 0.02-0.29 ms, 但 `videoDetail`/tags/点赞关注状态/封面/评论数等
  异步响应在转场期间到达时, `Obx` 触发整段子树(element/child build、布局与
  图片解码) 在转场帧内重建, 形成 3-6 ms build 尖峰 (4 轮冷启 A/B: nodefer
  build p90 6.0-6.3 ms vs 门控 1.4-2.1 ms). 预热 5 轮 A/B (同一基线口径):
  - `coverclip` (门控开): push build p50/p90 1.3/2.4 ms, raster p50/p90/p99
    5.8/10.6/16.7 ms (over8.3 23/122); pop build 0.9/1.5, raster
    4.2/12.2/20.7 ms (over8.3 27/118).
  - `coverclip_nodefer`: push build 1.5/3.4 ms, raster 5.8/11.4/15.8 ms
    (over8.3 26/119); pop build 0.8/1.6, raster 4.8/13.7/17.8 ms (27/116).
  - 门控对打开动画 UI build 有效 (冷启 p90 约降 4 ms, 预热约降 1 ms 且消除
    响应早晚带来的尖峰), push raster 小幅改善; 收回动画不受门控影响 (符合
    预期).
- **无损修复 (转场更新门控)**: 新增 `lib/common/motion/route_update_gate.dart`
  (`RouteUpdateGate`): 按视频路由 `heroTag` 注册 (`VideoDetailPageV` initState
  注册、didChangeDependencies 绑定 `ModalRoute` 的 primary/secondary
  animation、dispose 注销), 转场动画运行期间 (`isAnimating`) 把 UI 更新排入
  队列, 动画结束后下一帧 post-frame 按序一次性 flush; 路由被 pop (dismissed)
  时丢弃队列避免向将销毁页面写入. 未注册 gate 的页面/测试直接立即执行.
  接入 `UgcIntroController` 的 `videoDetail`/`updateIndex`/封面/评论数、
  `staffRelations`/`userStat`、点赞投币收藏关注状态、`queryFollowStatus`
  (异步响应使用已加载 detail 不再依赖尚未写入的 `videoDetail.value`) 与
  `CommonIntroController.queryVideoTags`. `queryVideoIntro` 中播放器
  `onVideoDetailChange` 仍在响应到达时立即调用, 不在门控内, 不延迟起播.
  相关列表/通用列表门控经预热 `skiprelated` 对比 (push raster p50 4.5 vs
  5.8 ms, p90 10.5 vs 10.6 ms, build p90 2.0 vs 2.4 ms) 收益很小且会把
  `Skeleton` 闪烁 ShaderMask 留在转场期间, 已回退未保留.
- **收回动画残余定位 (5982 预热 5 轮)**:
  - `surfaceless` (关闭 `GlassSurface`): push raster p50/p90 4.8/7.2 ms
    (over8.3 3/125), pop 2.8/6.9 ms (over8.3 6/129) → 首页搜索胶囊 + 悬浮
    底栏两块 `GlassSurface` 的整屏 backdrop pass 仍占 pop 约 5 ms p90 /
    push 约 3.4 ms p90.
  - `nobadge`: push 5.5/9.2 (18/126), pop 3.7/10.9 (20/120) → 封面色差角标
    共享 blur 约 1.3-1.4 ms p90; `nopill` push 5.5/10.7, pop 4.0/12.9 无收益
    (关注玻璃按钮不是成本); 单轮 `nofrost`/`norefr` 置零参数不减少 pass
    数, pop p90 仍 13-14 ms.
  - `skipugcintro_skiprelated` 两次: pop p50/p90 3.5/7.8 与 3.5/8.1 ms
    (over8.3 10/130, 13/129), push p90 10.7-11.4 → 播放器下方内容 (简介
    面板或相关列表, 二选一在屏即约 4 ms p90): `skipugcintro` 单独 pop p90
    11.0, `skiprelated` 单独 12.3, `skipintrodesc` 11.7, `skipintroaction`
    13.2, 无单一部件可减; 属于滑出路由内容逐帧栅格化成本, 不能隐藏/替换.
  - 旧 `noexit` (去掉首页视差位移) pop p90 仍 11.0 ms, 说明成本来自每帧
    backdrop pass 而非 transform 抖动; 冻结视差无收益且会改变动画观感, 不做.
    结论: 在 §0 硬约束 (保留首页玻璃面/磨砂/折射, 不替换为纯色, 不做整页
    capture) 下, 收回动画的剩余成本是首页玻璃整屏 pass (~5 ms) + 滑出页
    内容 (~4 ms) 的结构性下限; 已确认无进一步无损代码改动. 打开动画同样
    受首页玻璃起始 2-5 帧 (10-17 ms) 限制.
- **测试与静态检查**: 新增 `test/common/motion/route_update_gate_test.dart`
  6 项 (空闲立即执行; push 动画结束按序 flush; 被覆盖页 reveal 结束 flush;
  pop dismissed 丢弃队列; dispose 清理; 注册表单例). `flutter test --no-pub`:
  158 passed / 2 既有失败 (`deleted_account_test.dart`); `flutter analyze
  --no-pub`: 96 issues (均为既有 info), 0 error/warning.
- **设备清理**: 删除 `/sdcard/Android/data/com.example.piliplus/files/motion_diag`,
  安装工作树干净候选 5983 (`adb install -r`, versionCode 5983), 包名仍为
  `com.example.piliplus`; 包内已确认无 `motion_diag`/`ITRACE`/`RouteTiming`
  诊断串; 用 `am start` + 两轮开合快速验证无崩溃/无致命日志;
  `accelerometer_rotation=0`/`user_rotation=0` 已恢复并复测保持. 诊断包
  5981/5982 留在临时目录 `motion-apk/`.

## 19. 封面时长角标局部磨砂修复 (2026-12-22)

- **用户反馈**: "而且主页的视频时长显示当前有bug, 没有液态玻璃效果, 而且在滑动时出现变化, 非常影响观感".
- **根因 (共享背景快照失效)**: §16 为省下每屏 8-10 个角标的整屏
  `BackdropFilter` 复制, 给路由加了 `BackdropGroup` 并让 `GlassCoverBadge`
  改用 `BackdropFilter.grouped`. `grouped` 只在整个组第一个 filter 绘制时
  捕获一次共享背景快照, 之后同组 filter 都复用该快照; 首页 `SliverGrid` 中
  第一张卡片先画封面再画角标, 快照取到的是第一张封面, 但后续卡片封面在快照
  之后才绘制, 其角标采样到的是过期/无关像素 (白底/页面背景), 渲染成没有
  模糊的平灰胶囊; 滚动改变卡片绘制顺序时, 哪个角标最先绘制随之变化, 角标
  外观就跟着变化. 真机截图 `home_now.png` 及放大图 `zoom_b1.png`/
  `zoom_b2.png` 确认只有左上第一个 `23:02` 角标取到蓝色封面模糊, 其余
  `05:00`/`10:48`/`07:52`/`12:12:05` 等均为平灰. 各卡片封面不同, 跨卡片
  共享同一背景快照本身不成立.
- **修复 (从各自封面局部取磨砂)**:
  - 移除 `GlassSpringPageTransition` 的路由级 `BackdropGroup` 与测试中对应
    断言 (该 group 只服务角标分组).
  - `NetworkImgLayer` 抽出 `memCacheSize` 与 `coverImageProvider` 两个辅助
    方法, 保证封面本身与角标缩略图解析到完全相同的 `ImageCache` 键
    (`CachedNetworkImageProvider` 同 URL/quality + `ResizeImage` 同
    `memCacheWidth`/`memCacheHeight`), 角标不额外下载或解码.
  - `GlassCoverBadge` 在提供封面地址、布局尺寸 (`coverSrc`/`coverWidth`/
    `coverHeight`) 且以 `right`/`bottom` 定位时, 解析同一已解码 `ui.Image`,
    用 `CustomPainter` 在角标尺寸的局部 `saveLayer`
    (`ImageFilter.blur(sigma 8, TileMode.clamp)`) 中按 `BoxFit.cover` +
    center 对齐绘制该封面, 再由外层 `ClipRRect` 裁圆角; 保持原
    `GlassRadii.chip` 半径 (8)、黑色 `.28` 蒙层、白色 `.18`/`.5` 细边、
    11sp 粗体白字及 `reduceLuxColor` 调制不变. 角标磨砂只随自身封面变化,
    滚动时稳定, 且完全不产生整屏 backdrop pass. 未提供封面几何信息时回退为
    不加入分组的普通 `BackdropFilter`; 关闭玻璃效果或文本为空时仍走原
    `PBadge(gray)`.
  - `VideoCardV` (时长角标) 与 `VideoCardH` (进度/时长角标) 传入封面地址及
    `LayoutBuilder` 的 `maxWidth`/`maxHeight`.
- **测试与静态检查**: `test/common/widgets/glass_cover_badge_test.dart` 改写
  为 3 项: 即使位于外层 `BackdropGroup` 内角标也绝不加入 (backdropKey 为
  null), 提供封面几何时无任何 `BackdropFilter` 且渲染局部磨砂 (红/蓝两半
  封面下渲染角标并逐像素校验取到其下方蓝色半区), 关闭玻璃时渲染普通角标;
  `page_transition_test.dart` 移除已删除的路由 group 测试.
  `flutter test --no-pub`: 158 passed / 2 既有失败
  (`deleted_account_test.dart`); `flutter analyze --no-pub`: 96 个既有
  issues, 无新增 error/warning.
- **构建与设备验证**: 工作树提交 `dfbaaf11f` (`fix(glass)`) 已推送 fork
  `feat/motion-and-animation-perf`. 同步修改文件到 `/home/yzhao/pili-motion`
  后 `build_diag.sh 5984` 成功, 干净候选 `candidate_5984.apk`
  (61,787,237 B, 无诊断补丁). 用户确认 `现在验证` 后执行: adb daemon 重启时
  旧端口 `38507` 拒绝, 自行 LAN 扫描连到 `192.168.100.245:39277`; 确认
  `files` 仅 `download` 后 `adb install -r candidate_5984.apk` 成功,
  versionCode=5984 / versionName=1.1.5-profile; force-stop 后
  `am start -W -n com.example.piliplus/.icon.Smoked75` 冷启动 (535 ms).
  首页截图 `home_5984.png`: `09:03` / `14:21` / `11:04` / `06:35` /
  `55:12` / `20:44` 六个角标各自呈封面局部颜色的模糊 (蓝灰 / 深棕 / 灰蓝 /
  暖红棕 / 深棕 / 深蓝), 均带磨砂与细边, 不再平灰. 上滑一屏后截图
  `home_5984_scrolled.png`: 新露出 `06:12` / `56:34` / `05:03` / `07:44`
  同样各自取到封面颜色 (黄绿 / 深灰 / 紫 / 深绿); 同一卡片 `55:12` /
  `20:44` 滚动前后角标区域对齐后平均绝对像素差为 0.80 / 0.73 (满 255),
  外观稳定. 全程未使用 monkey; 结束时 `accelerometer_rotation=0` /
  `user_rotation=0` 保持, `files` 仅 `download`, 进程日志无 FATAL /
  E/flutter 未处理异常, 设备留在干净候选 5984.

## 20. 文字输入弹窗关闭卡顿与打开视频页相关列表重建 (2026-12-22)

- **用户反馈**: "而且主要是关闭文字输入类的弹窗, 比如关闭动态发布弹窗时,
  会出现明显的卡顿, 非常严重"; 此前任务为 "继续检测分析并优化打开视频界面的
  起始卡顿".
- **动态发布弹窗关闭根因 (diag 5986/5987)**:
  - `GlassPopover` 外层 Stack 的条件子节点没有 key: 打开时 barrier 插入
    (clampedValue > 0.3) 和关闭起点移除, 以及 Blob A 开关, 都会让后续槽位
    错位, 重新配对并重建整个 `AdaptiveLiquidGlassLayer` 与 Blob B 内容子树;
    日志显示打开 +73-101 ms 与关闭 +~15 ms 出现 `panelInit`/`panelDispose`
    成对事件 (关闭两次 dispose), `CreateDynPanel` 被销毁重建, TextField
    失焦丢状态.
  - `_buildContentWithMeasurement` 中 `if (contentBlurSigma >= 0.05)` 条件
    包裹 `ImageFiltered`, 关闭首帧树深度变化再次重建内容 State.
  - 关闭时键盘立即收起. `_buildMeasuredOverlay` 每帧读取
    `MediaQuery.maybeViewInsetsOf`, 更新 `_keyboardInset` 并重算
    `_updatePositionAndClamping`; `_effectivePopoverHeight()` 在关闭过程中
    从 438 变回 520, 每帧重设收缩几何/restingRect, 弹层一边收起一边变形跳动.
  - 菜单 `glass_menu_internal.dart` 同类问题: 外层 Stack barrier/blob 槽位
    无 key; `_buildListContent` 在 `itemOpacity < 0.999` 时才包裹
    `Opacity`, 开关切换重建全部行 State; `_blurRows` 在 sigma < 0.05 时直接
    返回 child, 否则包 `ImageFiltered`, 关闭首帧树深度变化.
- **修复 (无损, 结构/生命周期)**:
  - `glass_popover_internal.dart`: 外层 barrier 与 glass 槽位, Blob A/B 槽位
    全部加 `ValueKey`; `ImageFiltered` 始终挂载, 用 `enabled: contentBlurSigma
    >= 0.05` 控制 (关闭时零开销直通, 保持 State); 关闭阶段冻结几何,
    不再订阅/应用键盘 inset 变化与 `_updatePositionAndClamping`, 打开时
    `_openPopover` 重新读取实时 inset; 键盘跟随只在非 closing 时更新.
  - `glass_menu_internal.dart`: barrier/glass 与 Blob A/B 槽位加 key; 行内容
    用 `GlobalKey _rowsKey` + `KeyedSubtree` 在条件 `Opacity` 包裹前后保持
    State (不常驻 OpacityLayer); `_blurRows` 改为始终挂载 `ImageFiltered`
    + `enabled`.
  - 保持 `blurRampDuration: Duration.zero`, `GlassQuality.premium`, 玻璃
    圆角/模糊/透明度/时长/点击关闭遮罩等全部不变.
- **弹窗验证 (diag 5991, 修复 + poptrace)**:
  - 3 轮动态发布开合 (序列 `192.168.100.245:39277`), 每轮仅一次
    `panelInit` 与一次同 id `panelDispose` (`420449172`/`383814854`/
    `790808922`), `pubDispose hasFocus=false`; 关闭阶段 `kbChange` 为 0
    (60 条 `kbChange` 全部是打开期键盘升起且 `closing=false`), 关闭期间
    `Metrics` 键盘 inset 1150→0 逐帧下降而 `close` 日志保持 `kb=290 h=438`,
    不再发生几何重定向/重建.
  - 关闭阶段 raster p50 2.2-3.2 / p90 11.7-18.9 / max 24.8-38.5 ms,
    >8.3 ms 每轮 5 帧, tail p90 2.0-3.3 ms; 旧 diag 5987 关闭 p90
    13.4-25.0 / max 23.3-46.5 ms, >8.3 5-6 帧. 剩余重帧为弹层整面玻璃
    backdrop pass 的固有成本 (diag 5989 隔离: 关闭 `popnoglass` p90 5.4 /
    max 10.4 ms; `popnoshader`/`popnopass1` 各只覆盖一半, `popnoshadow`/
    `popnofrost`/`popunweighted`/`popnobloba` 无显著收益), 在 §0 硬约束下
    不改动.
  - 截图确认打开时玻璃弹层与键盘正常, 关闭后回到动态列表, 底部导航/玻璃
    无异常; 设备恢复干净候选 5990.
- **打开视频页起始卡顿根因与修复 (diag 5992-5996)**:
  - `OpenTrace` 事件 + `[FR]` 帧日志 (diag 5993) 显示: 点击视频卡后
    ~190-215 ms 相关视频接口返回, 此时仍在 push 转场动画 (~310 ms 结束);
    `RelatedVideoPanel` 的 Obx 立即把骨架网格换成 5 个 `VideoCardH`, 造成
    转场中 build 尖峰 20.0 ms (cycle 0) / 11.5 ms (cycle 1); `cardH` 自身
    build 仅 14-101 us, `NetworkImgLayer` >500 us 无记录, `badgeResolve`
    8-79 us, 但每个卡片的 `GlassPopupMenuButton` 在卡片 build 时就调用
    `buildGlassMenu`, 为 8 个菜单标签各创建 `TextPainter` 并 layout 两次
    (估算宽度 + 换行检查): 5 个卡片 `menuLayout` 合计 10.5 ms (cycle 0) /
    2.5 ms (cycle 1), 首帧 header 菜单也占 1.0-1.8 ms.
  - 无损修复: `buildGlassMenu` 增加有界 (256) 标签宽度缓存, key 为
    (文本, 完整测量 `TextStyle`, `TextScaler`, `TextDirection`), 命中直接
    返回相同宽度; `rowStyle` 提到 `buildGlassMenu` 内只计算一次传入
    `_glassItem`; 新增单元测试验证第二次构建零重复测量且宽度一致.
  - diag 5995 (缓存 + 探针) 真机复测: 5 个相关卡片 `menuLayout` 合计
    1.4 ms (cycle 0) / 0.65 ms (cycle 1), 相关列表更新帧不再进入 >2.5 ms
    build 列表; 两轮打开窗口 build p90 2.4 / max 14.3 ms, raster p90 8.4 /
    max 15.9 ms, >8.3 ms 12 帧. 首帧 build 10.6/5.8 ms, 首帧 raster
    15.9/14.9 ms; 剩余最大 build 尖峰 6.8-14.3 ms 为 gate 放行后
    `UgcIntroPanel` 完整内容在转场结束后挂载 (`ugcObx` 配置本身仅
    65-304 us, 其余为子组件 build/layout), 首帧重 raster 为两页玻璃
    重叠的固有玻璃 pass; 均属 §0 保留成本, 未再降低视觉/玻璃规格.
- **测试与静态检查**: 新增
  `test/common/widgets/glass_popover_lifecycle_test.dart` 2 项 (打开/关闭
  内容 State 不重建; 关闭期间键盘收起时保持收起前几何且再次打开重新读取
  实时 inset), `glass_popup_menu_test.dart` 新增菜单行 State 生命周期与
  标签宽度缓存测试; 聚焦测试 3 个文件全部通过. 全量 `flutter test --no-pub`:
  162 passed / 2 既有 `deleted_account_test.dart` 失败; `flutter analyze
  --no-pub`: 96 既有 info, 0 新增 error/warning.
- **构建与设备清理**: 快照 `/home/yzhao/pili-motion` 恢复为干净工作树代码
  (无诊断开关/探针) 后构建候选 5997 (`candidate_5997.apk`); 验证后删除
  `/sdcard/Android/data/com.example.piliplus/files/motion_diag`, 设备恢复
  干净候选 5997, `accelerometer_rotation=0` / `user_rotation=0`, `files`
  仅 `download`, 未使用 monkey.

## 21. 剩余卡顿巡检: 搜索页键盘 inset 与历史词芯片表面 (2026-12-22)

- **用户请求**: "继续检测分析并优化剩余卡顿". 在 §20 之后继续巡检输入
  弹窗, 底部导航与搜索页.
- **巡检结果 (diag 5998/5999/6000, 均来自同一 `[FR]` 帧日志口径)**:
  - 文字输入弹窗 `showGlassInputDialog` (黑名单添加) 关闭: build p50
    1.8-2.0 / p90 2.6-3.4 / max 4-5.5 ms, raster p50 2.5-3.1 / p90
    4.3-5.9 / max 8-11.4 ms, >8.3 ms 每轮仅 0-2 帧; 无严重卡顿, 不改.
  - 底部导航 `FloatingNavigationBar` 按压/切页 (tab survey): 同 tab 点击
    (当前动态页) raster 2-6 帧 >8.3 ms, 早期帧 max 9-16 ms; 首页切到动态
    页除起始 0-58 ms 外还有 +149-166 ms 与 +614-647 ms 两段重帧, 合计约
    9 帧 >8.3 ms, raster max 11.8-15.1 ms, build 约 1.4-4 ms (首次切换
    一次 10.5 ms). diag 5999 隔离 (`nav_nolens` / `nav_nogrow`) 噪声大且
    不显著: base/nolens/nogrow 各约 1-4 帧超阈值, 两项同时关闭仍有重帧,
    暂无法归因, 未改动.
  - 搜索页 (`/search`) 打开与关闭是当前剩余卡顿的主要来源:
    - 打开: 热态首帧 build 8.5-13 ms, 冷启进程首次打开 19-40 ms; raster
      p90 7-11 ms / max 10-20 ms, 每次 3-7 帧 >8.3 ms. `search_nohist`
      变体 (跳过历史词墙) 热态打开 build max 降到 2.4-3.4 ms (base
      10-11 ms), 历史词墙约 60 个 `SearchText` 占约 7-8 ms build; 去掉
      历史词后 raster 重帧仍在, 为路由/玻璃转场固有成本.
    - 关闭 (键盘可见时点返回): build p50 2.2-3.0 / p90 3.6-5.3 / max
      4.4-11.6 ms, raster p90 8.8-11.8 / max 10.9-17.7 ms, 4-7 帧
      >8.3 ms. 先隐藏键盘再点返回: build p50 约 1.1 / p90 1.9-2.5 ms,
      raster 仍 5-7 帧 8.8-13.6 ms. 仅 `you hidekb` 时 build p50 2.5 ms
      (历史词 sliver 重排); `ins_none` 变体跳过 `ViewInsetsSafeArea` 后
      关闭 build p90 降到 2.2-3.3 ms (base 3.6-4.3 ms).
  - 每个 `SearchText` 原先各自挂一个 `Material`, 会构建
    `AnimatedDefaultTextStyle` + `_MaterialInterior` (隐式动画控制器) 与
    `_InkFeatures`; 约 60 个历史词芯片挂载约 120 个隐式动画 ticker.
- **修复 (无损, 结构/生命周期)**:
  - `lib/common/widgets/view_insets_safe_area.dart`: 由 Stateless 直接读取
    `MediaQuery.viewInsetsOf` 改为 Stateful 冻结转场期 inset. 当当前路由
    primary/secondary 动画正在播放时 (`isAnimating`) 保持上一次 inset 不变,
    转场结束由 status listener 补读实时 inset; 非转场期键盘变化仍即时生效.
    避免 push/pop 动画与键盘升降同时发生时页面每帧重排/缩放.
  - `lib/pages/search/widgets/search_text.dart`: 新增默认关闭的 `useInk`
    选项; 为 true 时芯片不再创建独立 `Material`, 改用 `Ink` (BoxDecoration
    颜色/圆角不变) + `InkWell`, 由祖先透明 `Material` 统一承载墨水层.
  - `lib/pages/search/view.dart`: 搜索页 scroll view 外层包一个
    `Material(type: MaterialType.transparency)`; 历史词墙的 `SearchText`
    传 `useInk: true`. 间距/padding/字号/圆角/点击行为/水波纹
    与配色不变. 像素测试确认静止与滚动后画面逐字节一致.
- **测试与静态检查**: 新增
  `test/common/widgets/view_insets_safe_area_test.dart` 1 项 (转场期间
  inset 变化不重排, 转场结束后补读, 非转场期即时生效) 与
  `test/pages/search/search_text_test.dart` 3 项 (`useInk` 在祖先 Material
  上绘制且无子 Material, 点击回调正常, 新旧芯片静止/滚动像素逐字节一致);
  全量 `flutter test --no-pub`: 166 passed / 2 既有 `deleted_account_test.dart`
  失败; `flutter analyze --no-pub`: 96 既有 info, 0 新增 error/warning.
- **设备验证状态 (未完成)**: 已构建含诊断开关的 6000/6001 并安装 6001
  准备做修复前后 A/B, 但手机在测量前离开局域网 (`192.168.100.245`
  ping 不可达, ARP 无表项, LAN 存活主机与高端口扫描均无 ADB 端点,
  mDNS 为空). 因此本轮修复只完成单元/像素/静态检查, 尚未得到真机帧
  时间与屏幕验证. 干净候选 6002 已从同步后的快照构建
  (`candidate_6002.apk`, 61,789,525 B, 包内 `motion_diag`/`[FR]`/
  `OpenTrace` 等诊断串计数均为 0). 手机重新上线后需: 删除
  `/sdcard/Android/data/com.example.piliplus/files/motion_diag`, 安装干净
  候选 6002 (`candidate_6002.apk`), 确认 versionCode/rotation/files 目录
  并做搜索页打开/滚动/关闭截图与必要复测. 剩余 raster 重帧 (搜索页转场
  玻璃,底栏动画) 属 §0 保留成本或尚待定位.

## 22. 返回灰色遮罩修复与设备状态纠正 (2026-12-23)

- **用户反馈**: "当前app在返回上一级时, 会莫名出现灰色遮罩, 而且还可能
  闪退"; "提升流畅度提升在什么地方了?? 这么多轮优化还是卡的要死".
- **设备状态纠正**: 手机重新上线后位于 `192.168.100.147:45819`; 检查发现
  手机上仍是上一轮残留的诊断包 6001 与 `/sdcard/Android/data/com.example.
  piliplus/files/motion_diag` (flags `poptrace search_ink`), 且该诊断包由
  未完全同步的快照构建, 与最终代码不一致. 立即删除 `motion_diag`, 安装
  干净候选 6002 (`versionCode=6002`, `1.1.5-profile`). 在 6002 上依次测试
  搜索页打开/返回, 视频页打开/返回, 动态发布弹窗打开/返回与边缘返回手势:
  进程保持存活, `dumpsys activity exit-info` 无崩溃记录, logcat 无
  `E/flutter`/FATAL; 之前反馈的 "闪退" 未在干净包复现 (残留诊断包与
  最终源码不一致是最大嫌疑, 但未最终证实). 以后不得把诊断包留在设备上
  给用户使用.
- **灰色遮罩根因 (真机录屏)**: `screenrecord` 抽帧对比确认返回动画期间
  下层页面被转场 scrim 整体压灰. `GlassSpringPageTransition` 的
  `scrimAlpha = 0.18 * secondary` 同时用于 push 与 pop; push 时遮罩盖在
  后退的旧页面上是设计效果, 但 pop 时下层 `secondaryAnimation` 从 1 降到
  0, 上一页刚被滑出的上层页面露出时 scrim 仍接近满值, 整页呈现灰色蒙层并
  在约 300 ms 内淡出 (下层区域亮度 p90 在返回中段约 225-234, 结束后
  251). 用户感知为返回时莫名出现灰色遮罩.
- **修复 (动效回归)**: `lib/common/motion/page_transition.dart` 在
  `_buildContent` 中记录 raw secondary 上次值与方向: rawSecondary 下降
  (pop 或返回手势正在揭示当前页) 时 `scrimAlpha` 置 0; 上升 (push 或取消
  返回手势) 时恢复 `0.18 * secondary`. 方向切换只发生在覆盖页仍遮住下层
  或开始揭示的瞬间, 不改变 push 的旧页压暗效果, 只去掉返回时压在新页面上的
  灰色蒙层.
- **测试与静态检查**: 更新
  `test/common/motion/page_transition_test.dart` (pop 曲线测试断言 scrim
  alpha 为 0; 新增 "revealing pop clears the scrim and a push restores it"
  验证返回清除/前推恢复) 与 `test/common/motion/cover_clip_test.dart`
  (返回中段下层像素要求纯红 `r=1.0`, 不再允许被 scrim 压暗). `dart format`
  3 文件 0 改变; `flutter analyze --no-pub`: 96 既有 info, 0 新增
  error/warning; 全量 `flutter test --no-pub`: 167 passed / 2 既有
  `deleted_account_test.dart` 失败.
- **候选 6003 真机验证**: 干净快照构建 `candidate_6003.apk`
  (61,788,785 B, 包内 `motion_diag`/`[FR]`/`OpenTrace` 等诊断串计数均为 0),
  `adb install -r` 安装后 `versionCode=6003` / `1.1.5-profile`, 无
  `motion_diag`, `files` 仅 `download`, `accelerometer_rotation=0` /
  `user_rotation=0`. 录屏复测视频页返回: 过渡帧下层首页背景亮度 p90 保持
  248-252 (修复前同段 225-251 的灰色下压), 画面无灰色蒙层, 无 FATAL/
  `E/flutter`, 进程正常; 设备留在干净候选 6003.
- **性能现实 (诚实记录)**: 干净候选 6002 上手机会话 (启动, 搜索页往返,
  视频页往返, 动态发布弹窗, 首页滑动) 的 `GlassPerfProbe` 汇总:
  frames=1311, UI p50/p90/p99=1.1/2.5/18.2 ms, raster
  p50/p90/p99=3.9/10.1/24.4 ms, rasterMax=66.9 ms, over8.3ms=173
  (13.2%). 其中两次首页滑动新增 184 帧仅增加 6 帧超限 (3.3%), 滚动本身
  已基本流畅; 剩余卡顿集中在页面转场与弹窗开合, raster 仍频繁 10-25 ms.
  此前多轮优化确实降低了 UI build (转场 p90 约 2.4 ms), 弹层关闭首帧
  (16-18.5 → 2.1-6.4 ms), 菜单标签测量 (2.5-10.5 → 0.65-1.4 ms) 与搜索
  历史词墙 build (7-8 ms), 但没有解决过渡期间多层 premium 玻璃全屏
  backdrop pass 的 raster 主导成本; 对用户可感知的流畅度提升有限, 之前
  以 build 指标宣称优化完成的表述不准确. 在 §0 不降观感/全量 premium
  约束下, 目前没有已验证的无损方案能把转场 raster 压到 8.3 ms 内:
  下层页面玻璃缓存受限于 Impeller 无法在快照中栅格化 BackdropFilter
  (此前 SnapshotWidget 验证角标/胶囊变灰), 进一步优化需要引擎侧支持或
  放宽动画期间的玻璃视觉约束 (需用户明确同意, 本轮未做).

## 23. 通用玻璃弹窗改为无淡入形变路由 (2026-12-23)

- **问题与根因**: 旧 `showGlassDialog` 成功路径是 Material `showDialog` +
  整页 `FadeTransition` + `_GlassDialogEntrance` 径向缩放, 与 popover/menu
  的 teardrop morph 不统一. `FadeTransition` 在 alpha < 255 时 Impeller
  对包内玻璃走 flat fallback (不绘制 BackdropFilter/frost), 直到路由结束
  才切回真实 premium 玻璃, 造成观感跳变与透明尾帧成本. 评论区右键菜单
  原先先 pop 菜单再同步调用 `onPressed`, 新确认框推入时旧菜单关闭层仍在
  播 spring, 两层玻璃重叠.
- **实现**: 新增 `lib/common/widgets/glass_dialog_morph.dart`:
  `GlassDialogMorphRoute` (`PopupRoute`) + 自绘模态 barrier 与
  `_GlassDialogMorphPresenter`. barrier 与玻璃是兄弟节点而非
  `Opacity`/`FadeTransition` 父节点; 弹窗从菜单行矩形/hand off 锚点或触摸
  点形变为居中 platter, 再按 `LiquidMorphPhysics` 反演关闭 teardrop.
  仅一个 `AdaptiveLiquidGlassLayer`/`GlassContainer`, 圆角取自
  `GlassRadii`/`glassOverlaySettings`, 保持 premium quality、折射、高光、
  frost、blur 与透明度; 无 Blob A ghost. 内容先在 offstage 测量自然尺寸,
  之后以稳定 key + `SizeChangedLayoutNotifier` 始终挂载, 测量与 settle
  期间内容 State 不重建; 关闭期冻结几何. 路由时长沿用 `MotionClock.scale`
  (420 ms 进 / 440 ms 退, 不缩短动画); reduce motion 直接到 settled 且
  duration 为零; 继承主题捕获、barrier 语义与返回结果语义.
  `showGlassDialog` 默认走新路径; `animationStyle` 显式指定、全屏或
  `GlassEffect.isActive == false` 保留原路径; Geetest Android 全屏 WebView
  显式 `useGlassMorph: false`. `GlassAlertDialog`/`GlassSimpleDialog` 通过
  `GlassDialogMorphScope` 提供 label/inset/constraints/alignment, 在测量期
  只构建内容, 不嵌套第二个 platter.
- **菜单到确认框 handoff**: 新增
  `third_party/liquid_glass_widgets/lib/utils/glass_morph_handoff.dart`
  单次 offer/take/claim 令牌, 并从 barrel 导出. 上下文菜单行改为先
  `offer(rowRect, sourceRoute)` 再调用 `onPressed`, 新弹窗取走令牌后从该
  行矩形起跳; 菜单立即通过 `ValueNotifier` 切为 `SizedBox.shrink()`
  (不再绘制旧玻璃/关闭层), 路由历史条目在新路由允许后 `removeRoute`.
  未认领的普通菜单项仍关闭菜单; 含回调自行 push 路由的情况也有兜底移除.
- **真机发现的重复弹窗回归**: 6004 真机验证时用户报告 "确认窗口弹出了两个".
  用临时 trace 包 6007/6008 定位: 单次 `onPressed` 调用了两次
  `showGlassDialog`; `_GlassContextMenuActionState._handleTap` 触发一次,
  `_GlassContextMenuRouteStaticState.endGlide` 在全局 `PointerUpEvent` 中
  又把同一行当滑选提交再次调用 `action.onPressed`. 根因是
  `_handleGlobalPointer` 对非交互式菜单也处理了指针抬起. 修复为只有
  `route.isInteractive` 的长按滑选路径才消费全局指针移动/抬起; 普通行点击
  完全交给行自身 `GestureDetector`, 同时修正了普通菜单项回调双执行.
  新增 widget 回归测试 "a context menu row tap fires its action exactly
  once". 诊断 trace 已从源码与最终候选包移除.
- **测试与静态检查**: 新增
  `test/common/widgets/glass_dialog_morph_test.dart` 6 项 (morph route 无
  FadeTransition/结果语义、barrier 与 reduced motion、内容 State 保持与
  按钮可用、handoff 令牌、菜单到弹窗 handoff、菜单行单次 action). 聚焦
  `flutter test --no-pub test/common/widgets/glass_dialog_morph_test.dart
  test/common/motion/page_transition_test.dart
  test/common/widgets/glass_popup_menu_test.dart
  test/common/widgets/glass_popover_lifecycle_test.dart`: 34 passed. 全量
  `flutter test --no-pub`: 173 passed / 2 既有 `deleted_account_test.dart`
  失败. 全量 `flutter analyze --no-pub`: 0 error, 4 既有 warning, 94 info
  (本轮文件无新增 error/warning; 测试两处 info 已在最终提交前清理,
  清理后仅重跑聚焦测试未重跑全量 analyze). 注意 6004 录屏因重复弹窗回归
  不作为最终视觉验收依据; 本轮未新增 frame-time/像素 A/B 数据.
- **候选 6009 真机功能验证**: 干净快照构建
  `candidate_6009.apk` (61.8 MB, `versionCode=6009`,
  `versionName=1.1.5-profile`), 源码/包内 `GlassMorphTrace` 计数为 0.
  在 CPH2653 (`192.168.100.147:45819`, 1440x3168) 上验证视频页评论长按
  菜单 -> 点击 "加入黑名单": 菜单项与旧关闭层消失, 只出现一个确认
  `GlassAlertDialog` (UI 树中标题/正文/本地屏蔽/取消/确认各一份); 单击系统
  返回键后弹窗完全关闭并回到评论页; 再开弹窗点 "取消" 正常回到评论页;
  普通菜单项 "复制全部" 只执行一次并正常关闭菜单; "检测 AI 账号" 弹窗可
  打开并单击返回关闭. 全程无 `E/flutter`/`FATAL EXCEPTION`/
  `Unhandled Exception`. 最终设备停留在干净候选 6009, 未留诊断开关或
  录屏/截图临时文件.
- **明确未做**: bottom sheet 仍为 slide + materialize; `PublishRoute`/
  `HeroDialogRoute` 未迁移; 自定义 `animationStyle` 或 fullscreen 弹窗仍走
  原 fade 路径; `_buildFallback` 仍是 FadeTransition, 当前通过 opt-out
  避免把整面玻璃塞入其中, 但未全面审计所有自定义 builder 的异常回退.

## 24. 返回手势镜像、返回重绘与玻璃滤镜生命周期 (2026-12-25)

- **用户补充的关键事实**: 灰色遮罩不是新装后立即出现, 而是使用越久概率越高,
  后来几乎必现并伴随闪退; 返回时还有明暗变化; 左右边缘滑动都向右退场,
  右缘向内滑不跟手. 这否定了把问题仅归为某个固定路由或单纯 scrim 颜色.
- **遮挡裁剪的返回缺口**: 6a 诊断构建的持久灰屏截图中, 左侧仍能辨认下层
  页面, 右侧是未绘制的纯灰底; 根因方向是 `_CoverClip` 在返回期间仍按
  离场页面的比例裁剪下层. 旧 §22 只清零 scrim, 没有修复裁剪. 现在
  遮挡裁剪只在 `!_secondaryReversing` 的推入/回弹重新覆盖阶段生效, 返回
  揭示时下层整页重绘, 不再把可见性交给正在离场的页面的像素.
  `cover_clip_test` 从"返回时被遮区域仍为底色"改为"返回中段整页已绘制".
- **右缘返回方向错误**: `handleStartBackGesture`/`handleUpdateBackGestureProgress`
  忽略了 `PredictiveBackEvent.swipeEdge`, 把两侧都映射为同一个向右退场.
  现在顶路由记录返回边缘, 右缘向内滑时顶页向左跟随手指, 下层页面以镜像
  `+0.28 * secondary` 视差进入, 取消后弹簧回位并清除方向, 后续普通返回
  不会继承错误方向. 左缘仍向右跟手; 返回揭示期间 scrim 保持 0.
  新增 `right_edge_back_test.dart` 三项: 右缘分步位移/取消/随后普通返回,
  右缘提交连续向左, 左缘仍连续向右.
- **随使用累积的原生资源**: `RenderLiquidGlassLayer` 每次重绘都重新创建
  shader `ImageFilter`, 运动融合路径每帧还新建 compose; 旧原生滤镜只能等
  finalization. 现按渲染层缓存 shader filter, 融合 compose 按内部 frost
  filter 身份复用, dispose 时先清空层 filter 再释放缓存引用. 这是资源
  生命周期修复, 但本轮 24 次往返的内存稳定不能单独证明它就是此前灰屏/
  闪退的唯一原因; 仍需长时使用验证.
- **性能实现与边界**: 发布等 premium `GlassPopover` 仅在 morph 动画期间
  把整个霜化面融合进一次 shader backdrop 读取, 静止恢复原 ghost/折射;
  reduce-motion/零时长落端点不进入融合. 6018 诊断构建打开中段 raster 从
  原约 17-31 ms 降到约 6-11 ms; 收回前段仍约 10-25 ms, 并未达到 120 Hz
  全帧预算, 不能声称弹层已全面流畅.
- **离线验证**: 同构建 SDK 对修改的转场/renderer/测试执行 analyze, 0 issue;
  转场、裁剪与右缘合计 21 项测试全通过. 另曾用临时诊断包抓路由轨迹和灰屏,
  最终源码不含 `[MT]`/`[RP]`/`[CLIP]` 或 `motion_diag`; 已删除诊断包痕迹.
- **候选 6020 真机取证**: 包内无诊断串, versionCode=6020. 右缘向内滑的
  中间截图中视频页向左偏移, 右侧开始露出下层首页, 松手后落回首页; 左缘
  向右滑中间帧相反, 松手后回首页; 两侧中间帧无灰底/异常明暗. 动态页发布
  弹层打开/关闭截图正常, 进程保持存活, 无 `E/flutter`/异常. 连续 24 次
  首页→视频→系统返回后 PID 不变; Native Heap 从冷启 63.9 MB 到热态后
  72-75 MB 区间波动, EGL mtrack 始终 54,948 KB, PSS 约 342-393 MB 区间
  波动, 未见单调增长. 测试结束设备回首页, 停留在干净候选 6020.
- **未完成/诚实边界**: 真机取消手势未用触摸稳定复现, 由 widget 平台通道
  测试覆盖; 24 次往返是短时热态检查, 不等价于用户长时间使用; 灰屏的
  累积触发链尚未在 6020 上长时重现来最终确认已彻底消除. 返回关闭弹层
  前段 raster 仍偏高, 长时内存/GPU 资源与灰屏复现需继续观察.

## 25. 半程返回手指反向时下层页面闪烁 (2026-12-25)

- **用户反馈**: 返回上一级时, 半屏状态下上一级界面闪烁严重. 本轮没有
  把 §24 的"中间帧正常"当作最终结论, 在干净 6020 上重新定点复现.
- **受控复现**: 用 `input motionevent DOWN/MOVE` 把右缘返回停在 `x=800`
  (物理像素), 连续截图; 再只把手指向右回拉到 `x=850`, 然后回到 `x=800`.
  取右侧已揭示下层页面固定区域 `(1100,900)-(1430,2300)` 的缩略图均值:
  - 前向停在 800: `(176.22,185.69,184.80)`;
  - 回拉到 850: `(157.36,165.47,165.08)`, 整面瞬间暗约 10.7%;
  - 再前向回到 800: 精确恢复 `(176.22,185.69,184.80)`.
  同一位置静止连续截图的 `x>1000` 区域逐像素差为 0, 因此不是屏幕刷新
  噪声或内容正在加载, 而是运动方向改变直接触发整页明暗跳变.
- **根因**: §22 引入的 `_secondaryReversing` 每帧按 raw secondary 与
  `_lastRawSecondary` 的大小关系覆盖. 右缘返回 raw 下降时为 true,
  下层 scrim=0 且关闭遮挡裁剪; 手指任何微小反向使 raw 上升, 立刻变成
  false, scrim 在同一帧跳到 `0.18 * secondary`, 裁剪也重新启用; 再反向
  又清空. 手指在边界附近来回必然重复暗/亮切换, 这就是半屏闪烁, 不是
  下层页面图片本身闪烁. 它也解释单纯单调 ADB swipe/静态截图未暴露此问题.
- **修复**: 把逐帧方向改成返回状态锁存 `_revealingFromPop`. raw 只有在
  严格低于上一帧且处于两端点之间时才置 true; 中途回升 (手指回拉) 保持
  true; 只有到达完全揭示 0 或完全覆盖 1 的端点才清 false. 两端点分别是
  下层完全可见或完全被遮住, 因而清锁存本身不会造成可见闪烁. 整个返回
  手势无论怎样往返, 下层一直 scrim=0 且整页绘制; 取消回弹一路保持,
  回到覆盖端点后下一次推入从 0 上升, 锁存为 false, 原有推入压暗恢复.
- **回归测试**: 动画单元测试改为在先前揭示后依次回探 `.7/.8/.75/.9/.6`,
  每步 scrim 必须为 0; 到覆盖端点 1 后重新从 0 推入到 .5 必须恢复原推入
  scrim. 真实 `MotionPageRoute` 右缘测试在 `.7 → .68 → .72 → .70` 手指
  往返中同时断言顶页/下层的位移跟手及所有 scrim alpha 为 0, 并在取消
  回弹中继续断言为 0. 转场/裁剪/方向 21 项测试全通过, 修改文件 analyze
  0 issue.
- **候选 6021 真机复测**: 相同 `x800 → x850 → x800` 序列的下层区域均值
  为 `(174.21,173.41,182.50) → (174.83,174.14,182.95) →
  (174.21,173.41,182.50)`. 回拉只随约一个像素的位移轻微变化 (+0.62),
  不再出现约 19 级的整面暗跳; 两次停在 800 的下层区域逐像素 MAE=0.
  (6020/6021 为两次独立启动, 首页内容不必相同, 只比较各自序列内部.)
  手势结束正常返回首页, PID 存活, 无 `E/flutter`/异常; 设备停留干净
  6021. 本修复针对方向翻转触发的 scrim/裁剪抖动, 不把它扩张表述为已
  证明长时灰屏/闪退消失.

## 26. 弹出/收回动画全量审计、统一弹簧与液态玻璃缺口 (2026-12-25)

- **用户问题**: 再次全量检查各类弹出动画是否有液态玻璃漏覆盖或弹出/收回
  动画不一致; 当前弹出收回速度在不同控件之间仍有差异, 要查清原因并统一
  视觉速度. 本轮没有把"都用了 `GlassMotion.durationScale`"当作已统一,
  而是逐类读取真实驱动时钟并用同一组 40/80/120/… ms 采样比较.
- **根因不是单一速度值, 而是至少四套并行时钟**:
  1. 路由/旧 Dialog/ModalSheet/发布面板用 `MotionCurves.sheet`
     (`MotionSpring(360ms, bounce .28)`): 实际归一化打开进度 40/80/120/
     160 ms 为 `.333/.758/.978/1.037`, 非常前倾, 大面板像"弹一下就到顶";
     旧路由收回是该曲线 flipped, 80 ms 只剩 `.242` 的视觉余量.
  2. 包内 `GlassPopover`/`GlassMenu`/`GlassDialogMorph` 用 `MorphSpeed.fast`
     旧弹簧: 打开 stiffness 382.2/damping 29.67, 80/160/240 ms 为
     `.537/.945/1.025`, ticker 约 384 ms 稳定; 收回 stiffness 590/
     damping 41.9, 80/160/240 ms 剩余 `.369/.042/-.004`, 旧容差下 ticker
     活到约 413 ms. 它们与路由不是同一曲线, 也不在同一时刻到达.
  3. `GlassMorphController._sizeStretch` 按 morph 尺寸把时钟拉长, 大菜单/
     弹层最多 1.45 倍: 同一类控件中小的先到、大的后到. 这是控件之间速度
     不一致最直接的来源之一.
  4. 入口各自写死时长: `GlassDialogMorphRoute` 420/440 ms,
     `showGlassModalBottomSheet` 360/220 ms, `PublishRoute` 收回继承打开
     150-500 ms, 旧玻璃 Dialog 独立 style; `MiniScaffold.showBottomSheet`
     收到 `glassSheetAnimationStyle` 却仍走 Material 默认缓动
     (`enableDrag:false` 时甚至是原始线性 `Opacity`), 没有玻璃材质化;
     `PageUtils.showVideoBottomSheet` 与 `SavePanel` 又在已弯曲的路由
     animation 上 `Tween.chain(CurveTween(easeInOut))`, 同一段运动被二次
     缓动; `GlassContextMenu` 手机入口走独立两段式 lift+压缩时钟
     380/356 ms 与自定义弹簧, 不是共享 profile.
- **统一规范**: 所有临时弹出的打开共用 `Springs.popupOpen`
  (`400 ms, bounce .24` → ζ `.76`, ω `22.722879`, stiffness
  `516.329239`, damping `34.538776`); 收回共用 `Springs.popupClose`
  (`360 ms, bounce .12` → ζ `.88`, ω `21.804783`, stiffness
  `475.448565`, damping `38.376418`). 玻璃包 `GlassMotion.popupOpenSpring/
  popupCloseSpring/popupOpenDuration/popupCloseDuration` 镜像同一物理描述,
  测试直接断言两端 mass/stiffness/damping 与时长相等. popup 类控件不再按
  尺寸拉伸; 只保留用户"动画速度"倍率 `GlassMotion.durationScale` 同时缩放
  路由时长与物理弹簧. 页面 push/pop 的 300 ms 页面弹簧不在此次统一范围.
- **实际新旧采样 (无单位归一化进度; 旧值为解析弹簧, 新值由真实控制器
  1 ms tick 验证)**:

  | 流逝 ms | 旧路由打开 | 旧包 fast 打开 | 新规范打开 | 旧路由收回余量 | 旧包 fast 收回余量 | 新规范收回余量 |
  | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
  | 40 | .333 | .204 | .257 | .667 | .729 | .771 |
  | 80 | .758 | .537 | .633 | .242 | .369 | .440 |
  | 120 | .978 | .797 | .881 | .022 | .145 | .208 |
  | 160 | 1.037 | .945 | .993 | ≈0 | .042 | .082 |
  | 200 | 1.030 | 1.009 | 1.024 | ≈0 | .005 | .025 |
  | 240 | 1.013 | 1.025 | 1.022 | ≈0 | -.004 | .003 |

  新规范打开是"旧包过快"和"旧路由更过快"之间的同一条曲线, 并在约
  200 ms 给出约 2.4 % 的轻微回弹; 收回更短更阻尼, 240 ms 视觉上已到位.
  `GlassMorphController(fast)` 实际 ticker 在 1 ms 步进下 391 ms 报告
  settled (开/关相同), 打开路由窗口 400 ms 覆盖整个弹簧; 收回路由 360 ms
  结束时只剩约 0.2 % 的不可见尾段, 不再保留旧的 413 ms ticker 尾.
  同 spring 在 morph extent `null`/`80`/`1200`/`2000` 的采样逐点一致;
  `durationScale=2` 时 80 ms 实际流逝等于参考 40 ms 的进度.
- **代码落点**:
  - `springs.dart`: 新增 `popupOpen/popupClose` 与 `MotionCurves`; 旧
    `sheet` 仅保留作 API/旧测试兼容, popup 不再引用.
  - `glass_motion.dart` / `glass_morph_controller.dart`: fast profile 换为
    共享弹簧; 相位内容/回弹时钟 `speedMultiplier` 按自然频率比改为
    `1.33664/1.21138`; fast 容差 `.002/.02`; fast `_sizeStretch=1`.
    `normal`/`slow` 上游档位未改, 本 App 全部 `GlassPopover/GlassMenu/
    GlassDialogMorph/上下文菜单` 调用点都显式 `MorphSpeed.fast` (已逐项
    grep 核对).
  - `glass_bottom_sheet.dart`: `glassSheetAnimationStyle` 与
    `_SheetMaterialize` 统一 400/360 + 对应正反向曲线, 删除旧 220 ms 收回.
  - `glass_dialog.dart`: 旧 `DialogRoute` 玻璃回退 style 改 400/360 与
    popup 曲线; 默认玻璃对话框仍走 `GlassDialogMorphRoute`, 后者改
    400/360. **限制**: Material 的 `DialogRoute` 只读取 `duration` 与曲线,
    忽略 `reverseDuration`; 唯一 `useGlassMorph:false` 调用是 Android
    Geetest 全屏 WebView (不是居中玻璃 platter), 该回退收回仍与打开同窗.
  - `publish_route.dart`: 玻璃开启时打开 400/收回 360, 并给内容套
    `GlassMaterializeTransition(animation: 路由已弯曲动画, scaleFrom:1,
    contentSigma:6)`, 让玻璃通过 shader 可见度通道出现/消退, 不再被祖先
    `Opacity` 在某段 alpha 下压成 flat fallback; 非玻璃子树忽略 scope.
    `reverseTransitionDuration` 只影响玻璃开启路径, glass-off 保持调用者
    原时长与原转场.
  - `mini_scaffold.dart`: `showBottomSheet` 将真正生效的 `AnimationStyle`
    传入 `_StandardBottomSheet`; 样式存在时始终用同一 rise/retract 滑动 +
    `GlassMaterializeTransition`; `enableDrag:false` 也走滑动而非旧透明度.
    保留打开弹簧约 2.4 % 的上冲 (仅把收回越过 0 的极小尾段 clamp 到 0).
    拖动中直接跟 raw 值; 松手不再沿用 Material "按剩余比例缩短线性时长"
    的续播 (那会让半程拖动的控件更快到达), 而是以释放位置为起点、零额外
    初速交给共享物理 spring; 收回用 `animateBackWith` 以正确产生
    dismissed→`onDismissed`; 覆盖 `close()` 防止 scaffold 移除 history
    entry 时把正在跑的收回 spring 换回线性 reverse. 拖过半程的收回同样
    跑 `popupClose`.
  - `glass_context_menu.dart`: 非交互 (App 的点击/长按/右键入口全部如此)
    路由时长改 400/360; 收起 platter 由旧独立 close spring 改共享
    `popupCloseSpring` 并映射到 1→0.20 水滴; 打开新增统一入口: cardRect/
    radii/shadow/platterScale/platterGlassProgress 全部跟 `popupOpenSpring`,
    行/预览仍在 180 ms 内交叉淡换, scrim 110 ms easeOut. 上游
    `isInteractive` 拖动打开保留原两段 lift; 非交互收回的 card 回位/双
    spring 回弹仍是上游加速 choreography (tCloseSec 仍按 480 ms 标度),
    这是同一菜单内部的次级伴随运动, 未冒充已完全归一化.
  - `page_utils.dart` / `save_panel/view.dart`: 去掉二次 `easeInOut`,
    只保留各自几何/淡入. SavePanel 的截图表面仍刻意不玻璃化.
  - `medal_mixin.dart`: 粉丝牌是玻璃页, glass-on 时不再用 ancestor
    `FadeTransition` (会把整个玻璃页压成 flat), 改走 PublishRoute 默认
    滑动+材质化; glass-off 保留原 150 ms fade.
- **液态玻璃覆盖审计与边界**:

  | 类别 | 玻璃覆盖 | 运动结论 |
  | --- | --- | --- |
  | `GlassPopover`/`GlassMenu`/`GlassPopupMenuButton`/`GlassPopoverTrigger` | 是, 同一 premium/settings | 共享 fast 弹簧, 不再按尺寸拉伸 |
  | `showGlassDialog` + `GlassAlertDialog`/`GlassSimpleDialog` | 是, 单 platter morph | 共享 400/360, 内容只栅格化一次未改 |
  | `showGlassModalBottomSheet` | 是, `GlassContainer` + 材质化 | 共享 400/360 |
  | `MiniScaffold` 就地面板 (视频页等) | 是, 本轮补材质化 | 共享 400/360; 拖动释放走物理 spring |
  | `PublishRoute` 发布/回复/发送弹幕/直播发送等 | 是, 内容自身 `GlassAdaptive`/`GlassContainer` 等; 本轮补材质化 | glass-on 共享 400/360; glass-off 原样 |
  | 视频设置等底部面板 (`PageUtils.showVideoBottomSheet`) | 内容已有玻璃 | 去掉二次缓动, 共享 400/360 |
  | 动态更多、发布 FAB/发帖返回、长按上下文菜单 | 是 | 共享 400/360 (上下文菜单次级伴随运动见上) |
  | 旧 `DialogRoute` 回退 (Geetest 全屏 WebView) | 全屏平台 WebView, 非居中玻璃 platter | 打开 400, 收回仍同窗; 记录为已知差异 |
  | `SavePanel` 截图预览/生图保存预览/投币飞币庆祝/直播粉丝 WebView | 刻意非玻璃 (截图表面、透明位图、平台视图) | 不属于玻璃 platter; 仅移除多余二次曲线, 不用统一弹簧宣称覆盖 |
  | SmartDialog toast/loading/notify | 已用 app 玻璃 toast/loading/警告组件 | 短反馈保留包内约 200 ms 淡入淡出, 与可停留的弹出容器语义不同; **未**并入 400/360 |
  | Material `SnackBar` (WebView 外链确认、粉丝牌删除撤销) | 否, 仍 stock Material | 仍 stock 显示/消失; 列为剩余缺口, 未在本轮玻璃化 |
  | 原生 `Tooltip`/表情预览悬浮、文字选择系统工具栏 | 否, 系统/轻量浮标 | 刻意保持轻量/系统行为, 未并入 |
  | 各种 `showDialog`/`showMenu` stock 调用 | 仅 glass-off 回退路径 | 沿用 Material; 非本轮统一范围 |

- **新增回归测试 14 项**:
  - `test/common/motion/popup_motion_test.dart` (6): 物理参数镜像; close
    更短更阻尼且 open 有受控回弹; `GlassMorphController(fast)` 打开/收回
    在 40-360 ms 每采样点与路由 `MotionCurves` 一致 (容差 .006) 且
    extent 80/1200 全同; 小/大 extent 2 ms 采样 progress 相等; 2× 时长
    缩放等价参考半时.
  - `test/common/widgets/popup_shell_motion_test.dart` (4): 真实
    `PublishRoute` 的 400/360、SlideTransition 位置与材质化 progress 同步
    及收回翻转; `showGlassModalBottomSheet` 400/360 + `GlassMaterialize`
    + `GlassContainer`; `showGlassDialog` 实际为
    `GlassDialogMorphRoute` 400/360; 非交互 `showGlassContextMenu` 400/360
    并可点 scrim 收起.
  - `test/common/widgets/mini_scaffold_motion_test.dart` (4): 真实
    `GetMaterialApp` + `MiniScaffold.showBottomSheet` 打开/收回逐时刻与
    规范曲线吻合 (容差 .008) 并挂材质化; `enableDrag:false` 仍滑动; 下拉
    半程松手续开无位置跳变且按从释放点起的规范曲线; 拖过 .5 松手按
    `popupClose` 收回并正常移除. 测试期间发现并修掉两处真实问题:
    Material 续播按剩余时长缩短导致半程释放后过冲 (实测 80 ms 时
    `1.007` vs 期望 `.878`), 以及 `animateWith` 恒报 forward 使收回不触发
    dismissed; 最终分别改物理 spring 起播与 `animateBackWith`, 并在
    `close()` 保住该 spring.
- **离线验证**: 改动源码/测试 `dart format` 后, 12 项 app 文件+测试
  `flutter analyze --no-pub` 无新增 error/warning, 仅 `glass_dialog.dart`
  原有 11 条 info; 玻璃包 3 个改动文件 `dart analyze` 0 issue. 弹出/运动
  相关 10 个测试文件共 **71 passed** (含新增 14 与原有 dialog/morph/
  popover/menu/spring/transition/right-edge 回归). 全量 `flutter test
  --no-pub`: **190 passed / 2 failed**; 两项失败均在未改动的
  `test/utils/accounts/deleted_account_test.dart`, 单独运行同样在
  `GStorage.setting` 未初始化处抛 `LateInitializationError`, 与本次文件
  无关.
- **干净候选 6022**: 从同步后的 `/home/yzhao/pili-motion` 以 profile
  arm64 构建 `candidate_6022.apk` (61,831,269 B, SHA-256
  `4ef2422bb37f5d35c68a6b87b245e9c9f0d1b26918a81ad96724aa00e789b216`);
  `libapp.so` 扫描 `[MT]`/`[RP]`/`[CLIP]`/`motion_diag` 均 0. `adb install
  -r` 后 `versionName=1.1.5-profile`, lastUpdateTime 2026-12-25
    15:15:37, 冷/热启 PID 9427. 设备 CPH2653 1440x3168.
- **候选 6022 真机定向取证**: 先以 `uiautomator dump` 确认具体控件坐标与
  surface 文案再操作, 不盲点. 每个场景用 `screenrecord` 录屏, 用
  imageio_ffmpeg 重采样到 30 fps、180x396 后按相邻帧 RGB 绝对差
  (>3/255) 统计运动区间; 下表是该帧差法测得的"主要运动窗口", 不是
  raster 帧时间, 也不是仅凭静态截图推断. 源录屏平均帧率仅 10.5-34 fps
  (可变), 30 fps 重采样后时间分辨率约 33 ms, 数值为近似.

  | 入口 (实际控件) | 打开主要运动 | 收回主要运动 | 备注 |
  | --- | --- | --- | --- |
  | 动态帖子三点"更多" → `GlassMenu` | 1.10-1.50 s = **0.40 s** | BACK 3.97-4.27 s ≈ **0.30 s** | 6 个玻璃菜单行出现/消失, 底层页面保留 |
  | 动态帖子长按 → `GlassContextMenu` 非交互 | 路线运动 1.63-2.00 s ≈ **0.37 s** | BACK 5.30-5.57 s ≈ **0.27 s** | 1.20-1.60 s 是长按识别前的按压/保持反馈, 不计入路线; 路线打开约 0.4 s 内完成 platter/预览归位 |
  | 动态"更多" → "屏蔽关键词" → `GlassDialogMorph` | 2.80-3.20 s ≈ **0.40 s** | 单独录制取消: 1.13-1.47 s ≈ **0.34 s** | 打开窗口后 3.2-3.53 s 为键盘/聚焦尾动; glass platter 标题/说明/取消/添加均出现, 取消后无残留 |
  | 动态详情底部转发 → `showGlassModalBottomSheet` (RepostPanel) | 1.10-1.47 s ≈ **0.37 s** | 取消 4.37-4.73 s ≈ **0.36 s** | 打开另有 1.5-1.6 s 极小内容尾动; 玻璃底部面板含转发动态/立即转发/取消, 关闭回详情 |
  | 动态页发布 FAB → `PublishRoute` 发布动态 | 路线主段 1.53-1.93 s ≈ **0.40 s** | 返回箭头 4.60-4.93 s ≈ **0.33 s** | 1.13-1.50 s 为 FAB 按压反馈, 1.93-2.03 s 与 4.93-5.00 s 为键盘/内容极小尾动; 发布页完整进入并回动态页 |

  五种代表性的可停留弹出/收回主要运动都落在约 0.37-0.40 s 打开、
  0.27-0.36 s 收回的同一窗口内 (对照旧实现 80 ms 时路由打开 .758、
  包打开 .537、收回余量 .242 vs .369 的显著分裂). 设备证据是功能+
  运动区间验收, 不等价于逐帧 120 Hz 光栅性能测量.
- **测试结束设备状态**: 清理所有弹出层后 `uiautomator dump` 无
  `Dismiss menu/context menu/关闭/取消` 残留, 前台为
  `com.example.piliplus/.icon.Smoked75`, 动态页可见"发布动态"FAB, PID
  9427 存活, versionName/更新时间仍为 6022, logcat 自菜单录屏前清空后
  `E/flutter`/`FATAL EXCEPTION`/`Unhandled Exception`/`ANR in
  com.example.piliplus` 均 0. 手机停留干净候选 6022.
- **未完成/诚实边界**:
  - 真机本轮只录到 `GlassMenu`、`GlassContextMenu`、`GlassDialogMorph`、
    `showGlassModalBottomSheet`、`PublishRoute`. `GlassPopover` 直接触发、
    各回复/弹幕/直播发送的 `PublishRoute` 子类、`MiniScaffold` 拖动与
    视频页就地底部面板由共享控制器采样/widget 测试覆盖, 未逐入口上机
    录屏; 不能写成所有 131+ 对话框/35+ 面板调用点都逐个真机验证.
  - `GlassContextMenu` 非交互收回的 card 回位与 catch recoil 仍是上游
    加速 choreography; 旧 `DialogRoute` Geetest 回退收回同窗; SnackBar/
    Tooltip/SmartDialog 短反馈未并入统一弹簧. 这些均已列明, 不宣称"所有
    浮层都已是玻璃且同一时长".
  - 本轮未做 raster/UI 帧时间 A/B、刷新率或功耗回归, 不引用旧 §24/§25
    的帧时间当作 6022 的性能结果; 新增材质化与收回弹簧末段是否引入新的
    重帧未测量. 后续仍应长时使用观察此前灰屏/闪退链.

## 27. 液态玻璃弹窗透明/裁切回归与滑杆点击修复 (2026-12-25)

> 注: 本节记录 6024 的阶段性修复. 其中当时保留的 `motionFusion` 运动融合路径随后因弹窗动画边缘暗色描边回归在 §28 被整体撤回; 当前回归守卫、最终候选与真机状态以 §28 为准.

- **用户反馈与对 §26 验证的纠正**: 用户连续报告"为什么玻璃这么透明?""弹出的窗口用液态玻璃完全无法调整, 而且弹出的是虚化的窗口, 对某些窗口有裁切""你的修复甚至让液态玻璃消失了". §26 以及 §24/§25 的真机验收只量了运动窗口、语义节点和资源数值, 没有检查静止画面里玻璃面是否真正覆盖内容, 也没有用普通点击去调值; 因此把"弹出正常/有玻璃"写成已通过是不充分的, 漏掉了这次真实回归. 本节以静止截图像素、旧候选 A/B 和真实触摸为准重新取证.
- **真机复现 (候选 6022, 设置 → 液态玻璃: 透明度 100%, 雾面 90%, 折射 100%, 动画 1.5×)**: 语义树显示 `玻璃透明度` 弹窗标题 y784-880、滑杆 904-1064、取消/确定 1080-1272; 但截图中只有顶部约 y695-935 是均匀磨砂 (x500-700 处均值 249, 标准差约 0), 从 y1040 起下半截直接透出底下的"折射强度"行文字. 在无自身控件的左侧 x100-780 区域, 基准与弹窗画面 y1040-1220 的相关系数约 0.62-0.79, 拟合斜率约 0.50-0.60 (玻璃面下应只剩极弱模糊底影). `雾面程度` 弹窗更明显: 玻璃只到 y≈1320, y1340-1500 透出底行, 相关系数 0.64-0.79、斜率 0.49-0.59, 而取消/确定文字正压在这片透明区上, 所以看起来像"虚化窗口/被裁切/玻璃消失". 玻璃透明度再调高也无济于事, 因为下半截根本没有玻璃面.
- **候选 A/B 与根因**: 安装 6009 (`candidate_6009.apk`, 12-23, 在 e744e738e 之前): 同一透明度弹窗 x≈70-1370, y≈695-1340 整块圆角磨砂连续覆盖, 按钮行 y1150-1190 仍在均匀灰 249 之上, 底行透出斜率 ≤0.05, 为正常对照. 安装 6021 (`candidate_6021.apk`, 含 e744+fdd32a6db, 不含 4bc53c333): 故障与 6022 逐项一致, 说明**不是 §26 的新弹簧/新容差或 4bc53c333 引入**. `git log` 显示 6009 与 6020 之间唯一代码提交是 e744e738e; 它新增了 `_cachedShaderFilter`, `_cachedFusionSource`, `_cachedFusedFrost`, 让 `RenderLiquidGlassLayer._shaderFilter()` 首次创建后跨帧复用, 并让 `_fusedFrostFilter` 复用 compose. 根因是 `renderShader` 由外层 `ShaderBuilder` 持有, pass rect/形状 bounds/染色/霜化等 uniform 在每帧被原地重写, 而引擎在创建 `ImageFilter.shader` 时已快照这些 uniform. 弹窗 morph 的首帧是贴近触发控件的初始小 platter, 缓存滤镜就把折射/玻璃可见范围永久冻结在顶部那条小区域; 动画结束回到非融合路径仍用同一个缓存滤镜, 所以静止截图也只在上半条有玻璃. 这属于原生滤镜快照语义误判, 不是颜色、霜化强度或弹簧参数问题.
- **修复 (候选 6023 → 6024, 融合路径随后在 §28 撤回)**: `liquid_glass_layer.dart` 不再缓存 `ImageFilter.shader` 与 fused compose, `_shaderFilter()` 每次 paint 新建, `_fusedFrostFilter()` 每次以新 shader filter 与当前 frost 组合; 当时保留了无可变 uniform 的 Gaussian blur/frost 缓存及 `motionFusion` 的单次 backdrop 读取路径. 6024 的验收只检查了静止覆盖与点击, 未检查动画边缘; 该融合路径随后因 §28 的暗边回归被整体移除. e744 的返回整页重绘、右缘镜像跟手和资源释放测试均保留. 注意: e744 的"原生 shader filter 长期复用"优化被撤回, 因为其快照语义会破坏动态玻璃几何; 长时间资源稳定性需以不牺牲正确性的其他方式再验证, 不沿用 §24 关于滤镜复用的结论.
- **滑杆"无法调整"的第二层原因**: 玻璃恢复后按住拖动其实生效 (6023 透明度从 100% 拖到 50% 预览, 取消后回到 100%), 但用普通点击轨道完全无变化 (6023 在 y984 点 x600 仍是 100%). `third_party/liquid_glass_widgets/lib/widgets/interactive/glass_slider.dart` 的 `RawGestureDetector` 只注册了 `HorizontalDragGestureRecognizer`, 没有 tap recognizer: 点击只触发按下放大, 松手即取消, 从不调用 `onChanged`; Material 回退 `Slider` 则支持点哪调哪. 修复为同一 detector 注册 `TapGestureRecognizer`, `_handleTapUp` 用与拖动相同的 thumb 居中坐标映射、RTL、divisions 吸附与触感反馈, 再经 `_adjustTo` 依次上报 start/change/end. 拖动识别器仍保留, 两者在 gesture arena 互斥.
- **候选 6024 真机终验 (6024 = 6023 + tap 修复; `candidate_6024.apk`, 61,831,333 B, SHA-256 `D8DA25E32BD0057199261F2943A25DECE9DA0FF868AD1F7F5DCFABF9D298C039`, versionName 1.1.5-profile, lastUpdateTime 2026-12-25 17:07:30)**:
  - 透明度弹窗 100%: 整面玻璃从 y≈700 到≈1340 连续, y1060-1300 均值 242-251、标准差 1-7, 底行仅极弱模糊透出 (斜率 0.009-0.050); 与 6009 正常对照一致.
  - 真实点击: 6024 在透明度滑杆 y984 点 x600 → 标题从 100% 变 55%, 活动轨道右端从约 x436 (50%) 延伸到 x508, 下半弹窗仍为完整磨砂面; 点取消后设置回到 100%. 点雾面滑杆 x700 → 90% 变 50%, 点确定后设置页显示已持久化 50%; 重新打开点 x1112 → 90%, 点确定后恢复原值 90%; 透明度保持 100%. 原始用户设置未留下改动.
  - 其他弹层抽查 (同一修复在共享渲染层): `GlassMenu` 动态"更多"六行菜单 (项 bounds y464-1560) 整块 x≈400-1390 均为磨砂底, y500-1600 左侧底图透出斜率约 0.01, 最后一行"举报"仍在玻璃内; `GlassDialogMorph` 屏蔽关键词输入弹层从标题 y≈1400、说明 y≈1520、输入框 y≈1612-1780 到按钮 y≈1880-1920 的 x260-1140 区域, 亮度中位数始终 236-244, 按钮文字下仍有均匀亮底, 无下半截裁切. 仅对上述代表性入口取证, 未逐一上机重拍 131+ 对话框/35+ 面板.
- **回归守卫**:
  - 新增 `test/common/widgets/glass_slider_tap_test.dart` (4): 点轨道中点按 divisions/范围定位到目标值并上报 start/change/end; 两端 clamp; 雾面 0..1/20 档吸附; 加 tap 后水平拖动仍生效.
  - 新增 `test/common/motion/glass_shader_filter_contract_test.dart` (原始 1 项, §28 扩展为 3 项): `flutter_tester` 不执行 Impeller 原生 shader image filter, widget golden 无法观察 uniform 快照, 故以源码契约守卫 `RenderLiquidGlassLayer` 不得出现 `_cachedShaderFilter`/`_cachedFusedFrost`, 且 `_shaderFilter()` 必须每次调用 `createShaderImageFilter`; e744 版本的缓存守卫会失败. §28 撤回融合路径后, 该守卫改为同时约束不存在 `_fusedFrostFilter`/`motionFusion`/`fusedFrostShader` 等残留, 霜化与折射保持独立裁剪 pass, 弹窗运动与静止全程使用 `rampedSettings`.
  - `dart analyze` 对修改的玻璃包两文件及两个新测试 0 issue; 8 个相关测试文件共 29 passed; 全量 `flutter test --no-pub`: **195 passed / 2 failed**, 两项失败仍是未改动的 `deleted_account_test.dart` 的既有 `GStorage.setting` 未初始化 (与 §26 相同), 其余全部通过.

## 28. 弹窗动画边缘暗色描边回归与撤回运动融合路径 (2026-12-25)

- **用户反馈**: 用户报告"弹出窗口边缘的异常绘制", 要求修复. 这是 §27 只检查静止覆盖时漏掉的动态边缘回归; 静止截图与普通弹层停留画面看不出异常, 必须逐帧解码动画才能定位.
- **真机高帧率 A/B 取证 (同一设备 CPH2653 1440x3168, 设置 → 液态玻璃, 透明度 100% / 雾面 90% / 折射 100% / 动画 1.5×; 点击透明度行 y848 打开, 1.5 s 后 BACK 收回)**: `screenrecord --bit-rate 24000000`, 用 `imageio_ffmpeg` 逐帧解码. 在最终弹窗边缘位置取固定采样带: 顶 x500-940/y690-715、底 x500-940/y1275-1315、左 x50-110/y850-1050、右 x1330-1390/y850-1050, 对每帧每带取最小亮度, 并统计带内亮度 <120 的像素数.
  - **候选 6024 (含运动融合)**: `rec_6024_op_motion.mp4`, 15.67 fps, 102 帧. 静止帧 f18-35/f34-35 正常: 顶最小值 228-229、底 222、左右 182, 带内无暗像素. 但**打开 f11 t≈0.70 s 顶最小值 65 (441 个暗像素); f14-f17 t≈0.89-1.08 s 顶/底/左/右最小值 40-48/41-48/40-42/40**, 每帧顶底各有 441 个暗像素、两侧各 86 个; **收回 f36 t≈2.30 s 顶/底/左/右最小值 39/39/38/40** (顶底各 441、两侧各 201 个暗像素), f37 t≈2.36 s 为 53/104/44/49. f18 起与 f38 后恢复浅色正常边缘. 即一圈近黑色细描边只在 morph 动画期间出现, 静止即消失; 此前的静态截图检查无法发现.
  - **根因 (e744e738e 引入的运动融合路径)**: `GlassPopover` 在 `isPremium && _morphController.isAnimating` 时设置 `motionFusion=true`, 并把 `rampedSettings.copyWith(frostOpacity: 1.0)` 作为 `renderedSettings` 传给 `AdaptiveLiquidGlassLayer` 与 `GlassContainer`. 引擎 `forceFullFrostCloud` 因此为真, Pass 1b 不再挂载被形状裁剪的独立 frost `BackdropFilterLayer`, 而是把 `ImageFilter.compose(outer: _shaderFilter(), inner: frostFilter)` 直接装到 shader pass 的 `BackdropFilterLayer` 上; 这个未按形状裁剪的合成滤镜在运动缩放/形变时把边界抗锯齿外像素也纳入霜化+着色, 产生暗/半透明边缘. 同时动画/静止之间还切换了 full-cloud 与 ghost-row 光学路径, 存在落稳跳变风险. 这是 Impeller 原生滤镜合成行为, `flutter_tester` 不执行原生 shader image filter, 所以离线 widget 测试与静止截图都看不见.
  - **候选 6025 (先禁用融合) 对照**: 仅移除 `GlassPopover` 对 `motionFusion` 的使用, 恢复全程 `rampedSettings`; 同一设备同参数重录 `rec_6025_op_motion.mp4` (24.4 fps, 167 帧), 打开与收回边缘最小值均为 181-255, 无 40-50 量级暗边. 6024→6025 只改这一路径, 因此可把暗边归因于运动融合而非弹簧、霜面强度或设备编码噪声.
- **最终修复 (整体撤回融合路径, 避免保留死代码/潜在误用)**: 不仅让 `GlassPopover` 不再传入标志, 还删除全部融合实现:
  - `liquid_glass_layer.dart`: 删除 `LiquidGlassLayer`/`_TouchSpecularBridge`/`_RawShapes`/`RenderLiquidGlassLayer` 的 `motionFusion` 参数与字段, `_motionFusion`、`forceFullFrostCloud` 覆写、`_fusedFrostFilter`、`fusedFrostShader` 局部变量及 `canFuseFrostIntoShader` 分支. Pass 1b 恢复为始终挂载独立 `frostLayer` 并经 `pushClipPath` 按形状裁剪的原有实现; Pass 2 的 shader filter 固定为 `..filter = _shaderFilter()`. 保留 §27 的正确性修复: `_shaderFilter()` 每次 paint 新建, 不缓存带可变 uniform 的 shader filter; 仅缓存无 uniform 的 Gaussian blur/frost/weight 滤镜.
  - `liquid_glass_render_object.dart`: 删除 `forceFullFrostCloud` 默认 getter 与 `_resolveFrostOpacity()` 中的强制 1.0 分支, 恢复按 `effectiveFrostOpacity` 与 `effectiveFrost` 解析的原有公式.
  - `adaptive_liquid_glass_layer.dart`: 删除 `motionFusion` 参数、文档与向 `LiquidGlassLayer` 的透传; `glass_popover_internal.dart`: 删除 `motionFusion`/`renderedSettings`, 三处统一使用 `rampedSettings`.
- **最终候选 6026 真机复验 (`candidate_6026.apk`, 61,830,653 B, SHA-256 `E14E54D3F78A3BD64CAF5B470AD49BC0510F5579EE9536E07C9E6A7867719D89`, versionCode 6026, versionName 1.1.5-profile, lastUpdateTime 2026-12-25 18:19:18, PID 24648)**: 同一透明度弹窗开合重录 `rec_6026_op_motion.mp4`, 15.12 fps, 106 帧. 逐帧同带测量: **全 106 帧四带最小值分别为顶 227.0 / 底 221.0 / 左 175.0 / 右 173.7, 任一帧四带内亮度 <120 的像素数均为 0**; 打开动画 f15-f17 (t≈0.99-1.12 s) 顶 230 / 底 222 / 左 181-182 / 右 179-183, 收回动画 f36-f37 (t≈2.38-2.45 s) 顶 227-231 / 底 223-227 / 左 175-182 / 右 179, 静止 f18-f35 同值稳定, 原 40-53 的暗描边不再出现. 录后 `uiautomator dump` 确认弹窗已关闭、前台仍在液态玻璃设置页: 玻璃透明度当前 100%、雾面程度当前 90%、折射强度当前 100%、动画速度 1.5× (默认), 原始设置未改动; 截图 `r6026_final_settings.png`, PID 存活, `logcat -d -t 4000` 中 `E/flutter`/`FATAL EXCEPTION`/`Unhandled Exception`/`ANR in com.example.piliplus` 命中 0. 手机停留干净候选 6026.
- **资源压力旁证 (§27 期间在候选 6024 上完成, 不是最终 6026 数字)**: 用 `stress_filters.py` 连续 60 次开合交替操作透明度/雾面弹窗, PID 13520 存活. Native Heap 基线 67,423 KB → 第 5 次 76,756 KB → 第 60 次约 75-78 MB 区间 → 停止并等待 8 s 后 64,047 KB; Dalvik 7,198 → 稳态约 9,600 → 7,162 KB; EGL mtrack 恒为 54,948 KB, GL mtrack 恒为 576 KB, Graphics 约 61,500-61,700 KB; Total PSS 348,909 → 第 60 次 316,147 → 8 s 后 300,400 KB. 这轮短时压力未见单调增长, 但只覆盖约 60 次开合与短时稳态, **不足以证明长时挂机/长时灰屏闪退已消失**, 也不把 6024 诊断结果冒充最终 6026 的长时结论.
- **回归守卫与离线验证**:
  - `test/common/motion/glass_shader_filter_contract_test.dart` 扩为 3 项: (1) 不得出现 `_cachedShaderFilter`/`_cachedFusedFrost`, `_shaderFilter()` 必须每次调用 `createShaderImageFilter`; (2) 渲染层不得残留 `_fusedFrostFilter`/`fusedFrostShader`/`canFuseFrostIntoShader`/`motionFusion`/`forceFullFrostCloud`, 且 shader pass 必须是 `..filter = _shaderFilter()`; (3) `GlassPopover` 源码不得出现 `motionFusion`/`renderedSettings`/`copyWith(frostOpacity: 1.0)`, 必须向层与内容传入 `settings: rampedSettings` / `effectiveSettings: rampedSettings`. 原生暗边本身无法在 `flutter_tester` 复现, 因此以源码契约 + 真机逐帧录屏共同守卫. `test/common/widgets/glass_slider_tap_test.dart` 4 项保持通过.
  - `dart format` 后 `flutter analyze --no-pub` 对本次改动的玻璃包 5 个文件与两个测试共 7 项 **No issues found**; 两个定向测试文件 **7 passed**; 全量 `flutter test --no-pub`: **197 passed / 2 failed**, 两项失败仍为未改动的 `deleted_account_test.dart` 既有 `GStorage.setting` 未初始化, 其余全部通过. Profile 构建 6026 成功; 最终真机验证见上.
- **撤回代价与边界**: 放弃"运动中将霜化与折射融合成单次 shader backdrop 读取"的设想, 回到独立裁剪霜化 + shader 两 pass; 该设想的单次读取收益未在最终 6026 上做 raster/UI 帧时间 A/B, 不宣称本轮更快, 也不沿用 §24/§27 中基于融合路径的性能数字. 由于动画/静止不再切换光学路径, 霜面 50% 时理论上也不会再有落地光学跳变, 但本轮只在用户原始雾面 90% 配置录了开合, 未单独在 50% 重录落稳. 真机边缘 A/B 只覆盖设置页 `GlassPopover` 透明度弹窗这一复现入口; 共享渲染层已移除融合, 其他弹层不是本轮逐项重拍范围.

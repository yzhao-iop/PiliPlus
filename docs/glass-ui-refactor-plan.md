# 液态玻璃 UI 全量扫描与重构方案

本文记录对全应用 UI 的一次完整扫描结果, 以及据此确定的液态玻璃重构方案.

状态: 扫描完成, 待执行.

## 1. 扫描方法

三遍检查, 全部基于代码事实而非目测:

1. 页面壳: 统计 `SimpleScaffold` 与裸 `Scaffold` 的分布.
2. 设置结构: 对照主设置页 `CommonSetting` 的分组模式, 逐个阅读二级页面.
3. 控件: 精确统计 Material 控件与玻璃控件的使用次数, 并列出位置.

弹层 (对话框 / 菜单 / 底部弹窗) 已在上一轮完成, 本文只记录剩余缺口.

## 2. 结论

设置主页面已经统一: 行放在一张实心卡片上, 开关是浮起的玻璃透镜. 但二级页面没有继承这个模式, 行直接铺在背景渐变上; 控件层则几乎没有玻璃实现. 弹层本身已经是玻璃的, 缺的是选择类设置的展开动画一致性.

### 2.1 页面壳

| 位置 | 壳 | 问题 |
| --- | --- | --- |
| 94 处页面 | `SimpleScaffold` | 无 |
| `setting/pages/logs.dart` | 裸 `Scaffold` | 设置路径上唯一的例外, 没有环境背景 |
| `dynamics/view.dart`, `fans_medal/view.dart`, `webview/view.dart` | 裸 `Scaffold` | 内容页, 不在设置路径上 |

### 2.2 设置二级页面

| 页面 | 行结构 | 控件 | 与主页面的差异 |
| --- | --- | --- | --- |
| `bar_set.dart` | `ReorderableListView` | `CheckboxListTile` | 无卡片分组, 勾选是 Material |
| `color_select.dart` | `ListView` + `Card` | `ListTile`, `Checkbox` | 卡片样式与主页面不同 |
| `display_mode.dart` | `RadioGroup` + `ListView` | `RadioListTile` | 无分组, 单选是 Material |
| `font_setting.dart` | `ListView` | `ListTile`, 2 个 `Slider` | 无分组, 滑块是 Material |
| `fullscreen_sc.dart` | `Column` | `Switch` 在 AppBar, 2 个 `Slider` | 开关与滑块都是 Material |
| `play_speed_set.dart` | `ListView` | `ListTile`, `GlassAlertDialog` | 无分组 |
| `logs.dart` | 裸 `Scaffold` + `Card` | `SnackBar` | 壳, 卡片, 反馈都不一致 |

### 2.3 控件计数

| 控件 | 总数 | 玻璃 | 说明 |
| --- | --- | --- | --- |
| `Slider` | 33 | 0 | 21 处在播放器 (不做), 12 处在范围内 |
| `Checkbox` | 7 | 0 | 设置, 收藏夹, 分组, 登录 |
| `Radio(ListTile / Group)` | 21 | 0 | 设置, 举报对话框, 账号切换 |
| `Switch` | 17 | 14 | 14 处已走 `GlassToggleSwitch`; 3 处 Material, 其中 1 处是回退实现 |
| `CircularProgressIndicator` | 4 | 0 | 加载态 |
| `SnackBar` | 7 | 0 | 反馈 |
| Toast | 全部 | 0 | `SmartDialog` 默认样式 |

范围内的 12 处 `Slider`:

- `setting/widgets/slider_dialog.dart` (1), `dual_slider_dialog.dart` (2): 会随第 4 步改成弹层, 不重复改
- `setting/pages/font_setting.dart` (2), `fullscreen_sc.dart` (2)
- `setting/models/style_settings.dart` (1), `extra_settings.dart` (1)
- `setting/slide_color_picker.dart` (1)
- `pages/audio/view.dart` (1), `pages/common/dyn/common_dyn_page.dart` (1)

### 2.4 已完成, 不动

- 对话框从触点展开的入场动画 (320 ms)
- 7 处上下文菜单玻璃化
- `PopupListTile` 的选择菜单已经使用 `GlassMenu` (`MorphSpeed.fast`)
- 底部弹窗, 搜索框, 按钮, FAB, 标签栏

## 3. 重构方案

四个提交, 按依赖顺序.

### 3.1 提交一: 控件层

新建 `lib/common/widgets/glass_controls.dart`, 四个 wrapper, 全部沿用 `glass_switch.dart` 的写法: 玻璃关闭时回退 Material 原件.

| Wrapper | 基于 | 用途 |
| --- | --- | --- |
| `GlassSliderControl` | 包 `GlassSlider` | 页面内滑块, 统一 divisions / label / 拇指尺寸 |
| `GlassCheckMark` | `GlassSurface` + 勾选图标 | 方形勾选, 圆角取 `GlassRadii.chip` |
| `GlassRadioMark` | `GlassSurface` + 圆点 | 圆形单选, 圆角取 `GlassRadii.capsule` |
| `GlassProgress` | 包 `GlassProgressIndicator.circular` | 加载态 |

所有 wrapper 在 `GlassEffect.revision` 上重建, 以跟随透明度滑杆.

### 3.2 提交二: 二级页面结构

把 `CommonSetting` 的分组模式提取为 `SettingsGroup` (实心 `GlassContainer.card` + `Column`), 二级页面接入:

- `bar_set`, `color_select`, `display_mode`, `font_setting`, `play_speed_set`: 行包进 `SettingsGroup`
- `fullscreen_sc`: 预览区保持独立卡片, 设置行分组
- `logs.dart`: 裸 `Scaffold` 换 `SimpleScaffold`, `Card` 换 `SettingsGroup`, `SnackBar` 换 toast

这一步不引入任何新控件, 只统一结构, 风险最低而观感提升最大.

### 3.3 提交三: 控件替换

- 9 处页面内 `Slider` 换 `GlassSliderControl`; 3 处对话框内的留给提交四
- 7 处 `Checkbox` 换 `GlassCheckMark`, 包含收藏夹, 分组, 登录等非设置页 (同一个 wrapper)
- `display_mode` 保留列表形态, 换 `GlassRadioMark`; 举报对话框内的单选同样替换, 账号切换列表属于登录页, 本轮不动
- `video_settings.dart` 与 `fullscreen_sc.dart` 的 `Switch` 换 `GlassToggleSwitch`
- 4 处 `CircularProgressIndicator` 换 `GlassProgress`

### 3.4 提交四: 选择类设置的展开动画

沿用上一轮方案的分层, 并补上两处临时单选对话框:

| 层 | 组件 | 数量 | 方案 |
| --- | --- | --- | --- |
| A | `SelectDialog` / `CdnSelectDialog` | 16 / 2 | 改为从所点行展开的 `GlassMenu`; 播放器内的 1 处保留对话框 |
| A | 应用图标, 默认收藏夹等临时单选对话框 | 2 | 同上; 图标行用 `GlassMenuItem.icon` 承载 44 px 预览图 |
| B | `SliderDialog` / `DualSliderDialog` | 9 / 1 | 改为 `GlassPopover`, 滑块在弹层内调完即生效 |
| C | `MultiSelectDialog` / `OrderedMultiSelectDialog` | 2 / 5 | 改为 `GlassPopover`, 多选不关闭 |
| 保留 | 文本输入, 确认, 颜色选择 | - | 仍是对话框 |

A 层的落地方式: `NormalModel` 增加可选的菜单项构造, 由 `normal_item.dart` 统一处理, 调用方不改.

## 4. 设计规范

- 半径唯一来源 `GlassRadii`; 实心分组卡沿用主页面当前的 26 px, 保证二级页面与主页面观感一致
- 菜单与弹层 `MorphSpeed.fast`, 对话框入场 320 ms
- 每个 wrapper 在玻璃关闭时必须回退 Material 原件
- 新表面必须跟随透明度滑杆: 在 `GlassEffect.revision` 上重建, 不预解析 optics
- 播放器控件, 内容卡片, AppBar 不加玻璃

## 5. 不做的事

- 播放器的 21 处 `Slider`
- 内容卡片 (视频卡片) 玻璃化: 与封面冲突, 且每张卡一个 shader 成本过高
- 文本输入对话框
- AppBar 全面加 backing: 设置页背景是均匀渐变, 没有内容从下方穿过, 不需要
- 全局 toast 样式: `SmartDialog` 的 toast 是全局配置, 生命周期与玻璃弹层不同, 本轮不动

## 6. 顺序与验证

每个提交: CI 构建, 安装, 目视检查 (主设置页, 二级页面, 暗色), 再进入下一个. 全部完成后再合并一版.

# 液态玻璃 UI 全量扫描与重构方案

本文记录对全应用 UI 的一次完整扫描结果, 以及据此确定的液态玻璃重构方案.

状态: 已完成. 四个提交均已合入, 落地时用 `PopupModel` 与 `GlassPopover` 覆盖了
A 层, 未新增 `showGlassSelectMenu`; 仍在使用中的 Material 对话框只剩玻璃关闭时的
回退, 以及 3.4 节列明的保留项.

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
| `setting/pages/logs.dart` | 裸 `Scaffold`, 外包 `GlassPageBackground` | 背景已对, 卡片与反馈没有跟随 |
| `dynamics/view.dart`, `fans_medal/view.dart`, `webview/view.dart` | 裸 `Scaffold` | 内容页, 不在设置路径上 |

### 2.2 设置二级页面

| 页面 | 行结构 | 控件 | 处理 |
| --- | --- | --- | --- |
| `bar_set.dart` | `ReorderableListView` | `CheckboxListTile` | 保持列表形态 (拖拽排序), 只换勾选 |
| `color_select.dart` | `ListView` + 调色板 + 预览 | `ListTile`, `Checkbox` | 前三行分组, 调色板与预览保持 |
| `display_mode.dart` | `RadioGroup` + `ListView` | `RadioListTile` | 整页分组, 换单选 |
| `font_setting.dart` | 预览 + 字体列表 + 2 个 `Slider` | `ListTile`, `Slider` | 双栏编辑器, 不分组, 只换滑块 |
| `fullscreen_sc.dart` | 实时预览 + 覆盖控件 | `Switch`, 2 个 `Slider` | 预览即背景, 不分组, 只换控件 |
| `play_speed_set.dart` | `ListView` | `ListTile`, `GlassAlertDialog` | 顶部三行分组 |
| `logs.dart` | 裸 `Scaffold` + `Card` | `SnackBar` | `Card` 换 `SettingsGroup`, 反馈换 toast |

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

把 `CommonSetting` 的分组模式提取为 `SettingsGroup` (实心 `GlassContainer.card` + `Column`), 并配 `settingsGroupInset` / `settingsGroupPadding` 两个尺寸助手. 二级页面按各自结构接入:

- `display_mode`: 整页单选列表包进 `SettingsGroup`
- `play_speed_set`: 顶部三行 (默认倍速, 动态长按倍速, 默认长按倍速) 分组
- `color_select`: 前三行 (主题模式, 调色板风格, 动态取色) 分组, 调色板与预览保持
- `logs.dart`: `_card` 的 `Card` 换成 `SettingsGroup`, 玻璃关闭时回退原 `Card`; `SnackBar` 换 toast

`bar_set` (拖拽排序), `font_setting` (双栏编辑器), `fullscreen_sc` (实时预览) 保持现有结构: 强行套卡片会和布局冲突, 控件替换放在提交三.

这一步不引入任何新控件, 只统一结构, 风险最低而观感提升最大.

### 3.3 提交三: 控件替换

- 9 处页面内 `Slider` 换 `GlassSliderControl`, 其中颜色选择器的辅助方法一处同时支撑 3 条 RGB 滑杆; 3 处对话框内的留给提交四
- `common_dyn_page.dart` 的紧凑滑杆只有 32 高, 换成 44 高的玻璃滑杆会撑破浮动条, 本轮跳过
- 7 处 `Checkbox` 换 `GlassCheckMark`, 包含收藏夹, 分组, 登录等非设置页; `bar_set` 的 `CheckboxListTile` 同步换成 `ListTile` + `GlassCheckMark`
- `display_mode` 保留列表形态, 换 `GlassRadioMark`; `radio_widget` 内部的 `Radio` 一并替换, 因此举报对话框与登录页的账号切换列表同步生效
- `video_settings.dart` 的 `Switch` 是带锁的只读指示, 换成 `onChanged: null` 的 `GlassToggleSwitch` 并补一个锁图标; `fullscreen_sc.dart` 的 `Switch` 换 `GlassToggleSwitch`
- 勋章展示设置的两处 `SwitchListTile` 换成 `ListTile` + `GlassToggleSwitch`
- 4 处 `CircularProgressIndicator` 换 `GlassProgress`

### 3.4 提交四: 选择类设置的展开动画

沿用上一轮方案的分层, 并补上两处临时单选对话框:

| 层 | 组件 | 数量 | 方案 |
| --- | --- | --- | --- |
| A | `SelectDialog` / `CdnSelectDialog` | 16 / 2 | 改为从所点行展开的玻璃菜单; 播放器内的 1 处与 CDN 测速保留对话框 |
| A | 应用图标, 默认收藏夹等临时单选对话框 | 2 | 同上; 图标行用 `GlassMenuItem.icon` 承载 44 px 预览图 |
| B | `SliderDialog` / `DualSliderDialog` | 9 / 1 | 改为 `GlassPopover`, 滑块在弹层内调完即生效 |
| C | `MultiSelectDialog` / `OrderedMultiSelectDialog` | 2 / 5 | 改为 `GlassPopover`, 多选不关闭 |
| 保留 | 文本输入, 确认, 颜色选择 | - | 仍是对话框 |

A 层的落地方式: 新增 `showGlassSelectMenu`, 签名与 `SelectDialog` 对齐 (返回所选值), 玻璃开启时走 `showAppContextMenu` 并从调用方的行 context 取锚点矩形, 关闭时原样回退 `SelectDialog`. 调用方只换函数名, 值仍从 Future 返回. 推荐来源选择因为副标题是随测速更新的 Widget, 而菜单行副标题只接受字符串, 保留对话框.

## 4. 设计规范

- 半径唯一来源 `GlassRadii`; 实心分组卡沿用主页面当前的 26 px, 保证二级页面与主页面观感一致
- 菜单与弹层 `MorphSpeed.fast`, 对话框入场 320 ms
- 每个 wrapper 在玻璃关闭时必须回退 Material 原件
- 新表面必须跟随透明度滑杆: 在 `GlassEffect.revision` 上重建, 不预解析 optics
- 播放器控件, 内容卡片, AppBar 不加玻璃; 例外是「听视频」页, 它背后没有视频画面, 进度条, 时间与传输键合并为一块玻璃底板

## 5. 不做的事

- 播放器的 21 处 `Slider`
- 内容卡片 (视频卡片) 玻璃化: 与封面冲突, 且每张卡一个 shader 成本过高
- 文本输入对话框
- AppBar 全面加 backing: 设置页背景是均匀渐变, 没有内容从下方穿过, 不需要
- 全局 toast 样式: `SmartDialog` 的 toast 是全局配置, 生命周期与玻璃弹层不同, 本轮不动

## 6. 顺序与验证

每个提交: CI 构建, 安装, 目视检查 (主设置页, 二级页面, 暗色), 再进入下一个. 全部完成后再合并一版.

本版合并自 1.1.4 以来的全部改进: SponsorBlock 改用官方服务器接口并支持分段特性; Rust 网络内核设为 Android 默认, 新增 CDN 故障切换与直播线路测速, 直播卡顿恢复与自动清晰度; 新增统一动效层, 微信风格水滴底栏与 Android 预测性返回; 液态玻璃全面切换 premium 质感, 重做弹出窗口折射并提供玻璃透明度, 雾面程度与折射强度三个独立滑杆; 同时修复 B 站短链站内跳转与菜单, 弹层的返回键处理.

## SponsorBlock

- 默认使用官方服务器 `https://bsb.prts.cc` 并以原社区节点作为后备, 自动迁移已保存的旧主服务器, 按服务器探测 API 风格 (官方 `skipSegments`/`userInfo` 与 `userID`, 社区 `segments`/`contributionStats` 与 `token`) (b71ed9212)
- 支持官方分段的 `actionType` 字段, 无账号插件请求头, 官方投票/查看/提交/移植请求体, 纯文本 ready 响应与用户信息读取 (b71ed9212)
- 新增 4 个 AIGC 整片分类 (语音/文案/画面/综合) 并保持已保存分类设置与颜色按索引兼容, 提交面板中整片分类时间归零 (b71ed9212)
- 新增 "静音片段" 开关 `Pref.blockMute`, 对 `mute`/`jumpscare` 片段实际静音并恢复播放器音量, 支持手动添加静音项与提示, 跳过逻辑排除 `full`/`poi` (b71ed9212)

## 网络与播放稳定性

- Android 默认开启 Rust 网络内核 (`Pref.enableRustNet` 与设置开关), `RustHttpAdapter` 在桥接初始化失败时自动回退到旧 Dio 适配器 (ffc2ab06f)
- `CdnSelector` 按网络签名持久化测速排名, 新增按排名选择下一个未失败主机的 `failover()`, 修复 256 KiB 探测流完成与取消的竞争 (ffc2ab06f)
- `PlPlayerController` 新增卡顿与直播意外暂停看门狗, 视频页在自动模式下切换 CDN 时保留播放进度 `playedTime` (ffc2ab06f)
- 直播新增 `LiveLineSelector` 并发 range 测速与缓存排名, 自动选择最快线路, 卡顿换线, 手动切换线路与面板内强制重测 (ffc2ab06f)
- 直播恢复新增网络变化防抖重载, 弹幕 WebSocket 断线重连与退避重试, 以及默认开启的直播自动清晰度 (90 s 内两次卡顿降档, 连续 3 min 稳定后尝试升回, 含冷却保护) (ffc2ab06f)
- 直播弹幕屏蔽统一共享房间屏蔽关键词与用户, 聊天用户名菜单新增加入本地/账号黑名单与屏蔽本直播间用户, 新增或删除规则立即裁剪已有弹幕 (ffc2ab06f)
- 修复 B 站短链站内跳转: `b23.tv/<id>` 探测不再追加斜杠并解析相对 `Location`, 站内路由同时接受 `bili2233.cn` (e6d602c2a)

## 动效与底栏

- 新增统一动效层 `lib/common/motion`: `MotionClock`, 减弱动效双标志, 弹簧 token 与曲线, `SpringFollower`, `PressableScale`, `AppearIn`/`RiseIn`, `SpringSlide`, `MotionHero` 与弹簧页面转场 (7fff0f58b)
- 新增 `MotionPageRoute`/`GlassSpringPageTransition`/`MotionRouter`, 视频卡片与设置行按压回弹, 首页列表错峰入场, 底栏滑动胶囊与弹簧标签切换, 弹窗/面板/发布页/图库统一弹出曲线 (7fff0f58b)
- 图库, 专栏, 收藏/订阅与动态封面迁移到 `MotionHero` 弹簧矩形与圆角形变, 减弱动效时跳过飞行动画 (7fff0f58b)
- 动画性能: 首页顶部玻璃共享 `GlassBackdropGroup`, `Skeleton`/`M3ELoadingIndicator`/`Marquee` 在生命周期或 `TickerMode` 关闭时暂停, 订阅/稍后再看/关注子列表错峰入场且刷新只回放一次 (7fff0f58b, c7db48a76)
- 底栏改为微信风格水滴动效: 弹簧驱动的水滴形变, 双轴按压膨胀与镜面高光, 聚焦标签 1.1 倍弹起, 水平拖动与甩动吸附 (3d4b69f83)
- 移植 WeChat-LiquidGlass 阻尼弹簧物理 `DampedSpring` 与五弹簧底栏模型, 采用精确阻尼/刚度/阈值, 78/56 按压比例与 2.5% 释放范围, 宿主加宽 8 dp (fca9e83df)
- 新增 `droplet_lens.frag` 实现 SDF 边缘折射, 7 点光谱色散与饱和度, 叠加 4 dp 模糊, 表面/按压染色与 1.1 倍选中标签副本 (fca9e83df)
- 修复底栏消失过快: 新增 `Springs.dockHide` (680 ms) 与 `SpringFractionalTranslation`; 水滴释放调参使收缩半衰期延长至约 117-125 ms; 窗口切换恢复 300 ms 快速节奏 (53da755a2)
- Android 启用预测性返回: 返回手势按进度驱动路由转场, 取消回弹, 提交从当前进度 pop 不回跳; 返回与进入统一为 300 ms 节奏 (856abe617)

## 液态玻璃

- 弹出窗口统一玻璃样式: 剩余裸 `PopupMenuButton` 全部改用 `GlassPopupMenuButton`, 确认弹窗改用 `GlassDialogBody`, 统一告警与简单弹窗标题和 28 dp 边距, 新增共享 `glassListTileTheme` 与覆盖 7 个视频底部面板的 `GlassSheetSurface`, 日期/时间选择器改为玻璃封装, 定时关闭弹窗与面板, 极验弹窗与播放器截图覆盖层改走 `showGlassDialog` (1cf0755aa)
- 预测性返回扩展到对话框, 模态底部面板, `HeroDialogRoute` 与 `PublishRoute`, 按进度驱动路由动画且提交不回跳 (1cf0755aa)
- 全部玻璃面固定为 `GlassQuality.premium` 并关闭自适应降级, 首页 feed 玻璃共享 backdrop, 新增 `Pref.glassRefraction` 折射设置 (72a656add)
- 弹层打开平滑化: 嵌套玻璃改用 `AdaptiveGlass.vibrancy` 去掉嵌套 premium 子 pass, 加权霜化合成单个 `ImageFilter.compose`, `GlassMenu` 列表加入 `RepaintBoundary`, 几何着色器新增两形状快速路径跳过深内部与远外部的 5 次 `sceneSDF` 梯度求值 (72a656add)
- 统一打开动效时钟 `MotionClock.packageScaleFor`: 默认 popover/menu 约 319 ms, 对话框与底部面板 300 ms, context menu 333 ms, 页面路由 300 ms (72a656add)
- 其余 SmartDialog 更新与存储权限弹窗改走 `showGlassDialog`, 并修复首页三点菜单消失 (`VideoPopupMenu` 的 `Obx` 内读取 `MineController.anonymity.value`) (72a656add)
- 重做弹出窗口折射: 默认雾面下不再进入 full-cloud 快路径, 改为 ghost 路径, 0.3 模糊, 40 dp 倒角带, 并在 `liquid_glass_render.frag` 新增平面放大透镜, 使整块玻璃 (含中心与边缘) 保持同一雾面并弯折背景 (057051528)
- 液态玻璃设置页新增 "雾面程度" 滑杆 (默认 60%, 0% 为通透折射玻璃, 100% 为纯磨砂), 玻璃透明度只控制染色浓度, 折射强度独立缩放折射率 (057051528)
- 修复返回键: 首页三点菜单或设置行弹层打开时按返回只关闭弹层, 不再连带切标签/退出应用或把下层设置页 pop 掉 (1cf0755aa, 137a7726f)

## 下载

- Android 提供 arm64-v8a, armeabi-v7a 与 x86_64 三个 APK, 使用 debug 签名, 签名冲突时需先卸载旧版本.
- iOS 提供未签名 IPA, 需自行签名后安装. 版本号: Android 为 1.1.5-<提交>, 桌面与 iOS 为 1.1.5.

完整变更: [1.1.4...1.1.5](https://github.com/yzhao-iop/PiliPlus/compare/1.1.4...1.1.5)

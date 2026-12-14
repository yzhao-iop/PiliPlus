<div align="center">
    <img width="200" height="200" src="assets/images/logo/logo.png">
</div>



<div align="center">
    <h1>PiliPlus</h1>
<div align="center">

中文 | [English](README.en.md)

![GitHub repo size](https://img.shields.io/github/repo-size/yzhao-iop/PiliPlus) 
![GitHub Repo stars](https://img.shields.io/github/stars/yzhao-iop/PiliPlus) 
![GitHub all releases](https://img.shields.io/github/downloads/yzhao-iop/PiliPlus/total) 
</div>
    <p>使用Flutter开发的BiliBili第三方客户端</p>
</div>


<br/>

## 适配平台

- [x] Android
- [x] iOS
- [x] Pad
- [x] Windows
- [x] Linux
- [x] macOS

[![Packaging status](https://repology.org/badge/vertical-allrepos/piliplus.svg)](https://repology.org/project/piliplus/versions)

## 与上游仓库的差异

本仓库基于 [bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus) 二次开发, 自 1.0.0 起使用独立版本号, 与上游版本线互不影响. 上游已有的功能全部保留, 与上游相比的主要差异如下:

- **液态玻璃**: 基于 [liquid_glass_widgets](https://github.com/sdegenaar/liquid_glass_widgets) 重做界面材质. 对话框, 底部弹层, 页面栏, 开关, 弹出菜单, 搜索框, 关注按钮与下拉刷新等共享控件统一玻璃化, 只改主类即可全局生效; 在保证阅读性的前提下提供半透明折射与高光, 可在设置中关闭. 听视频页, 设置搜索, 账号切换与各类设置浮层也使用同一套玻璃表面, 文字的字重与墨色按明暗模式单独取值.
- **AI 文案检测**: 视频页的三点菜单可调用任意 OpenAI 兼容接口给标题与简介打分 (0-100) 并给出理由, 结果按 BV 号缓存; 命中后可把 UP 主标记为 疑似 AI 文案. 接口地址, 模型与密钥在设置页填写, 密钥只保存在本机, Ollama 等本地模型可留空; 设置页另有说明行交代用途, 触发方式与发送的数据.
- **AI 账号检测**: 评论长按菜单可按本地规则给账号打分 (0-99), 综合昵称, 等级, 认证与评论中的自称, 动作表演, 客服话术等特征, 不联网即可标出 疑似 AI 账号; 命中后可一键屏蔽并标记为 AI 评论. 配置 AI 接口后还可对账号做一次 AI 精判, 只发送昵称, 等级, 认证与这条评论, 单次约 300-800 token, 同一账号 7 天内只请求一次; 设置页的说明行交代了规则与消耗.
- **评论标记**: 屏蔽评论作者时可记录原因 (广告号, 引流诈骗, AI 评论, 疑似 AI 文案 或其他), 黑名单页按标签着色, 并可只看某一类.
- **空降助手**: 已适配社区维护版 [BilibiliSponsorBlock](https://github.com/yingluom/BilibiliSponsorBlock). 原 bsbsb.top/bsbsb.cc 服务已失效, 应用会自动迁移到社区版接口; 安装令牌改为 UUID 格式, 并支持合并已绑定搬运视频的片段. 支持在空降助手设置页导入社区公开的历史标注快照 ([data-2026-11-22](https://github.com/yingluom/BilibiliSponsorBlock/releases/tag/data-2026-11-22), CC BY-NC-SA 4.0), 建立本地索引后与在线结果合并, 服务器不可用时也能跳过历史视频的片段.
- **发评反诈**: 外部应用 "哔哩发评反诈" 未安装或启动失败时, 会提示原因并回退到内置检查, 不再无响应; 同时修复了视频/专栏/动态等页面 sourceId 的传递.
- **渲染性能**: 玻璃表面加图层边界, 弹层内容在形变期间缓存为独立图层, 着色器改为调度器空闲后预热; 设置页滚动光栅 P90 从 4.2 ms 降到 2.3 ms, 其余场景开销不变, 画面与优化前视觉一致.

## refactor

- [ ] gRPC [wip]
- [x] 用户界面
- [x] 其他

## feat

- [x] 编辑动态
- [x] DLNA 投屏
- [x] 离线缓存/播放
- [x] 移动端支持点击弹幕悬停，点赞、复制、举报 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] 播放音频
- [x] 跳过番剧片头/片尾
- [x] 安卓端 `loudnorm` 适配 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] Win/Mac 支持极验、短信登录 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] 视频截取动图 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] AI 原声翻译
- [x] SuperChat
- [x] 播放课堂视频
- [x] 发起投票
- [x] 发布动态/评论支持`富文本编辑`/`表情显示`/`@用户`
- [x] 修改消息设置
- [x] 修改聊天设置
- [x] 展示折叠消息
- [x] 查看用户图文
- [x] 动态话题
- [x] 直播分区
- [x] 分享`视频`/`番剧`/`动态`/`专栏`/`直播`至消息
- [x] 创建/修改/删除关注分组
- [x] 移除粉丝
- [x] 直播弹幕发送表情
- [x] 收藏夹排序
- [x] 稍后再看 ~~`未看`~~ / `未看完` / ~~`已看完`~~ 分类
- [x] WebDAV 备份/恢复设置
- [x] 保存评论/动态
- [x] 高级弹幕 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] 取消/置顶评论
- [x] 记笔记
- [x] 多账号支持 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] 屏蔽带货动态/评论
- [x] 互动视频
- [x] 发评/动态反诈
- [x] 高能进度条
- [x] 滑动跳转预览视频缩略图
- [x] Live Photo
- [x] 复制/移动/排序收藏夹/稍后再看视频
- [x] 超分辨率
- [x] 合并弹幕
- [x] 会员彩色弹幕
- [x] 播放全部/继续播放/倒序播放
- [x] Cookie登录
- [x] 显示视频分段信息
- [x] 调节字幕大小
- [x] 调节全屏弹幕大小
- [x] 收藏夹/稍后再看多选删除
- [x] 搜索用户动态
- [x] 直播弹幕
- [x] 修改头像/用户名/签名/性别/生日
- [x] 创建/编辑/删除收藏夹
- [x] 评论楼中楼查看对话
- [x] 评论楼中楼定位点击查看的评论
- [x] 评论楼中楼按热度/时间排序
- [x] 评论点踩
- [x] 私信发图
- [x] 投币动画
- [x] 取消/追番，更新追番状态
- [x] 取消/订阅合集
- [x] SponsorBlock
- [x] 显示视频完整合集
- [x] 三连动画
- [x] 番剧三连
- [x] 带图评论
- [x] 视频TAG
- [x] 筛选搜索
- [x] 转发动态
- [x] 合集图片
- [x] 删除/置顶/撤回私信
- [x] 举报用户/评论/视频/动态
- [x] 删除/发布/置顶文本/图片动态
- [x] 其他

## opt

- [x] 专栏界面
- [x] 私信界面
- [x] 收藏面板
- [x] PIP
- [x] 视频封面
- [x] 回复界面
- [x] 系统通知
- [x] 评论显示
- [x] 亮度调节
- [x] 视频播放
- [x] 视频staff
- [x] 防止bottomsheet遮挡全屏视频
- [x] 其他

## fix

- [x] 番剧分集点赞/投币/收藏
- [x] bugs

<br/>

## 功能

- **首页与发现**
  - 推荐视频列表 (app 端), 最热视频列表, 热门直播, 番剧列表
  - 直播分区浏览
  - 屏蔽黑名单内用户视频
  - 无痕模式 (播放视为未登录), 游客模式 (推荐视为未登录)

- **搜索**
  - 热搜, 搜索历史, 默认搜索词
  - 投稿, 番剧, 直播间, 用户搜索
  - 视频搜索排序, 按时长筛选

- **用户与账号**
  - 用户主页, 粉丝/关注/拉黑用户查看
  - 关注/取关, 关注分组管理, 移除粉丝
  - 多账号切换, Cookie 登录, Win/Mac 极验与短信登录
  - 修改头像/用户名/签名/性别/生日
  - 观看记录, 稍后再看, 我的收藏, 离线缓存
  - 黑名单按标记原因 (广告号, 引流诈骗, AI 评论等) 着色与筛选
  - WebDAV 备份与恢复设置

- **动态**
  - 全部, 投稿, 番剧分类查看
  - 发布/删除/置顶文本与图片动态, 转发动态
  - 富文本编辑, 表情显示, @用户
  - 动态话题, 查看用户图文, 搜索用户动态
  - 动态评论查看与回复, 保存动态
  - 屏蔽带货动态

- **视频播放**
  - 双击快进/快退, 双击播放/暂停
  - 垂直方向调节亮度/音量, 上滑全屏/下滑退出全屏
  - 水平方向手势快进/快退, 滑动跳转预览视频缩略图
  - 全屏方向设置, 倍速选择/长按 2 倍速, 记忆播放, 自动全屏
  - 画质/音质/解码格式选择, 硬件加速, 超分辨率
  - 视频比例: 高度/宽度适应, 填充, 包含
  - 弹幕开关, 弹幕大小, 合并弹幕, 会员彩色弹幕, 高级弹幕, 点击悬停点赞/复制/举报
  - 字幕与字幕大小调节
  - 视频截取动图, Live Photo, 播放音频
  - PIP, DLNA 投屏
  - 跳过番剧片头/片尾, 空降助手 (SponsorBlock)
  - AI 原声翻译

- **视频详情**
  - 视频选集 (分 P) 切换, 显示视频完整合集与合集图片, 订阅/取消订阅合集
  - 点赞/投币/收藏, 三连动画, 番剧三连
  - 视频 TAG, 视频分段信息, 视频 staff
  - 相关视频查看
  - 评论排序, 二楼评论, 楼中楼对话与定位, 按热度/时间排序
  - 评论用户身份标识, 评论点赞/点踩, 带图评论, 保存评论, 取消/置顶评论, 记笔记
  - 评论笔记图片查看与保存
  - 举报用户/评论/视频/动态
  - AI 文案检测: 标题与简介打分, 可标记疑似 AI 文案
  - AI 账号检测: 本地规则打分, 可一键屏蔽并标记, 可选 AI 精判
  - 互动视频, 播放课堂视频, 发起投票

- **直播**
  - 直播弹幕与弹幕表情
  - SuperChat

- **番剧**
  - 番剧列表, 取消/追番, 更新追番状态
  - 番剧分集点赞/投币/收藏

- **消息与私信**
  - 站内私信, 私信发图, 删除/置顶/撤回私信
  - 分享视频/番剧/动态/专栏/直播至消息
  - 消息设置, 聊天设置, 折叠消息展示
  - 系统通知

- **收藏与缓存**
  - 创建/编辑/删除收藏夹, 收藏夹排序
  - 复制/移动/排序收藏夹与稍后再看视频
  - 收藏夹/稍后再看多选删除
  - 播放全部/继续播放/倒序播放
  - 稍后再看未看完分类
  - 离线缓存与离线播放

- **界面与设置**
  - 液态玻璃材质, 可在设置中关闭
  - 主题模式: 亮色/暗色/跟随系统, 支持动态取色
  - 画质/音质/解码方式预设, 图片质量设定
  - 震动反馈 (可选), 高帧率, 横屏适配
  - AI 检测接口, 模型与密钥设置 (OpenAI 兼容, 支持本地模型)
  - 发评/动态反诈

<br/>

## 下载

可以从 [Releases](https://github.com/yzhao-iop/PiliPlus/releases) 下载, 或克隆仓库拉取代码后在本地编译.

Android 提供 arm64-v8a, armeabi-v7a 与 x86_64 三个 APK; iOS 提供未签名 IPA, 需要自行签名后安装.

本仓库自 1.0.0 起使用自有版本号, 与上游版本线相互独立.

<br/>

## 声明

此项目（PiliPlus）是个人为了兴趣而开发，仅用于学习和测试，请于下载后24小时内删除。
所用API皆从官方网站收集，不提供任何破解内容。
在此致敬原作者：[guozhigq/pilipala](https://github.com/guozhigq/pilipala)
在此致敬上游作者：[orz12/PiliPalaX](https://github.com/orz12/PiliPalaX)
在此致敬当前上游：[bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)
本仓库做了更激进的修改，感谢原作者的开源精神。

感谢使用


<br/>

## 致谢

- **上游项目**: [guozhigq/pilipala](https://github.com/guozhigq/pilipala) (原作者), [orz12/PiliPalaX](https://github.com/orz12/PiliPalaX), [bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus) (当前上游)
- **液态玻璃**: [liquid_glass_widgets](https://github.com/sdegenaar/liquid_glass_widgets) (玻璃材质与折射效果参考)
- **播放内核**: [media-kit](https://github.com/media-kit/media-kit), [My-Responsitories/media-kit](https://github.com/My-Responsitories/media-kit) (native 分支), [flutter_meedu_videoplayer](https://github.com/zezo357/flutter_meedu_videoplayer)
- **网络与状态**: [dio](https://pub.dev/packages/dio), [dio_http2_adapter](https://pub.dev/packages/dio_http2_adapter), [get](https://github.com/bggRGjQaUbCoE/getx), [hive_ce](https://pub.dev/packages/hive_ce)
- **弹幕与评论**: [canvas_danmaku](https://github.com/bggRGjQaUbCoE/canvas_danmaku), [chat_bottom_container](https://github.com/bggRGjQaUbCoE/flutter_chat_packages)
- **图片与媒体**: [cached_network_image_ce](https://github.com/bggRGjQaUbCoE/flutter_cached_network_image_ce), [live_photo_maker](https://pub.dev/packages/live_photo_maker), [image_cropper](https://pub.dev/packages/image_cropper), [saver_gallery](https://pub.dev/packages/saver_gallery)
- **音频与系统集成**: [audio_service](https://github.com/bggRGjQaUbCoE/audio_service), [audio_session](https://github.com/bggRGjQaUbCoE/audio_session), [audio-service-mpris](https://github.com/Tobiichi-Origuchi/audio-service-mpris) (MPRIS 适配)
- **存储与投屏**: [webdav_client](https://github.com/wgh136/webdav_client) (WebDAV 备份), [dlna_dart](https://pub.dev/packages/dlna_dart)
- **空降助手**: [BilibiliSponsorBlock](https://github.com/yingluom/BilibiliSponsorBlock) (社区版) 及其公开标注快照 [data-2026-11-22](https://github.com/yingluom/BilibiliSponsorBlock/releases/tag/data-2026-11-22) (CC BY-NC-SA 4.0)
- **接口文档**: [bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect)
- **构建与资源**: [flutter_launcher_icons](https://pub.dev/packages/flutter_launcher_icons), [flutter_native_splash](https://pub.dev/packages/flutter_native_splash)
- **社区贡献**: [My-Responsitories](https://github.com/My-Responsitories) (多账号, 高级弹幕, 投屏, loudnorm, 视频截取动图等), [Tobiichi-Origuchi](https://github.com/Tobiichi-Origuchi), 以及所有提交代码与反馈问题的贡献者

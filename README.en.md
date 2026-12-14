<div align="center">
    <img width="200" height="200" src="assets/images/logo/logo.png" alt="PiliPlus logo">
    <h1>PiliPlus</h1>
</div>

<div align="center">

[中文](README.md) | English

![GitHub repo size](https://img.shields.io/github/repo-size/yzhao-iop/PiliPlus)
![GitHub Repo stars](https://img.shields.io/github/stars/yzhao-iop/PiliPlus)
![GitHub all releases](https://img.shields.io/github/downloads/yzhao-iop/PiliPlus/total)

</div>

<div align="center">
    <p>A third-party Bilibili client built with Flutter</p>
</div>

<br/>

## Platforms

- [x] Android
- [x] iOS
- [x] iPad
- [x] Windows
- [x] Linux
- [x] macOS

## Differences from Upstream

This repository is developed from [bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus) and has used its own version line since 1.0.0, independent of upstream. All upstream features are kept; the main differences are:

- **Liquid glass**: Reworked the interface material with [liquid_glass_widgets](https://github.com/sdegenaar/liquid_glass_widgets). Dialogs, bottom sheets, page chrome, switches, popup menus, search fields, follow buttons and pull-to-refresh share one glass implementation, so changing the shared widget updates the whole app; translucency and highlights are tuned to keep text readable, and the effect can be turned off in settings. The audio-only page, the settings search, the account switcher and the settings popovers use the same glass surfaces, with type weight and ink chosen per light and dark mode.
- **AI copy detection**: The video page's overflow menu can score a title and description through any OpenAI-compatible endpoint (0-100) with a written reason, cached per BV id; a hit can tag the uploader as suspected AI copy. The endpoint, model and API key are set in settings, the key never leaves the device, and local models such as Ollama need none; a settings row explains what the check does, when it runs and what it sends.
- **AI account detection**: The comment long-press menu scores an account locally (0-99) from its nickname, level, verification and the comment's self-description, bracket roleplay and customer-service phrasing, flagging suspected AI accounts without network access; a hit can be blocked and marked as an AI comment in one tap. With an AI endpoint configured, the account can get one extra AI review that sends only the nickname, level, verification and that comment (about 300-800 tokens per call, at most once per account every 7 days); a settings row explains the rules and the cost.
- **Comment tags**: Blocking a commenter can record a reason (ad, scam, AI comment, suspected AI copy or other); the blocklist page colors entries by tag and can filter to one.
- **SponsorBlock**: Adapted to the community-maintained [BilibiliSponsorBlock](https://github.com/yingluom/BilibiliSponsorBlock). The legacy bsbsb.top/bsbsb.cc service is discontinued and is migrated automatically; install tokens now use UUID format, and segments from bound reposted videos can be merged. The SponsorBlock settings page can import the community's public historical snapshot ([data-2026-11-22](https://github.com/yingluom/BilibiliSponsorBlock/releases/tag/data-2026-11-22), CC BY-NC-SA 4.0) into a local index that is merged with online results, so historical segments still skip when the server is unreachable.
- **Comment anti-fraud check**: When the external "哔哩发评反诈" app is missing or fails to launch, the app now reports the reason and falls back to the built-in check instead of doing nothing; sourceId passing is fixed for video, article and dynamic pages.
- **Rendering performance**: Glass surfaces sit behind a layer boundary, overlay content is cached as its own layer during morphs, and shaders warm up once the scheduler is idle; scrolling the settings page drops raster P90 from 4.2 ms to 2.3 ms, other scenarios are unchanged, and the picture looks the same as before.

## Features

- **Home and discovery**
  - Recommended (app feed), trending and bangumi lists, popular live rooms
  - Live area browsing
  - Blocklist filtering for videos
  - Incognito mode (watch as signed out) and guest mode (recommendations as signed out)

- **Search**
  - Hot searches, search history, default keyword
  - Video, bangumi, live room and user search
  - Video sorting and duration filters

- **Users and accounts**
  - Profile pages, followers/following/blocked lists
  - Follow and unfollow, follow groups, remove followers
  - Multiple accounts, Cookie login, Geetest and SMS login on Windows/macOS
  - Profile editing: avatar, username, signature, gender and birthday
  - Watch history, Watch Later, favorites, offline cache
  - Blocklist entries colored and filtered by tag
  - WebDAV backup and restore

- **Dynamics**
  - All, submission and bangumi tabs
  - Publish, delete and pin text or image dynamics, reposts
  - Rich text with emoji and @mentions
  - Topics, user galleries, dynamic search
  - Comments and replies, saved dynamics
  - Hiding shopping dynamics

- **Playback**
  - Double-tap seek, double-tap play/pause
  - Vertical brightness and volume, swipe up for fullscreen and down to exit
  - Horizontal seek, thumbnail preview while scrubbing
  - Fullscreen orientation, speed control and long-press 2x, resume playback, auto fullscreen
  - Quality, audio and decoder selection, hardware acceleration, super resolution
  - Aspect modes: fit height, fit width, fill and contain
  - Danmaku toggle, size, merge, member colors, advanced danmaku, tap to like/copy/report
  - Subtitles with size control
  - GIF capture, Live Photo, audio-only playback
  - PiP, DLNA casting
  - Opening and ending skip, SponsorBlock
  - AI dubbing translation

- **Video details**
  - Part switching, full collection and collection covers, subscribe/unsubscribe
  - Like, coin and favorite with triple-action animation, bangumi triple action
  - Tags, chapters and staff
  - Related videos
  - Comment sorting, floor-two comments, threaded replies with jump-to-comment, sort by popularity or time
  - Commenter identity badges, comment like/dislike, image comments, save comment, unpin/pin comment, notes
  - Viewing and saving note images in comments
  - Reporting users, comments, videos and dynamics
  - AI copy detection with a suspected-AI tag for uploaders
  - AI account detection: local rule score, one-tap block and tag, optional AI review
  - Interactive videos, classroom videos, polls

- **Live**
  - Live danmaku with emoji
  - SuperChat

- **Bangumi**
  - Bangumi list, follow/unfollow and status updates
  - Per-episode like, coin and favorite

- **Messages**
  - In-app private messages, image messages, delete/pin/recall
  - Sharing videos, bangumi, dynamics, articles and live rooms to messages
  - Message and chat settings, collapsed messages
  - System notifications

- **Favorites and cache**
  - Create, edit and delete folders, folder sorting
  - Copy, move and sort favorites and Watch Later items
  - Multi-select delete
  - Play all, continue and reverse order
  - Unfinished Watch Later filter
  - Offline cache and playback

- **Interface and settings**
  - Liquid glass material, can be disabled in settings
  - Light, dark and system theme with dynamic color
  - Quality, audio and decoder presets, image quality
  - Haptic feedback, high refresh rate, landscape adaptation
  - AI endpoint, model and API key settings (OpenAI-compatible, local models supported)
  - Comment anti-fraud check

## Download

Download a build from [Releases](https://github.com/yzhao-iop/PiliPlus/releases), or clone the repository and build it locally.

Android builds ship as three APKs (arm64-v8a, armeabi-v7a and x86_64); iOS ships an unsigned IPA that needs to be signed before installing.

This repository has used its own version line since 1.0.0, independent of upstream.

## Disclaimer

PiliPlus is a personal project developed for educational purposes, intended only for learning and testing. Please delete it within 24 hours of downloading.
All APIs used were collected from the official website. This project does not provide any cracked content.

Credit to the original project: [guozhigq/pilipala](https://github.com/guozhigq/pilipala).
Credit to the upstream project: [orz12/PiliPalaX](https://github.com/orz12/PiliPalaX).
Credit to the current upstream: [bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus).
This repository makes more extensive changes. Thank you to the original authors for sharing their work as open source.

Thank you for using PiliPlus.

## Acknowledgements

- **Upstream projects**: [guozhigq/pilipala](https://github.com/guozhigq/pilipala) (original author), [orz12/PiliPalaX](https://github.com/orz12/PiliPalaX) and [bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus) (current upstream).
- **Liquid glass**: [liquid_glass_widgets](https://github.com/sdegenaar/liquid_glass_widgets) for the glass material and refraction reference.
- **Playback**: [media-kit](https://github.com/media-kit/media-kit), [My-Responsitories/media-kit](https://github.com/My-Responsitories/media-kit) (native branch) and [flutter_meedu_videoplayer](https://github.com/zezo357/flutter_meedu_videoplayer).
- **Networking and state**: [dio](https://pub.dev/packages/dio), [dio_http2_adapter](https://pub.dev/packages/dio_http2_adapter), [get](https://github.com/bggRGjQaUbCoE/getx) and [hive_ce](https://pub.dev/packages/hive_ce).
- **Danmaku and comments**: [canvas_danmaku](https://github.com/bggRGjQaUbCoE/canvas_danmaku) and [chat_bottom_container](https://github.com/bggRGjQaUbCoE/flutter_chat_packages).
- **Images and media**: [cached_network_image_ce](https://github.com/bggRGjQaUbCoE/flutter_cached_network_image_ce), [live_photo_maker](https://pub.dev/packages/live_photo_maker), [image_cropper](https://pub.dev/packages/image_cropper) and [saver_gallery](https://pub.dev/packages/saver_gallery).
- **Audio and system integration**: [audio_service](https://github.com/bggRGjQaUbCoE/audio_service), [audio_session](https://github.com/bggRGjQaUbCoE/audio_session) and [audio-service-mpris](https://github.com/Tobiichi-Origuchi/audio-service-mpris) for MPRIS support.
- **Storage and casting**: [webdav_client](https://github.com/wgh136/webdav_client) for WebDAV backup and [dlna_dart](https://pub.dev/packages/dlna_dart).
- **SponsorBlock**: [BilibiliSponsorBlock](https://github.com/yingluom/BilibiliSponsorBlock) (community edition) and its public snapshot [data-2026-11-22](https://github.com/yingluom/BilibiliSponsorBlock/releases/tag/data-2026-11-22) (CC BY-NC-SA 4.0).
- **API documentation**: [bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect).
- **Build tooling and assets**: [flutter_launcher_icons](https://pub.dev/packages/flutter_launcher_icons) and [flutter_native_splash](https://pub.dev/packages/flutter_native_splash).
- **Community contributions**: [My-Responsitories](https://github.com/My-Responsitories) (multi-account, advanced danmaku, casting, loudnorm, GIF capture and more), [Tobiichi-Origuchi](https://github.com/Tobiichi-Origuchi), and everyone who contributed code or reported issues.


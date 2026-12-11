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

<img src="assets/screenshots/510shots_so.png" width="32%" alt="PiliPlus mobile screenshot" />
<img src="assets/screenshots/174shots_so.png" width="32%" alt="PiliPlus mobile screenshot" />
<img src="assets/screenshots/850shots_so.png" width="32%" alt="PiliPlus mobile screenshot" />
<br/>
<img src="assets/screenshots/main_screen.png" width="96%" alt="PiliPlus desktop screenshot" />
<br/>
</div>

<br/>

## Changes in This Repository

- **Liquid glass**: Reworked the interface material with [liquid_glass_widgets](https://github.com/sdegenaar/liquid_glass_widgets). Dialogs, bottom sheets, page chrome, switches, popup menus, search fields, follow buttons and pull-to-refresh share one glass implementation, so changing the shared widget updates the whole app; translucency and highlights are tuned to keep text readable, and the effect can be turned off in settings.
- **SponsorBlock**: Adapted to the community-maintained [BilibiliSponsorBlock](https://github.com/yingluom/BilibiliSponsorBlock). The legacy bsbsb.top/bsbsb.cc service is discontinued and is migrated automatically; install tokens now use UUID format, and segments from bound reposted videos can be merged. The SponsorBlock settings page can import the community's public historical snapshot ([data-2026-11-22](https://github.com/yingluom/BilibiliSponsorBlock/releases/tag/data-2026-11-22), CC BY-NC-SA 4.0) into a local index that is merged with online results, so historical segments still skip when the server is unreachable.
- **Comment anti-fraud check**: When the external "哔哩发评反诈" app is missing or fails to launch, the app now reports the reason and falls back to the built-in check instead of doing nothing; sourceId passing is fixed for video, article and dynamic pages.

## Download

Download a build from [Releases](https://github.com/yzhao-iop/PiliPlus/releases), or clone the repository and build it locally.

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

- [bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect) (Bilibili API documentation)
- [flutter_meedu_videoplayer](https://github.com/zezo357/flutter_meedu_videoplayer)
- [media-kit](https://github.com/media-kit/media-kit)
- [dio](https://pub.dev/packages/dio)
- [BilibiliSponsorBlock](https://github.com/yingluom/BilibiliSponsorBlock) (community SponsorBlock)
- [liquid_glass_widgets](https://github.com/sdegenaar/liquid_glass_widgets) (liquid glass reference)
- [My-Responsitories](https://github.com/My-Responsitories) (multi-account, advanced danmaku, casting, loudnorm and more)
- [audio-service-mpris](https://github.com/Tobiichi-Origuchi/audio-service-mpris) (MPRIS support)
- [webdav_client](https://github.com/wgh136/webdav_client) (WebDAV backup)
- And everyone who contributed code or reported issues


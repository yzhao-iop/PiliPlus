abstract final class HttpString {
  static const String baseUrl = 'https://www.bilibili.com';
  static const String apiBaseUrl = 'https://api.bilibili.com';
  static const String tUrl = 'https://api.vc.bilibili.com';
  static const String appBaseUrl = 'https://app.bilibili.com';
  static const String liveBaseUrl = 'https://api.live.bilibili.com';
  static const String liveTraceBaseUrl = 'https://live-trace.bilibili.com';
  static const String liveUrl = 'https://live.bilibili.com';
  static const String passBaseUrl = 'https://passport.bilibili.com';
  static const String messageBaseUrl = 'https://message.bilibili.com';
  static const String dynamicShareBaseUrl = 'https://t.bilibili.com';
  static const String opusBaseUrl = 'https://www.bilibili.com/opus';
  static const String spaceBaseUrl = 'https://space.bilibili.com';
  static const String accountBaseUrl = 'https://account.bilibili.com';
  static const String mallBaseUrl = 'https://mall.bilibili.com';

  static const String sponsorBlockBaseUrl =
      'https://bili-community-segments-pilot-20261205.young-heart-7bbd.workers.dev/community';

  /// A second deployment of the same community server, tried when the first
  /// one cannot be reached or answers a server error.
  ///
  /// Taken from PiliPlusX, whose client ships it as its main server. Only reads
  /// fall back: a submission that may already have landed is never replayed
  /// against another server.
  static const String sponsorBlockFallbackBaseUrl = 'https://bsb.prts.cc';
}

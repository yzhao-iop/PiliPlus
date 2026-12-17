abstract final class SponsorBlockApi {
  /// The official BilibiliSponsorBlock server address, as shipped by the
  /// plugin's server list.
  static const String server = 'https://bsb.prts.cc';

  /// The second official server, used when [server] cannot answer.
  static const String officialBackupServer = 'https://bsb.mugendaimewtype.com';

  /// The previous community deployment, kept as the default fallback and for
  /// users who prefer its API.
  static const String communityServer =
      'https://bili-community-segments-pilot-20261205.young-heart-7bbd.workers.dev/community';

  static const String bsbUrl = 'https://github.com/BilibiliSponsorBlock/plugin';

  static const String segments = 'segments';
  static const String skipSegments = 'skipSegments';
  static const String voteOnSponsorTime = 'voteOnSponsorTime';
  static const String viewedVideoSponsorTime = 'viewedVideoSponsorTime';
  static const String portVideo = 'portVideo';

  static const String contributionStats = 'contributionStats';
  static const String userInfo = 'userInfo';
  static const String ready = 'ready';
}

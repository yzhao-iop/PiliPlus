enum SponsorBlockApiStyle {
  /// The official BilibiliSponsorBlock API (`/api/skipSegments`, `/api/userInfo`).
  official,

  /// The previous community API (`/api/segments`, `/api/contributionStats`).
  community,
}

/// The 空降助手's sponsor-block servers, as the settings page and the request
/// layer need to read them.
///
/// Two addresses are configured: the server every request goes to, and a
/// second one a read falls back to when the first cannot answer. Both are
/// typed in by hand, so a pasted address may carry a trailing slash, a query
/// string or a fragment that would silently swallow the `/api/` path — these
/// helpers put every address in one shape before it is compared or joined.
abstract final class SponsorBlockServer {
  /// Trims the address and drops trailing slashes.
  ///
  /// Two spellings of the same server then compare equal, and `'$server/api/'`
  /// never becomes `//api/`.
  static String normalize(String server) {
    var value = server.trim();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  /// Whether [server] is an http(s) address a path can be appended to.
  ///
  /// A query or fragment is rejected because everything after it would land
  /// inside it instead of the path, and credentials because they would be
  /// sent with every request and shown on screen.
  static bool isValid(String server) {
    if (server.isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(server);
    if (uri == null || uri.host.isEmpty) {
      return false;
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      return false;
    }
    return uri.userInfo.isEmpty && !uri.hasQuery && !uri.hasFragment;
  }

  /// Which API dialect [server] speaks.
  ///
  /// The community deployment lives under `/community` or on a workers.dev
  /// host; every other address is treated as the official server, whose API
  /// is the one shipped by the plugin.
  static SponsorBlockApiStyle styleOf(String server) {
    final value = normalize(server).toLowerCase();
    final uri = Uri.tryParse(value);
    if (uri == null) {
      return SponsorBlockApiStyle.official;
    }
    if (uri.path.contains('/community') || uri.host.contains('workers.dev')) {
      return SponsorBlockApiStyle.community;
    }
    return SponsorBlockApiStyle.official;
  }
}

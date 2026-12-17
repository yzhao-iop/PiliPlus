import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/utils/sponsor_block_server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('official servers speak the official API', () {
    expect(
      SponsorBlockServer.styleOf(SponsorBlockApi.server),
      SponsorBlockApiStyle.official,
    );
    expect(
      SponsorBlockServer.styleOf('${SponsorBlockApi.officialBackupServer}/'),
      SponsorBlockApiStyle.official,
    );
    expect(
      SponsorBlockServer.styleOf('https://example.com'),
      SponsorBlockApiStyle.official,
    );
  });

  test('community deployments speak the community API', () {
    expect(
      SponsorBlockServer.styleOf(SponsorBlockApi.communityServer),
      SponsorBlockApiStyle.community,
    );
    expect(
      SponsorBlockServer.styleOf('https://example.workers.dev/community/'),
      SponsorBlockApiStyle.community,
    );
    expect(
      SponsorBlockServer.styleOf('https://example.com/community'),
      SponsorBlockApiStyle.community,
    );
  });
}

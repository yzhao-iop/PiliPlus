import 'dart:io';

import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/skip_type.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-sb-pref-test-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
  });

  setUp(() => GStorage.setting.clear());

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('defaults point at official primary and community fallback', () {
    expect(Pref.blockServer, SponsorBlockApi.server);
    expect(Pref.blockFallbackServer, SponsorBlockApi.communityServer);
    expect(Pref.blockMute, isTrue);
  });

  test('appended AIGC categories keep saved settings and colors', () async {
    final oldSettings = List<int>.filled(12, SkipType.alwaysSkip.index);
    oldSettings[0] = SkipType.skipOnce.index;
    final oldColors = List<String>.filled(12, '112233');
    await GStorage.setting.put(SettingBoxKey.blockSettings, oldSettings);
    await GStorage.setting.put(SettingBoxKey.blockColor, oldColors);

    final settings = Pref.blockSettings;
    expect(settings, hasLength(SegmentType.values.length));
    expect(settings[0].second, SkipType.skipOnce);
    expect(settings[1].second, SkipType.alwaysSkip);
    expect(settings.last.first, SegmentType.aigc_overall);
    expect(settings.last.second, SkipType.skipOnce);

    final colors = Pref.blockColor;
    expect(colors[0].toARGB32(), 0xFF112233);
    expect(
      colors[SegmentType.aigc_overall.index],
      SegmentType.aigc_overall.color,
    );
  });

  test(
    'legacy community primary migrates to official and community fallback',
    () async {
      await GStorage.setting.put(
        SettingBoxKey.blockServer,
        SponsorBlockApi.communityServer,
      );
      await GStorage.setting.put(
        SettingBoxKey.blockFallbackServer,
        SponsorBlockApi.server,
      );

      expect(Pref.blockServer, SponsorBlockApi.server);
      expect(
        GStorage.setting.get(SettingBoxKey.blockServer),
        SponsorBlockApi.server,
      );
      expect(
        GStorage.setting.get(SettingBoxKey.blockFallbackServer),
        SponsorBlockApi.communityServer,
      );
    },
  );

  test('dead server migration preserves a custom fallback', () async {
    await GStorage.setting.put(SettingBoxKey.blockServer, 'https://bsbsb.top');
    await GStorage.setting.put(
      SettingBoxKey.blockFallbackServer,
      'https://example.com',
    );

    expect(Pref.blockServer, SponsorBlockApi.server);
    expect(
      GStorage.setting.get(SettingBoxKey.blockFallbackServer),
      'https://example.com',
    );
  });
}

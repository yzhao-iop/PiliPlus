import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/utils/cdn_selector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('nextCdnCandidate', () {
    test('follows measured ranking and skips the failed host', () {
      final next = nextCdnCandidate(
        current: CDNService.alio1,
        ranked: const [
          CDNService.alio1,
          CDNService.hwo1,
          CDNService.ali,
        ],
        failed: {CDNService.alio1},
        fallbackCandidates: CdnSelector.candidates,
      );
      expect(next, CDNService.hwo1);
    });

    test('skips every failed host in the measured ranking', () {
      final next = nextCdnCandidate(
        current: CDNService.alio1,
        ranked: const [
          CDNService.alio1,
          CDNService.hwo1,
          CDNService.ali,
        ],
        failed: {CDNService.alio1, CDNService.hwo1, CDNService.ali},
        fallbackCandidates: CdnSelector.candidates,
      );
      expect(next, CDNService.backupUrl);
    });

    test('returns null when all candidates are exhausted', () {
      final failed = <CDNService>{
        CDNService.backupUrl,
        ...CdnSelector.candidates,
      };
      final next = nextCdnCandidate(
        current: CDNService.backupUrl,
        ranked: const [
          CDNService.alio1,
          CDNService.hwo1,
          CDNService.ali,
        ],
        failed: {...failed, CDNService.alio1, CDNService.hwo1, CDNService.ali},
        fallbackCandidates: CdnSelector.candidates,
      );
      expect(next, isNull);
    });
  });

  group('CdnNetworkCacheEntry', () {
    test('encodes and decodes per-network rankings', () {
      final encoded = encodeCdnNetworkCache({
        'wifi': const CdnNetworkCacheEntry(
          best: CDNService.hwo1,
          speed: 3.86,
          measuredAt: 1700000000000,
          ranking: [
            (service: CDNService.hwo1, speed: 3.86),
            (service: CDNService.ali, speed: 2.84),
          ],
        ),
        'mobile': const CdnNetworkCacheEntry(
          best: CDNService.ali,
          speed: 1.28,
          measuredAt: 1700000001000,
          ranking: [(service: CDNService.ali, speed: 1.28)],
        ),
      });
      final decoded = decodeCdnNetworkCache(encoded);
      expect(decoded.keys, containsAll(['wifi', 'mobile']));
      expect(decoded['wifi']!.best, CDNService.hwo1);
      expect(decoded['wifi']!.ranking.map((e) => e.service), [
        CDNService.hwo1,
        CDNService.ali,
      ]);
      expect(decoded['mobile']!.speed, 1.28);
    });

    test('ignores malformed entries and invalid services', () {
      final decoded = decodeCdnNetworkCache('''
        {
          "wifi": {"best": "auto", "measuredAt": 1},
          "bad": {"best": "hwo1", "measuredAt": 0},
          "mobile": {
            "best": "ali",
            "speed": 1.5,
            "measuredAt": 1700000000000,
            "ranking": [
              {"service": "missing", "speed": 1},
              {"service": "ali", "speed": 1.5}
            ]
          }
        }
      ''');
      expect(decoded.keys, ['mobile']);
      expect(decoded['mobile']!.ranking.single.service, CDNService.ali);
    });

    test('falls back to the best host when ranking is missing', () {
      final entry = CdnNetworkCacheEntry.fromJson({
        'best': 'hwo1',
        'speed': 2.5,
        'measuredAt': 1700000000000,
      });
      expect(entry, isNotNull);
      expect(entry!.ranking.single.service, CDNService.hwo1);
      expect(entry.ranking.single.speed, 2.5);
    });
  });
}

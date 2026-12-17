import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/utils/live_quality_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const available = [
    LiveQuality.origin,
    LiveQuality.bluRay,
    LiveQuality.superHD,
    LiveQuality.smooth,
  ];

  test('normalize keeps an available quality', () {
    expect(
      LiveQualityPolicy.normalize(LiveQuality.bluRay, available),
      LiveQuality.bluRay,
    );
  });

  test('normalize falls back to the closest lower available quality', () {
    expect(
      LiveQualityPolicy.normalize(LiveQuality.origin4K, available),
      LiveQuality.origin,
    );
  });

  test('lower picks the next available step down', () {
    expect(
      LiveQualityPolicy.lower(LiveQuality.origin, available),
      LiveQuality.bluRay,
    );
    expect(
      LiveQualityPolicy.lower(LiveQuality.bluRay, [
        LiveQuality.origin,
        LiveQuality.superHD,
      ]),
      LiveQuality.superHD,
    );
    expect(
      LiveQualityPolicy.lower(LiveQuality.flunt, available),
      isNull,
    );
  });

  test('higher respects the ceiling and picks the nearest step up', () {
    expect(
      LiveQualityPolicy.higher(
        LiveQuality.smooth,
        LiveQuality.bluRay,
        available,
      ),
      LiveQuality.superHD,
    );
    expect(
      LiveQualityPolicy.higher(
        LiveQuality.origin,
        LiveQuality.origin,
        available,
      ),
      isNull,
    );
  });
}

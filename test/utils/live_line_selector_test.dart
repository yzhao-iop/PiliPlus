import 'package:PiliPlus/utils/live_line_selector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('nextLiveLineIndex', () {
    test('prefers the measured ranking after the current line', () {
      final next = nextLiveLineIndex(
        current: 0,
        ranked: const [2, 0, 1],
        failed: {0},
        total: 3,
      );
      expect(next, 2);
    });

    test('skips failed lines and falls back to API order', () {
      final next = nextLiveLineIndex(
        current: 2,
        ranked: const [],
        failed: {2, 0},
        total: 3,
      );
      expect(next, 1);
    });

    test('returns null when every line has failed', () {
      final next = nextLiveLineIndex(
        current: 1,
        ranked: const [1, 0],
        failed: {0, 1},
        total: 2,
      );
      expect(next, isNull);
    });

    test('ignores out-of-range indices', () {
      final next = nextLiveLineIndex(
        current: 0,
        ranked: const [9, -1, 1],
        failed: {0},
        total: 2,
      );
      expect(next, 1);
    });
  });
}

import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart' show GlassEffect;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    GlassEffect.initialized = false;
  });

  testWidgets('reads MediaQuery.disableAnimations', (tester) async {
    bool? reduce;
    bool? disabled;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Builder(
          builder: (context) {
            reduce = shouldReduceMotion(context);
            disabled = isMotionDisabled(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(reduce, isTrue);
    expect(disabled, isTrue);
  });

  testWidgets('reads the explicit MotionAccessibility scope', (tester) async {
    bool? reduce;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: MotionAccessibility(
          reduceMotion: true,
          child: Builder(
            builder: (context) {
              reduce = shouldReduceMotion(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(reduce, isTrue);
  });

  testWidgets(
    'MotionAccessibilityHost follows platform Reduce Motion and maps it to '
    'MediaQuery.disableAnimations',
    (tester) async {
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      bool? reduce;
      bool? disabled;
      bool? mqDisable;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(400, 800)),
          child: MotionAccessibilityHost(
            child: Builder(
              builder: (context) {
                reduce = shouldReduceMotion(context);
                disabled = isMotionDisabled(context);
                mqDisable = MediaQuery.of(context).disableAnimations;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      expect(reduce, isFalse);
      expect(disabled, isFalse);
      expect(mqDisable, isFalse);

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      await tester.pump();
      expect(reduce, isTrue);
      expect(disabled, isTrue);
      expect(mqDisable, isTrue);

      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tester.pump();
      expect(reduce, isFalse);
      expect(disabled, isFalse);
      expect(mqDisable, isFalse);
    },
  );

  testWidgets('platform disableAnimations also reduces motion',
      (tester) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    bool? reduce;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: Builder(
          builder: (context) {
            reduce = shouldReduceMotion(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(reduce, isFalse);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await tester.pump();
    // The Builder did not subscribe to platform changes without a host, so
    // rebuild it explicitly (or read the flag directly).
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: Builder(
          builder: (context) {
            reduce = shouldReduceMotion(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(reduce, isTrue);
    expect(platformReduceMotion, isTrue);
  });

  test('glass-off clock is never instant', () {
    GlassEffect.initialized = false;
    expect(MotionClock.durationScale, 1.0);
    expect(MotionClock.isInstant, isFalse);
  });
}

import 'dart:math' as math;

import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/motion_hero.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _FollowerHost extends StatefulWidget {
  const _FollowerHost({required this.onReady});

  final ValueChanged<SpringFollower> onReady;

  @override
  State<_FollowerHost> createState() => _FollowerHostState();
}

class _FollowerHostState extends State<_FollowerHost>
    with SingleTickerProviderStateMixin {
  late final SpringFollower _follower = SpringFollower(
    vsync: this,
    value: 0,
    spring: Springs.snappy,
  );

  @override
  void initState() {
    super.initState();
    widget.onReady(_follower);
  }

  @override
  void dispose() {
    _follower.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _ControllerHost extends StatefulWidget {
  const _ControllerHost({required this.onReady});

  final ValueChanged<AnimationController> onReady;

  @override
  State<_ControllerHost> createState() => _ControllerHostState();
}

class _ControllerHostState extends State<_ControllerHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  @override
  void initState() {
    super.initState();
    widget.onReady(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void main() {
  group('MotionClock', () {
    test('maps the glass clock scale around the shipped reference', () {
      expect(MotionClock.referenceScale, 1.5);
      expect(
        MotionClock.scaleFor(glassClockScale: 1.5, glassActive: true),
        1.0,
      );
      expect(MotionClock.scaleFor(glassClockScale: 0, glassActive: true), 0);
      expect(
        MotionClock.scaleFor(glassClockScale: 0.75, glassActive: true),
        .5,
      );
      expect(
        MotionClock.scaleFor(glassClockScale: 3, glassActive: true),
        2.0,
      );
      // The package clock is clamped at 4x; 4 / 1.5 is the ceiling.
      expect(
        MotionClock.scaleFor(glassClockScale: 10, glassActive: true),
        closeTo(MotionClock.maxClockScale / MotionClock.referenceScale, 1e-9),
      );
    });

    test('package morph clock uses the same normalized scale as routes', () {
      expect(MotionClock.packageScaleFor(1.5), 1.0);
      expect(MotionClock.packageScaleFor(0), 0);
      expect(MotionClock.packageScaleFor(0.75), .5);
      expect(MotionClock.packageScaleFor(2), closeTo(2 / 1.5, 1e-9));
      expect(
        MotionClock.packageScaleFor(10),
        closeTo(MotionClock.maxClockScale / MotionClock.referenceScale, 1e-9),
      );
      for (final scale in [0.0, 0.5, 0.75, 1.25, 1.5, 2.0]) {
        expect(
          MotionClock.packageScaleFor(scale),
          MotionClock.scaleFor(glassClockScale: scale, glassActive: true),
        );
      }
    });

    test('glass off ignores the glass clock setting', () {
      expect(MotionClock.scaleFor(glassClockScale: 0, glassActive: false), 1);
      expect(MotionClock.scaleFor(glassClockScale: 3, glassActive: false), 1);
      // With glass not initialized (the test default) the clock is inactive.
      expect(MotionClock.durationScale, 1.0);
      expect(MotionClock.isInstant, isFalse);
      expect(
        MotionClock.scale(const Duration(milliseconds: 200)),
        const Duration(milliseconds: 200),
      );
      expect(MotionClock.scale(Duration.zero), Duration.zero);
    });

    test('scaleBy collapses at zero and stretches otherwise', () {
      const base = Duration(milliseconds: 300);
      expect(MotionClock.scaleBy(base, 0), Duration.zero);
      expect(MotionClock.scaleBy(base, -1), Duration.zero);
      expect(MotionClock.scaleBy(base, 1), base);
      expect(
        MotionClock.scaleBy(base, 1.5),
        const Duration(milliseconds: 450),
      );
      expect(MotionClock.scaleBy(Duration.zero, 2), Duration.zero);
    });
  });

  group('MotionSpring', () {
    test('derives damping ratio and physical description', () {
      expect(Springs.snappy.dampingRatio, 1.0);
      expect(Springs.jelly.dampingRatio, closeTo(.3, 1e-9));
      expect(
        const MotionSpring(Duration(milliseconds: 100), .95).dampingRatio,
        .2,
      );

      final nominal = Springs.smooth.description();
      final stretched = Springs.smooth.description(scale: 2);
      expect(
        nominal.damping / (2 * math.sqrt(nominal.mass * nominal.stiffness)),
        closeTo(1.0, 1e-9),
      );
      // Stretching in time lowers omega, so stiffness drops by scale squared.
      expect(
        stretched.stiffness,
        closeTo(nominal.stiffness / 4, nominal.stiffness * 1e-6),
      );
      expect(stretched.mass, 1.0);
    });

    test('simulation starts, settles and overshoots per bounce', () {
      final smooth = Springs.smooth.simulation(start: 0, end: 1);
      expect(smooth.x(0), 0);
      expect(smooth.x(1.0), closeTo(1, 0.001));
      var maxSmooth = 0.0;
      for (var i = 0; i <= 100; i++) {
        final x = smooth.x(i * 0.01);
        if (x > maxSmooth) maxSmooth = x;
      }
      expect(maxSmooth, lessThanOrEqualTo(1.0001));

      final jelly = Springs.jelly.simulation(start: 0, end: 1);
      var maxJelly = 0.0;
      for (var i = 0; i <= 100; i++) {
        final x = jelly.x(i * 0.01);
        if (x > maxJelly) maxJelly = x;
      }
      expect(maxJelly, greaterThan(1.05));
      expect(jelly.x(1.5), closeTo(1, 0.01));
    });

    test('keeps window transitions at stock tempo, bar hide soft', () {
      expect(Springs.page.duration, const Duration(milliseconds: 300));
      expect(Springs.sheet.duration, const Duration(milliseconds: 300));
      expect(Springs.hero.duration, const Duration(milliseconds: 300));
      expect(
        Springs.snappy.duration,
        lessThanOrEqualTo(const Duration(milliseconds: 300)),
      );
      expect(Springs.dockHide.duration, const Duration(milliseconds: 680));
      expect(
        Springs.dockHide.duration,
        greaterThan(Springs.dock.duration),
      );
    });
  });

  group('SpringCurve', () {
    test('has exact endpoints and a monotone critically damped curve', () {
      final curve = SpringCurve(spring: Springs.smooth);
      expect(curve.transform(0), 0);
      expect(curve.transform(1), 1);
      var previous = 0.0;
      for (var i = 1; i < 20; i++) {
        final v = curve.transform(i / 20);
        expect(v, greaterThanOrEqualTo(previous));
        expect(v, lessThanOrEqualTo(1.0001));
        previous = v;
      }
      expect(curve.transform(.5), inExclusiveRange(0, 1));
    });

    test('underdamped curves overshoot before snapping to 1', () {
      final curve = SpringCurve(spring: Springs.bouncy);
      var maxValue = 0.0;
      for (var i = 1; i < 100; i++) {
        final v = curve.transform(i / 100);
        if (v > maxValue) maxValue = v;
      }
      expect(maxValue, greaterThan(1.01));
      expect(curve.transform(1), 1);
    });

    test('all named curves are usable', () {
      for (final curve in [
        MotionCurves.smooth,
        MotionCurves.page,
        MotionCurves.pageOut,
        MotionCurves.sheet,
        MotionCurves.dialog,
        MotionCurves.dock,
        MotionCurves.hero,
        MotionCurves.press,
      ]) {
        expect(curve.transform(0), 0);
        expect(curve.transform(1), 1);
        expect(curve.transform(.5).isFinite, isTrue);
      }
    });
  });

  group('SpringRectTween', () {
    test('evaluates the spring between begin and end', () {
      final tween = SpringRectTween(
        begin: const Rect.fromLTWH(0, 0, 10, 10),
        end: const Rect.fromLTWH(100, 100, 50, 50),
      );
      expect(tween.transform(0), const Rect.fromLTWH(0, 0, 10, 10));
      expect(tween.transform(1), const Rect.fromLTWH(100, 100, 50, 50));
      final mid = tween.transform(.5)!;
      expect(mid.left, inExclusiveRange(0, 100));
      expect(mid.width, inExclusiveRange(10, 50));
    });

    test('createEndRectTween crops the source around its centre', () {
      final tween = createEndRectTween(
        const Rect.fromLTWH(0, 0, 100, 200),
        const Rect.fromLTWH(10, 20, 50, 50),
      );
      expect(tween.begin, const Rect.fromLTWH(25, 75, 50, 50));
      expect(tween.end, const Rect.fromLTWH(10, 20, 50, 50));
      expect(tween.transform(0), const Rect.fromLTWH(25, 75, 50, 50));
      expect(tween.transform(1), const Rect.fromLTWH(10, 20, 50, 50));
    });
  });

  group('SpringFollower', () {
    testWidgets('springs to target and keeps momentum on retarget', (
      tester,
    ) async {
      late SpringFollower follower;
      await tester.pumpWidget(
        _FollowerHost(onReady: (f) => follower = f),
      );

      var notifications = 0;
      follower
        ..addListener(() => notifications++)
        ..animateTo(1.0, scale: 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(follower.value, greaterThan(.1));
      expect(follower.isAnimating, isTrue);
      expect(follower.velocity, greaterThan(0));
      expect(notifications, greaterThan(0));

      // Mid-flight retarget carries the velocity into the next simulation.
      follower.animateTo(0.0, scale: 1);
      await tester.pump(const Duration(milliseconds: 16));
      expect(follower.isAnimating, isTrue);
      await tester.pumpAndSettle(
        const Duration(milliseconds: 16),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 10),
      );
      expect(follower.isAnimating, isFalse);
      expect(follower.value, closeTo(0, .005));
    });

    testWidgets('jumpTo cancels and settleTo ignores the resting target', (
      tester,
    ) async {
      late SpringFollower follower;
      await tester.pumpWidget(
        _FollowerHost(onReady: (f) => follower = f),
      );
      follower.animateTo(1.0, scale: 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      follower.jumpTo(.25);
      expect(follower.value, .25);
      expect(follower.isAnimating, isFalse);

      var notified = 0;
      follower
        ..addListener(() => notified++)
        ..settleTo(.25, scale: 1);
      expect(notified, 0);
      expect(follower.isAnimating, isFalse);
    });

    testWidgets('zero scale snaps without scheduling a ticker', (tester) async {
      late SpringFollower follower;
      await tester.pumpWidget(
        _FollowerHost(onReady: (f) => follower = f),
      );
      follower.animateTo(1.0, scale: 0);
      expect(follower.value, 1.0);
      expect(follower.isAnimating, isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('disposes cleanly mid-animation', (tester) async {
      late SpringFollower follower;
      await tester.pumpWidget(
        _FollowerHost(onReady: (f) => follower = f),
      );
      follower.animateTo(1.0, scale: 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });
  });

  group('AnimationControllerSprings', () {
    testWidgets('springTo snaps instantly when scale is zero', (tester) async {
      late AnimationController controller;
      await tester.pumpWidget(
        _ControllerHost(onReady: (c) => controller = c),
      );
      controller.value = 0;
      var completed = false;
      controller.springTo(1.0, scale: 0).whenComplete(() => completed = true);
      await tester.pump();
      expect(completed, isTrue);
      expect(controller.value, 1.0);
      expect(controller.isAnimating, isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);

      controller
        ..value = 0
        ..springTo(2.0, scale: 0);
      expect(controller.value, 1.0);
    });

    testWidgets('springTo animates and settles when scale is positive', (
      tester,
    ) async {
      late AnimationController controller;
      await tester.pumpWidget(
        _ControllerHost(onReady: (c) => controller = c),
      );
      controller
        ..value = 0
        ..springTo(1.0, spring: Springs.snappy, scale: 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(controller.value, inExclusiveRange(0, 1));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 16),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      expect(controller.value, closeTo(1, .001));
      expect(controller.isAnimating, isFalse);
    });
  });
}

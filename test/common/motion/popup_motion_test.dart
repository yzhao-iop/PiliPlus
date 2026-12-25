import 'package:PiliPlus/common/motion/springs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

void main() {
  setUp(() {
    GlassMotion.durationScale = 1.0;
  });

  tearDown(() {
    GlassMotion.durationScale = 1.0;
  });

  group('canonical popup profile', () {
    test('app and glass package mirror the same physical springs', () {
      final open = Springs.popupOpen.description();
      final close = Springs.popupClose.description();

      expect(GlassMotion.popupOpenDuration, Springs.popupOpen.duration);
      expect(GlassMotion.popupCloseDuration, Springs.popupClose.duration);
      expect(GlassMotion.popupOpenDuration, const Duration(milliseconds: 400));
      expect(GlassMotion.popupCloseDuration, const Duration(milliseconds: 360));

      const openMirror = GlassMotion.popupOpenSpring;
      expect(openMirror.mass, closeTo(open.mass, 1e-9));
      expect(openMirror.stiffness, closeTo(open.stiffness, 1e-9));
      expect(openMirror.damping, closeTo(open.damping, 1e-9));

      const closeMirror = GlassMotion.popupCloseSpring;
      expect(closeMirror.mass, closeTo(close.mass, 1e-9));
      expect(closeMirror.stiffness, closeTo(close.stiffness, 1e-9));
      expect(closeMirror.damping, closeTo(close.damping, 1e-9));
    });

    test('retraction is shorter and more damped than entrance', () {
      expect(
        Springs.popupClose.duration,
        lessThan(Springs.popupOpen.duration),
      );
      expect(
        Springs.popupClose.dampingRatio,
        greaterThan(Springs.popupOpen.dampingRatio),
      );
      // The open spring overshoots a little; the close spring barely passes
      // its target before settling.
      var openPeak = 0.0;
      final openSim = Springs.popupOpen.simulation(start: 0, end: 1);
      for (var ms = 0; ms <= 400; ms += 4) {
        final x = openSim.x(ms / 1000);
        if (x > openPeak) openPeak = x;
      }
      expect(openPeak, inInclusiveRange(1.01, 1.04));
    });
  });

  group('GlassMorphController fast popup clock', () {
    // The same elapsed-time samples used to compare the old families. At
    // 80 ms the old route spring was already at ~0.76 while the old package
    // popup spring was at ~0.54; both now draw one curve.
    const samplesMs = [40, 80, 120, 160, 200, 240, 280, 320, 360];

    double openExpected(int ms) => MotionCurves.popupOpen.transform(ms / 400);

    double closeExpected(int ms) =>
        1.0 - MotionCurves.popupClose.transform(ms / 360);

    testWidgets('open progress matches the route curve at every size', (
      tester,
    ) async {
      final controller = GlassMorphController(
        vsync: const TestVSync(),
        speed: MorphSpeed.fast,
      );
      addTearDown(controller.dispose);

      for (final extent in [null, 80.0, 1200.0]) {
        controller
          ..reset()
          ..setMorphExtent(extent)
          ..open();
        await tester.pump();
        expect(controller.value, closeTo(0.0, 1e-6));

        var elapsed = 0;
        for (final ms in samplesMs) {
          await tester.pump(Duration(milliseconds: ms - elapsed));
          elapsed = ms;
          expect(
            controller.value,
            closeTo(openExpected(ms), 0.006),
            reason: 'open at ${ms}ms, morph extent $extent',
          );
        }

        // The ticker has reached its target by the nominal 400 ms window.
        await tester.pump(const Duration(milliseconds: 40));
        expect(controller.isAnimating, isFalse);
        expect(controller.value, closeTo(1.0, 1e-3));
      }
    });

    testWidgets('close progress matches the route retraction at every size', (
      tester,
    ) async {
      final controller = GlassMorphController(
        vsync: const TestVSync(),
        speed: MorphSpeed.fast,
      );
      addTearDown(controller.dispose);

      for (final extent in [null, 80.0, 1200.0]) {
        controller
          ..reset()
          ..setMorphExtent(extent)
          ..open();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(controller.value, closeTo(1.0, 1e-3));

        controller.close();
        await tester.pump();
        expect(controller.value, closeTo(1.0, 1e-3));

        var elapsed = 0;
        for (final ms in samplesMs) {
          await tester.pump(Duration(milliseconds: ms - elapsed));
          elapsed = ms;
          expect(
            controller.value,
            closeTo(closeExpected(ms), 0.006),
            reason: 'close at ${ms}ms, morph extent $extent',
          );
        }

        await tester.pumpAndSettle();
        expect(controller.isAnimating, isFalse);
        expect(controller.value, closeTo(0.0, 1e-3));
      }
    });

    testWidgets('size never stretches or hurries the fast profile', (
      tester,
    ) async {
      final controller = GlassMorphController(
        vsync: const TestVSync(),
        speed: MorphSpeed.fast,
      );
      addTearDown(controller.dispose);

      Future<Map<int, double>> openAt(double? extent) async {
        controller
          ..reset()
          ..setMorphExtent(extent)
          ..open();
        await tester.pump();
        final values = <int, double>{};
        var elapsed = 0;
        for (final ms in samplesMs) {
          await tester.pump(Duration(milliseconds: ms - elapsed));
          elapsed = ms;
          values[ms] = controller.value;
        }
        await tester.pumpAndSettle();
        return values;
      }

      final compact = await openAt(40);
      final tall = await openAt(2000);
      for (final ms in samplesMs) {
        expect(
          tall[ms],
          closeTo(compact[ms]!, 1e-6),
          reason: 'morph extent must not alter progress at ${ms}ms',
        );
      }
    });

    testWidgets('duration scale stretches the same physical spring', (
      tester,
    ) async {
      final controller = GlassMorphController(
        vsync: const TestVSync(),
        speed: MorphSpeed.fast,
      );
      addTearDown(controller.dispose);

      GlassMotion.durationScale = 2.0;
      controller
        ..setMorphExtent(1200)
        ..open();
      await tester.pump();
      // At 2x tempo, 80 ms real elapsed is the same simulation state as 40 ms
      // in the reference tempo.
      await tester.pump(const Duration(milliseconds: 80));
      expect(controller.value, closeTo(openExpected(40), 0.006));
      await tester.pumpAndSettle();
    });
  });
}

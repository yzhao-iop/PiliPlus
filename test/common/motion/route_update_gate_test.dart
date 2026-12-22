import 'package:PiliPlus/common/motion/route_update_gate.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('runs updates immediately when no transition is active', (
    tester,
  ) async {
    final gate = RouteUpdateGate();
    final log = <String>[];
    gate.run(() => log.add('now'));
    expect(log, ['now']);
    expect(gate.pendingCount, 0);
    gate.dispose();
  });

  testWidgets('defers updates until a push animation settles', (tester) async {
    final controller = AnimationController(
      vsync: const TestVSync(),
      duration: const Duration(milliseconds: 100),
    );
    final gate = RouteUpdateGate()..bindAnimations(controller, null);
    final log = <String>[];

    controller.forward();
    gate
      ..run(() => log.add('a'))
      ..run(() => log.add('b'));
    expect(log, isEmpty);
    expect(gate.pendingCount, 2);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(log, isEmpty);

    await tester.pump(const Duration(milliseconds: 60));
    expect(log, ['a', 'b']);
    expect(gate.pendingCount, 0);

    // Back to idle: later updates run at once.
    gate.run(() => log.add('c'));
    expect(log, ['a', 'b', 'c']);
    gate.dispose();
    controller.dispose();
  });

  testWidgets('flushes when the covering route settles back to this page', (
    tester,
  ) async {
    final primary = AnimationController(vsync: const TestVSync())..value = 1.0;
    final secondary = AnimationController(
      vsync: const TestVSync(),
      duration: const Duration(milliseconds: 100),
    )..value = 1.0;
    final gate = RouteUpdateGate()..bindAnimations(primary, secondary);
    final log = <String>[];

    secondary.reverse();
    expect(gate.isTransitioning, isTrue);
    gate.run(() => log.add('shown'));
    expect(log, isEmpty);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(log, ['shown']);
    gate.dispose();
    primary.dispose();
    secondary.dispose();
  });

  testWidgets('drops updates when this route is popped', (tester) async {
    final controller = AnimationController(
      vsync: const TestVSync(),
      duration: const Duration(milliseconds: 100),
    )..value = 1.0;
    final gate = RouteUpdateGate()..bindAnimations(controller, null);
    final log = <String>[];

    controller.reverse();
    gate.run(() => log.add('late'));
    expect(gate.pendingCount, 1);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(log, isEmpty);
    expect(gate.pendingCount, 0);
    gate.dispose();
    controller.dispose();
  });

  testWidgets('dispose drops queued updates and ignores later ones', (
    tester,
  ) async {
    final controller = AnimationController(
      vsync: const TestVSync(),
      duration: const Duration(milliseconds: 100),
    )..value = 1.0;
    final gate = RouteUpdateGate()..bindAnimations(controller, null);
    final log = <String>[];
    controller.forward(from: 0.0);
    gate
      ..run(() => log.add('queued'))
      ..dispose()
      ..run(() => log.add('after-dispose'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(log, isEmpty);
    controller.dispose();
  });

  test('registry routes updates to the registered gate by tag', () {
    final gate = RouteUpdateGate();
    RouteUpdateGate.register('hero-1', gate);
    final log = <String>[];
    RouteUpdateGate.runFor('hero-1', () => log.add('registered'));
    RouteUpdateGate.runFor('other', () => log.add('fallback'));
    expect(log, ['registered', 'fallback']);
    RouteUpdateGate.unregister('hero-1', RouteUpdateGate());
    expect(RouteUpdateGate.of('hero-1'), same(gate));
    RouteUpdateGate.unregister('hero-1', gate);
    expect(RouteUpdateGate.of('hero-1'), isNull);
    gate.dispose();
  });
}

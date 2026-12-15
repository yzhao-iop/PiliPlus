import 'dart:math' as math;

import 'package:PiliPlus/common/motion/pressable_scale.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Counter extends StatefulWidget {
  const _Counter({super.key});

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => taps++),
      child: const SizedBox(width: 100, height: 100),
    );
  }
}

Widget _host(Widget child, {bool disableAnimations = false}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(width: 100, height: 100, child: child),
      ),
    ),
  );
}

double _scale(WidgetTester tester) {
  final transform = tester.widget<Transform>(
    find.descendant(
      of: find.byType(PressableScale),
      matching: find.byType(Transform),
    ),
  );
  final storage = transform.transform.storage;
  return math.sqrt(storage[0] * storage[0] + storage[1] * storage[1]);
}

void main() {
  testWidgets('returns the child directly when motion is reduced',
      (tester) async {
    await tester.pumpWidget(
      _host(
        const PressableScale(
          child: SizedBox(key: ValueKey('c'), width: 100, height: 100),
        ),
        disableAnimations: true,
      ),
    );
    expect(find.byKey(const ValueKey('c')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PressableScale),
        matching: find.byType(Transform),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(PressableScale),
        matching: find.byType(Listener),
      ),
      findsNothing,
    );

    final gesture = await tester.startGesture(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('returns the child directly when disabled', (tester) async {
    await tester.pumpWidget(
      _host(
        const PressableScale(
          enabled: false,
          child: _Counter(key: ValueKey('c')),
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(PressableScale),
        matching: find.byType(Transform),
      ),
      findsNothing,
    );
  });

  testWidgets('dips after the press delay and springs back on release',
      (tester) async {
    await tester.pumpWidget(_host(const PressableScale(child: _Counter())));

    final stateBefore = tester.state<_CounterState>(find.byType(_Counter));
    expect(_scale(tester), 1.0);

    final gesture = await tester.startGesture(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(_scale(tester), lessThan(.99));
    // The child stays mounted through the whole press cycle.
    expect(
      identical(stateBefore, tester.state<_CounterState>(find.byType(_Counter))),
      isTrue,
    );

    await gesture.up();
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 8),
    );
    expect(_scale(tester), closeTo(1.0, .01));
    expect(
      identical(stateBefore, tester.state<_CounterState>(find.byType(_Counter))),
      isTrue,
    );
    expect(stateBefore.taps, 1);
  });

  testWidgets('a quick tap does not dip', (tester) async {
    await tester.pumpWidget(_host(const PressableScale(child: _Counter())));
    final gesture = await tester.startGesture(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(_scale(tester), 1.0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('dragging past touch slop cancels the press', (tester) async {
    await tester.pumpWidget(_host(const PressableScale(child: _Counter())));
    final gesture = await tester.startGesture(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 10));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_scale(tester), 1.0);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Moving back does not restart the dip for the same pointer.
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_scale(tester), 1.0);
    await gesture.up();
    await tester.pump();
  });

  testWidgets('disposes cleanly during the delay and during the spring',
      (tester) async {
    await tester.pumpWidget(_host(const PressableScale(child: _Counter())));
    final gesture = await tester.startGesture(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(const SizedBox.shrink());
    await gesture.up();
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_host(const PressableScale(child: _Counter())));
    final second = await tester.startGesture(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(_scale(tester), lessThan(.99));
    await tester.pumpWidget(const SizedBox.shrink());
    await second.up();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

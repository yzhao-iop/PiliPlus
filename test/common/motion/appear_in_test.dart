import 'package:PiliPlus/common/motion/appear_in.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Counter extends StatefulWidget {
  const _Counter({super.key, required this.label});

  final String label;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int inits = 0;

  @override
  void initState() {
    super.initState();
    inits++;
  }

  @override
  Widget build(BuildContext context) => Text(widget.label);
}

Widget _buildList({
  int session = 0,
  List<String> ids = const ['a', 'b', 'c'],
  bool disableAnimations = false,
}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: AppearScope(
        session: session,
        stagger: const Duration(milliseconds: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final id in ids)
              RiseIn(
                id: id,
                child: _Counter(
                  key: ValueKey('c-$id'),
                  label: id,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

Widget _buildSingle({
  required String? id,
  int session = 0,
}) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: AppearScope(
      session: session,
      stagger: const Duration(milliseconds: 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (id != null)
            RiseIn(
              id: id,
              child: const _Counter(key: ValueKey('fixed'), label: 'card'),
            ),
        ],
      ),
    ),
  );
}

double _opacity(WidgetTester tester, String id) {
  final opacity = tester.widget<Opacity>(
    find
        .ancestor(
          of: find.byKey(ValueKey('c-$id')),
          matching: find.byType(Opacity),
        )
        .first,
  );
  return opacity.opacity;
}

double _translationY(WidgetTester tester, String id) {
  final transform = tester.widget<Transform>(
    find
        .ancestor(
          of: find.byKey(ValueKey('c-$id')),
          matching: find.byType(Transform),
        )
        .first,
  );
  return transform.transform.storage[13];
}

void main() {
  testWidgets('staggered first wave rises in and settles', (tester) async {
    await tester.pumpWidget(_buildList());
    expect(_opacity(tester, 'a'), 0);
    expect(_opacity(tester, 'b'), 0);
    expect(_opacity(tester, 'c'), 0);
    expect(_translationY(tester, 'a'), 16);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(_opacity(tester, 'a'), greaterThan(0));
    expect(_opacity(tester, 'a'), lessThan(1));
    expect(_opacity(tester, 'b'), 0);
    expect(_opacity(tester, 'c'), 0);
    expect(_translationY(tester, 'a'), lessThan(16));
    expect(_translationY(tester, 'a'), greaterThan(0));

    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_opacity(tester, 'b'), greaterThan(0));

    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );
    for (final id in ['a', 'b', 'c']) {
      expect(_opacity(tester, id), 1);
      expect(_translationY(tester, id), 0);
    }
  });

  testWidgets('refresh session replays without remounting children',
      (tester) async {
    await tester.pumpWidget(_buildList());
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );
    final stateA = tester.state<_CounterState>(find.byKey(const ValueKey('c-a')));

    await tester.pumpWidget(_buildList(session: 1));
    expect(
      identical(
        stateA,
        tester.state<_CounterState>(find.byKey(const ValueKey('c-a'))),
      ),
      isTrue,
    );
    expect(_opacity(tester, 'a'), 0);
    expect(_opacity(tester, 'c'), 0);

    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );
    expect(_opacity(tester, 'a'), 1);
    expect(_opacity(tester, 'c'), 1);
    expect(
      identical(
        stateA,
        tester.state<_CounterState>(find.byKey(const ValueKey('c-a'))),
      ),
      isTrue,
    );
  });

  testWidgets('does not replay when an item is recycled in the same session',
      (tester) async {
    await tester.pumpWidget(_buildList(ids: const ['a', 'b']));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    await tester.pumpWidget(_buildList(ids: const ['a']));
    await tester.pumpWidget(_buildList(ids: const ['a', 'b']));
    expect(_opacity(tester, 'b'), 1);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('scrolling settles the scope so later items do not animate',
      (tester) async {
    await tester.pumpWidget(_buildList(ids: const ['a']));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );

    final context = tester.element(find.byKey(const ValueKey('c-a')));
    ScrollUpdateNotification(
      metrics: FixedScrollMetrics(
        minScrollExtent: 0,
        maxScrollExtent: 200,
        pixels: 10,
        viewportDimension: 200,
        axisDirection: AxisDirection.down,
        devicePixelRatio: 1,
      ),
      context: context,
      scrollDelta: 10,
    ).dispatch(context);
    await tester.pump();

    await tester.pumpWidget(_buildList(ids: const ['a', 'late']));
    expect(_opacity(tester, 'a'), 1);
    expect(_opacity(tester, 'late'), 1);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reusing a State for a new id snaps and remembers the new id',
      (tester) async {
    await tester.pumpWidget(_buildSingle(id: 'a'));
    await tester.pump(const Duration(milliseconds: 60));
    final state = tester.state<_CounterState>(find.byKey(const ValueKey('fixed')));
    expect(_opacityForFixed(tester), lessThan(1));

    await tester.pumpWidget(_buildSingle(id: 'b'));
    expect(
      identical(state, tester.state<_CounterState>(find.byKey(const ValueKey('fixed')))),
      isTrue,
    );
    expect(_opacityForFixed(tester), 1);

    await tester.pumpWidget(_buildSingle(id: null));
    await tester.pumpWidget(_buildSingle(id: 'b'));
    expect(_opacityForFixed(tester), 1);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('returns children directly under reduced motion',
      (tester) async {
    await tester.pumpWidget(_buildList(disableAnimations: true));
    expect(find.byKey(const ValueKey('c-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('c-b')), findsOneWidget);
    expect(find.byType(Opacity), findsNothing);
    expect(find.byType(AnimatedBuilder), findsNothing);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('disposes pending stagger timers cleanly', (tester) async {
    await tester.pumpWidget(
      _buildList(ids: const ['a', 'b', 'c', 'd', 'e']),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

double _opacityForFixed(WidgetTester tester) {
  final opacity = tester.widget<Opacity>(
    find
        .ancestor(
          of: find.byKey(const ValueKey('fixed')),
          matching: find.byType(Opacity),
        )
        .first,
  );
  return opacity.opacity;
}

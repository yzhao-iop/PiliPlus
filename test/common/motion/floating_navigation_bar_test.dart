import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app({
  required int selected,
  required ValueChanged<int> onSelected,
  required bool disableAnimations,
}) {
  return MaterialApp(
    theme: ThemeData(useMaterial3: true),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(800, 600),
        disableAnimations: disableAnimations,
      ),
      child: Scaffold(
        body: Center(
          child: FloatingNavigationBar(
            selectedIndex: selected,
            indicatorColor: const Color(0xFFFF0000),
            backgroundColor: const Color(0xFFFFFFFF),
            onDestinationSelected: onSelected,
            destinations: const [
              FloatingNavigationDestination(
                icon: Icon(Icons.circle),
                label: 'A',
              ),
              FloatingNavigationDestination(
                icon: Icon(Icons.square),
                label: 'B',
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Positioned _indicatorPositioned(WidgetTester tester) {
  final decorated = find.byWidgetPredicate(
    (widget) =>
        widget is DecoratedBox &&
        widget.decoration is ShapeDecoration &&
        (widget.decoration as ShapeDecoration).color == const Color(0xFFFF0000),
  );
  expect(decorated, findsOneWidget);
  return tester.widget<Positioned>(
    find.ancestor(of: decorated, matching: find.byType(Positioned)).first,
  );
}

void main() {
  testWidgets('travelling capsule follows selection with spring stretch',
      (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _app(
          selected: selected,
          onSelected: (index) => setState(() => selected = index),
          disableAnimations: false,
        ),
      ),
    );
    final initial = _indicatorPositioned(tester);
    expect(initial.width, 86);
    final initialLeft = initial.left!;

    await tester.tap(find.text('B'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final mid = _indicatorPositioned(tester);
    expect(mid.left!, greaterThan(initialLeft));
    expect(mid.left!, lessThan(initialLeft + 80));
    expect(mid.width!, greaterThanOrEqualTo(86));

    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 8),
    );
    expect(selected, 1);
    final settled = _indicatorPositioned(tester);
    expect(settled.left!, greaterThan(initialLeft + 40));
    expect(settled.width!, closeTo(86, .01));
  });

  testWidgets('reduced motion snaps the capsule without a ticker',
      (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _app(
          selected: selected,
          onSelected: (index) => setState(() => selected = index),
          disableAnimations: true,
        ),
      ),
    );
    final initialLeft = _indicatorPositioned(tester).left!;

    await tester.tap(find.text('B'));
    await tester.pump();
    expect(selected, 1);
    final snapped = _indicatorPositioned(tester);
    expect(snapped.left!, greaterThan(initialLeft + 40));
    expect(snapped.width!, 86);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pump(const Duration(milliseconds: 100));
    expect(_indicatorPositioned(tester).left, snapped.left);
  });

  testWidgets('disposes cleanly while travelling', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _app(
          selected: selected,
          onSelected: (index) => setState(() => selected = index),
          disableAnimations: false,
        ),
      ),
    );
    await tester.tap(find.text('B'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(selected, 1);
  });
}

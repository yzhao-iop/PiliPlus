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

double _tabScale(WidgetTester tester, String label) {
  final transforms = tester.widgetList<Transform>(
    find.ancestor(of: find.text(label), matching: find.byType(Transform)),
  );
  for (final transform in transforms) {
    final storage = transform.transform.storage;
    final isUniform =
        storage[1].abs() < 1e-6 &&
        storage[4].abs() < 1e-6 &&
        storage[0] > 0 &&
        (storage[0] - storage[5]).abs() < 1e-6;
    if (isUniform && transform.alignment == Alignment.center) {
      return storage[0];
    }
  }
  fail('No uniform center Transform above the "$label" destination');
}

double _lensOpacity(WidgetTester tester) {
  final opacities = tester.widgetList<Opacity>(find.byType(Opacity));
  var max = 0.0;
  for (final opacity in opacities) {
    if (opacity.opacity > max) max = opacity.opacity;
  }
  return max;
}

void main() {
  testWidgets('travelling capsule follows selection with spring stretch', (
    tester,
  ) async {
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

  testWidgets('reduced motion snaps the capsule without a ticker', (
    tester,
  ) async {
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

  testWidgets('focused destination pops to 1.1x with a spring', (tester) async {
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
    expect(_tabScale(tester, 'A'), closeTo(1.1, 1e-6));
    expect(_tabScale(tester, 'B'), closeTo(1.0, 1e-6));

    await tester.tap(find.text('B'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final midA = _tabScale(tester, 'A');
    final midB = _tabScale(tester, 'B');
    expect(midA, greaterThan(1.0));
    expect(midA, lessThan(1.1));
    expect(midB, greaterThan(1.0));

    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 8),
    );
    expect(_tabScale(tester, 'A'), closeTo(1.0, .001));
    expect(_tabScale(tester, 'B'), closeTo(1.1, .001));
  });

  testWidgets('press swells the droplet with a lens until near target', (
    tester,
  ) async {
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
    expect(_indicatorPositioned(tester).width, 86);
    expect(_lensOpacity(tester), 0);

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('B')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final pressed = _indicatorPositioned(tester);
    expect(pressed.width!, greaterThan(90));
    expect(pressed.height!, greaterThan(56));
    expect(_lensOpacity(tester), greaterThan(.5));

    await gesture.up();
    await tester.pump();
    final held = _indicatorPositioned(tester);
    expect(selected, 1);
    expect(held.width!, greaterThan(88));
    expect(_lensOpacity(tester), greaterThan(.2));

    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 8),
    );
    final settled = _indicatorPositioned(tester);
    expect(settled.width!, closeTo(86, .01));
    expect(settled.height!, closeTo(56, .01));
    expect(_lensOpacity(tester), 0);
  });

  testWidgets('horizontal drag stretches and snaps to the nearest tab', (
    tester,
  ) async {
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
    final initialLeft = _indicatorPositioned(tester).left!;
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('A')),
    );
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(45, 0));
    await tester.pump(const Duration(milliseconds: 16));

    final dragged = _indicatorPositioned(tester);
    expect(dragged.left!, greaterThan(initialLeft + 20));
    expect(dragged.width!, greaterThan(86));
    expect(selected, 0);

    await gesture.up();
    await tester.pump();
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

  testWidgets('reduced motion keeps the focus pop static without a ticker', (
    tester,
  ) async {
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
    expect(_tabScale(tester, 'A'), closeTo(1.1, 1e-6));
    expect(_tabScale(tester, 'B'), closeTo(1.0, 1e-6));

    await tester.tap(find.text('B'));
    await tester.pump();
    expect(_tabScale(tester, 'A'), closeTo(1.0, 1e-6));
    expect(_tabScale(tester, 'B'), closeTo(1.1, 1e-6));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}

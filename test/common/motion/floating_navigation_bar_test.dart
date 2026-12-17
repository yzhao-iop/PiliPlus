import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const double _slotWidth = (2 * 86 - 8) / 2;
const double _barWidth = 2 * 86;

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

/// Advances the test clock in frame-sized steps so the physics ticker sees
/// realistic deltas (a single long pump is clamped as one 64 ms frame).
Future<void> _advance(WidgetTester tester, Duration total) async {
  const step = Duration(milliseconds: 16);
  var elapsed = Duration.zero;
  while (elapsed < total) {
    await tester.pump(step);
    elapsed += step;
  }
}

double _hostScale(WidgetTester tester) {
  final transform = tester.widget<Transform>(
    find.byKey(FloatingNavigationBar.hostKey),
  );
  return transform.transform.storage[0];
}

Rect _restingDropletRect(WidgetTester tester) {
  return tester.getRect(
    find.byKey(FloatingNavigationBar.restingDropletKey),
  );
}

Rect _dropletBounds(WidgetTester tester) {
  return tester.getRect(find.byKey(FloatingNavigationBar.dropletBoundsKey));
}

void main() {
  testWidgets('resting droplet fills one slot with no lens or host swell', (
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
    final resting = _restingDropletRect(tester);
    expect(resting.width, closeTo(_slotWidth, .01));
    expect(resting.height, closeTo(56, .01));
    expect(_hostScale(tester), closeTo(1.0, 1e-6));
    expect(find.byKey(FloatingNavigationBar.lensKey), findsNothing);
    expect(find.byKey(FloatingNavigationBar.dropletBoundsKey), findsNothing);
  });

  testWidgets('pressing the droplet swells it to 78/56 and grows the host', (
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
    final backward = await tester.startGesture(
      tester.getCenter(find.text('A')),
    );
    await _advance(tester, const Duration(milliseconds: 900));

    final hostScale = _hostScale(tester);
    expect(hostScale, closeTo(1 + 8 / _barWidth, .002));
    expect(find.byKey(FloatingNavigationBar.lensKey), findsOneWidget);
    final bounds = _dropletBounds(tester);
    final expectedWidth = _slotWidth * (78 / 56) * hostScale;
    final expectedHeight = 56 * (78 / 56) * hostScale;
    expect(bounds.width, closeTo(expectedWidth, 1.2));
    expect(bounds.height, closeTo(expectedHeight, 1.2));
    expect(find.byKey(FloatingNavigationBar.dropletBoundsKey), findsOneWidget);

    await backward.up();
    await tester.pump();
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 8),
    );
    expect(_hostScale(tester), closeTo(1.0, 1e-3));
    expect(find.byKey(FloatingNavigationBar.lensKey), findsNothing);
    final resting = _restingDropletRect(tester);
    expect(resting.width, closeTo(_slotWidth, .01));
    expect(resting.height, closeTo(56, .01));
  });

  testWidgets('pressing away from the droplet does not press it', (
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
    final gesture = await tester.startGesture(tester.getCenter(find.text('B')));
    await _advance(tester, const Duration(milliseconds: 300));
    expect(find.byKey(FloatingNavigationBar.lensKey), findsNothing);
    expect(_hostScale(tester), closeTo(1.0, 1e-6));
    await gesture.cancel();
    await tester.pump();
  });

  testWidgets('tapping another tab presses, travels, then releases', (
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
    final initialCenter = _restingDropletRect(tester).center.dx;

    await tester.tap(find.text('B'));
    await tester.pump();
    await _advance(tester, const Duration(milliseconds: 48));
    expect(selected, 1);
    expect(find.byKey(FloatingNavigationBar.lensKey), findsOneWidget);
    expect(_hostScale(tester), greaterThan(1.01));
    expect(_dropletBounds(tester).center.dx, greaterThan(initialCenter + 1));

    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 8),
    );
    expect(_hostScale(tester), closeTo(1.0, 1e-3));
    expect(find.byKey(FloatingNavigationBar.lensKey), findsNothing);
    final settled = _restingDropletRect(tester);
    expect(settled.center.dx, closeTo(initialCenter + _slotWidth, .05));
    expect(settled.width, closeTo(_slotWidth, .01));
  });

  testWidgets('horizontal drag follows the finger with springs and snaps', (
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
    final initialCenter = _restingDropletRect(tester).center.dx;
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('A')),
    );
    await gesture.moveBy(const Offset(30, 0));
    await _advance(tester, const Duration(milliseconds: 32));
    await gesture.moveBy(const Offset(30, 0));
    await _advance(tester, const Duration(milliseconds: 120));

    expect(selected, 0);
    expect(find.byKey(FloatingNavigationBar.lensKey), findsOneWidget);
    final dragged = _dropletBounds(tester);
    expect(dragged.center.dx, greaterThan(initialCenter + 10));
    expect(dragged.center.dx, lessThan(initialCenter + _slotWidth * 0.9));

    await gesture.moveBy(const Offset(30, 0));
    await _advance(tester, const Duration(milliseconds: 64));
    await gesture.up();
    await tester.pump();
    expect(selected, 1);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 8),
    );
    expect(_hostScale(tester), closeTo(1.0, 1e-3));
    expect(find.byKey(FloatingNavigationBar.lensKey), findsNothing);
    final settled = _restingDropletRect(tester);
    expect(settled.center.dx, closeTo(initialCenter + _slotWidth, .05));
    expect(settled.width, closeTo(_slotWidth, .01));
  });

  testWidgets('reduced motion snaps without ticker, lens, or host swell', (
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
    final initialCenter = _restingDropletRect(tester).center.dx;

    await tester.tap(find.text('B'));
    await tester.pump();
    expect(selected, 1);
    final snapped = _restingDropletRect(tester);
    expect(snapped.center.dx, closeTo(initialCenter + _slotWidth, .05));
    expect(snapped.width, closeTo(_slotWidth, .01));
    expect(_hostScale(tester), closeTo(1.0, 1e-6));
    expect(find.byKey(FloatingNavigationBar.lensKey), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pump(const Duration(milliseconds: 200));
    expect(_restingDropletRect(tester).center.dx, snapped.center.dx);
  });

  testWidgets('reduced motion drag teleports to the nearest tab', (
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
    final initialCenter = _restingDropletRect(tester).center.dx;
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('A')),
    );
    await gesture.moveBy(const Offset(30, 0));
    await _advance(tester, const Duration(milliseconds: 32));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(find.byKey(FloatingNavigationBar.lensKey), findsNothing);
    expect(_hostScale(tester), closeTo(1.0, 1e-6));
    expect(
      _restingDropletRect(tester).center.dx,
      greaterThan(initialCenter + 10),
    );
    await gesture.up();
    await tester.pump();
    expect(selected, 1);
    final snapped = _restingDropletRect(tester);
    expect(snapped.center.dx, closeTo(initialCenter + _slotWidth, .05));
    expect(_hostScale(tester), closeTo(1.0, 1e-6));
    expect(tester.binding.hasScheduledFrame, isFalse);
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
    await _advance(tester, const Duration(milliseconds: 32));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(selected, 1);
  });
}

import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'glass optics builder keeps its subtree across route transitions',
    (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      var builds = 0;

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: Scaffold(
            body: GlassOpticsBuilder(
              builder: (context) {
                builds++;
                return const Text('glass');
              },
            ),
          ),
        ),
      );
      expect(builds, 1);

      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('next')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('next'), findsOneWidget);
      expect(builds, 1);

      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('glass'), findsOneWidget);
      expect(builds, 1);

      GlassEffect.notifyChanged();
      await tester.pump();
      expect(builds, 2);
    },
  );

  testWidgets('glass optics builder rebuilds when its parent rebuilds', (
    tester,
  ) async {
    var builds = 0;
    var label = 'first';
    late StateSetter setOuter;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            setOuter = setState;
            return GlassOpticsBuilder(
              builder: (context) {
                builds++;
                return Text(label);
              },
            );
          },
        ),
      ),
    );
    expect(builds, 1);
    expect(find.text('first'), findsOneWidget);

    setOuter(() => label = 'second');
    await tester.pump();
    expect(builds, 2);
    expect(find.text('second'), findsOneWidget);
  });
}

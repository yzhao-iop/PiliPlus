import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  EdgeInsets paddingOf(WidgetTester tester) {
    final padding = tester.widget<Padding>(
      find
          .descendant(
            of: find.byType(ViewInsetsSafeArea),
            matching: find.byType(Padding),
          )
          .first,
    );
    return padding.padding as EdgeInsets;
  }

  testWidgets('holds the keyboard inset while a route transition runs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2376);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('home')),
      ),
    );

    navigatorKey.currentState!.push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 600),
        reverseTransitionDuration: const Duration(milliseconds: 600),
        pageBuilder: (_, _, _) => const Scaffold(
          // Keep the keyboard inset visible to the page, as SimpleScaffold
          // does instead of resizing the body itself.
          resizeToAvoidBottomInset: false,
          body: ViewInsetsSafeArea(child: SizedBox.expand()),
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(paddingOf(tester), EdgeInsets.zero);

    // The keyboard rises during the push: the page does not relayout on the
    // transition frames, and catches up once the route settles.
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    await tester.pump();
    expect(paddingOf(tester), EdgeInsets.zero);
    await tester.pump(const Duration(milliseconds: 100));
    expect(paddingOf(tester), EdgeInsets.zero);

    await tester.pumpAndSettle();
    expect(paddingOf(tester), const EdgeInsets.only(bottom: 300));

    // Outside a transition the live inset still applies directly.
    tester.view.viewInsets = const FakeViewPadding(bottom: 1200);
    await tester.pump();
    expect(paddingOf(tester), const EdgeInsets.only(bottom: 400));

    // The keyboard hides while the page pops: the outgoing page keeps its
    // geometry until it is gone.
    navigatorKey.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    expect(paddingOf(tester), const EdgeInsets.only(bottom: 400));

    await tester.pumpAndSettle();
    expect(find.byType(ViewInsetsSafeArea), findsNothing);
  });
}

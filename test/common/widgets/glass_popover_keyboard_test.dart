import 'dart:io';

import 'package:PiliPlus/common/widgets/glass_popover_trigger.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('pili-glass-popover-test-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put('enableGlassEffect', true);
    GlassEffect.initialized = true;
  });

  tearDownAll(() async {
    GlassEffect.initialized = false;
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  testWidgets(
    'fixed-height popover keeps cached content and clears the keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2376);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      var contentBuilds = 0;
      var closedTriggerBuilds = 0;
      final contentKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            // Keep the keyboard inset visible to the page, as the app's
            // custom scaffolds do instead of resizing the body.
            resizeToAvoidBottomInset: false,
            body: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GlassPopoverTrigger(
                      width: 300,
                      height: 520,
                      contentBuilder: (context, close) {
                        contentBuilds++;
                        return SizedBox.expand(
                          key: contentKey,
                          child: const ColoredBox(color: Color(0xFFABCDEF)),
                        );
                      },
                      builder: (context, toggle) => SizedBox(
                        width: 34,
                        height: 34,
                        child: GestureDetector(
                          key: const ValueKey('trigger'),
                          onTap: toggle,
                          child: const ColoredBox(color: Color(0xFF123456)),
                        ),
                      ),
                    ),
                    GlassPopoverTrigger(
                      width: 200,
                      height: 120,
                      contentBuilder: (context, close) =>
                          const SizedBox.shrink(),
                      builder: (context, toggle) {
                        closedTriggerBuilds++;
                        return SizedBox(
                          width: 34,
                          height: 34,
                          child: GestureDetector(
                            key: const ValueKey('closed-trigger'),
                            onTap: toggle,
                            child: const ColoredBox(color: Color(0xFF654321)),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('trigger')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(contentBuilds, 1);
      final closedBuildsBeforeKeyboard = closedTriggerBuilds;
      expect(contentKey.currentContext, isNotNull);
      expect(tester.getSize(find.byKey(contentKey)).height, 520);

      // The keyboard rises: the card shrinks above it, but neither the cached
      // content subtree nor a closed popover on the same page rebuilds.
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      await tester.pump();
      expect(contentBuilds, 1);
      expect(closedTriggerBuilds, closedBuildsBeforeKeyboard);
      expect(tester.getSize(find.byKey(contentKey)).height, 468);

      await tester.pump(const Duration(milliseconds: 500));
    },
  );

  testWidgets('route transition does not rebuild popover triggers', (
    tester,
  ) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    var triggerBuilds = 0;

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Scaffold(
          body: GlassPopoverTrigger(
            width: 200,
            height: 120,
            contentBuilder: (context, close) => const SizedBox.shrink(),
            builder: (context, toggle) {
              triggerBuilds++;
              return const SizedBox(width: 34, height: 34);
            },
          ),
        ),
      ),
    );
    expect(triggerBuilds, 1);

    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('next')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('next'), findsOneWidget);
    expect(triggerBuilds, 1);

    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(triggerBuilds, 1);
  });
}

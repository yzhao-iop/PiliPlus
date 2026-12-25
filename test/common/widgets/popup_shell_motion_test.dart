import 'dart:io';

import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_bottom_sheet.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_dialog_morph.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/pages/common/publish/publish_route.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('pili-popup-shell-test-');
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

  setUp(() {
    GlassMotion.durationScale = 1.0;
    GlassMorphHandoff.reset();
  });

  tearDown(() {
    GlassMotion.durationScale = 1.0;
  });

  testWidgets(
    'routed glass sheets share entrance, retraction and materialize',
    (
      tester,
    ) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: SizedBox.expand()),
        ),
      );

      final route = PublishRoute<void>(
        pageBuilder: (_, _, _) => const Material(
          type: MaterialType.transparency,
          child: Center(child: Text('publish page')),
        ),
      );
      expect(route.transitionDuration, const Duration(milliseconds: 400));
      expect(
        route.reverseTransitionDuration,
        const Duration(milliseconds: 360),
      );

      navigatorKey.currentState!.push(route);
      await tester.pump();
      expect(find.text('publish page'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('publish page'),
          matching: find.byType(GlassMaterializeTransition),
        ),
        findsOneWidget,
      );

      SlideTransition slide() => tester.widget<SlideTransition>(
        find
            .ancestor(
              of: find.text('publish page'),
              matching: find.byType(SlideTransition),
            )
            .first,
      );

      await tester.pump(const Duration(milliseconds: 80));
      expect(
        slide().position.value.dy,
        closeTo(1.0 - MotionCurves.popupOpen.transform(80 / 400), 0.01),
      );

      // The glass materialize channel is driven by the same curved progress as
      // the slide, so both settle together instead of arriving as two motions.
      final materialize = tester.widget<GlassMaterializeTransition>(
        find.ancestor(
          of: find.text('publish page'),
          matching: find.byType(GlassMaterializeTransition),
        ),
      );
      expect(
        materialize.animation.value,
        closeTo(MotionCurves.popupOpen.transform(80 / 400), 0.01),
      );

      await tester.pumpAndSettle();
      expect(slide().position.value.dy, 0.0);

      navigatorKey.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      const closeElapsed = 80 / 360;
      expect(
        slide().position.value.dy,
        closeTo(MotionCurves.popupClose.transform(closeElapsed), 0.01),
      );
      expect(
        materialize.animation.value,
        closeTo(1.0 - MotionCurves.popupClose.transform(closeElapsed), 0.01),
      );

      await tester.pumpAndSettle();
      expect(find.text('publish page'), findsNothing);
    },
  );

  testWidgets(
    'glass modal bottom sheet uses the shared open and close window',
    (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showGlassModalBottomSheet<void>(
                    context: context,
                    builder: (_) => const SizedBox(
                      height: 220,
                      child: Center(child: Text('sheet body')),
                    ),
                  ),
                  child: const Text('open sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open sheet'));
      await tester.pump();
      expect(find.text('sheet body'), findsOneWidget);
      final route = ModalRoute.of(tester.element(find.text('sheet body')))!;
      expect(route.transitionDuration, const Duration(milliseconds: 400));
      expect(
        route.reverseTransitionDuration,
        const Duration(milliseconds: 360),
      );
      expect(
        find.ancestor(
          of: find.text('sheet body'),
          matching: find.byType(GlassMaterializeTransition),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.text('sheet body'),
          matching: find.byType(GlassContainer),
        ),
        findsWidgets,
      );

      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('sheet body'))).pop();
      await tester.pumpAndSettle();
      expect(find.text('sheet body'), findsNothing);
    },
  );

  testWidgets('glass alert dialog uses the shared open and close window', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showGlassDialog<void>(
                  context: context,
                  builder: (_) => GlassAlertDialog(
                    title: const Text('dialog title'),
                    content: const Text('dialog body'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('dialog action'),
                      ),
                    ],
                  ),
                ),
                child: const Text('open dialog'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open dialog'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('dialog title'), findsOneWidget);
    final route = ModalRoute.of(tester.element(find.text('dialog title')));
    expect(route, isA<GlassDialogMorphRoute<void>>());
    expect(route!.transitionDuration, const Duration(milliseconds: 400));
    expect(route.reverseTransitionDuration, const Duration(milliseconds: 360));

    await tester.pumpAndSettle();
    await tester.tap(find.text('dialog action'));
    await tester.pumpAndSettle();
    expect(find.text('dialog title'), findsNothing);
  });

  testWidgets(
    'non-interactive glass context menu uses the shared popup window',
    (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showGlassContextMenu<void>(
                    context: context,
                    targetRect: const Rect.fromLTWH(320, 420, 200, 72),
                    actions: [
                      GlassContextMenuAction(
                        onPressed: () {},
                        child: const Text('menu action'),
                      ),
                    ],
                  ),
                  child: const Text('open menu'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open menu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('menu action'), findsOneWidget);
      final route = ModalRoute.of(tester.element(find.text('menu action')));
      expect(route!.transitionDuration, const Duration(milliseconds: 400));
      expect(
        route.reverseTransitionDuration,
        const Duration(milliseconds: 360),
      );

      await tester.pumpAndSettle();
      expect(find.text('menu action'), findsOneWidget);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.text('menu action'), findsNothing);
    },
  );
}

import 'dart:io';

import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

const double _sheetHeight = 300.0;
const double _viewportHeight = 600.0;

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('pili-mini-sheet-test-');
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
  });

  tearDown(() {
    GlassMotion.durationScale = 1.0;
  });

  Future<PersistentBottomSheetController> openInPlaceSheet(
    WidgetTester tester, {
    required Key sheetKey,
    bool enableDrag = true,
  }) async {
    final miniKey = GlobalKey<MiniScaffoldState>();
    late PersistentBottomSheetController sheet;
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: MiniScaffold(
            key: miniKey,
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () {
                    sheet = miniKey.currentState!.showBottomSheet(
                      (context) => Container(
                        key: sheetKey,
                        height: _sheetHeight,
                        color: const Color(0xFF224466),
                        alignment: Alignment.center,
                        child: const Text('in-place sheet'),
                      ),
                      enableDrag: enableDrag,
                    );
                  },
                  child: const Text('open in-place'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open in-place'));
    await tester.pump();
    expect(find.text('in-place sheet'), findsOneWidget);
    return sheet;
  }

  double sheetProgress(WidgetTester tester, Key sheetKey) {
    final top = tester.getTopLeft(find.byKey(sheetKey)).dy;
    return (_viewportHeight - top) / _sheetHeight;
  }

  testWidgets('in-place sheet rises and retracts on the shared popup springs', (
    tester,
  ) async {
    final sheetKey = GlobalKey();
    final sheet = await openInPlaceSheet(tester, sheetKey: sheetKey);

    // The sheet is a glass-aware subtree wrapped in the shader materialize
    // effect, so the rise never fades an ancestor opacity over the glass.
    expect(
      find.ancestor(
        of: find.byKey(sheetKey),
        matching: find.byType(GlassMaterializeTransition),
      ),
      findsOneWidget,
    );

    var elapsed = 0;
    for (final ms in [40, 80, 120, 160, 200, 240, 280, 320, 360]) {
      await tester.pump(Duration(milliseconds: ms - elapsed));
      elapsed = ms;
      expect(
        sheetProgress(tester, sheetKey),
        closeTo(MotionCurves.popupOpen.transform(ms / 400), 0.008),
        reason: 'in-place sheet open at ${ms}ms',
      );
    }

    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpAndSettle();
    expect(sheetProgress(tester, sheetKey), closeTo(1.0, 0.002));

    sheet.close();
    await tester.pump();
    final closedSheetKey = sheetKey;
    expect(find.byKey(closedSheetKey), findsOneWidget);

    elapsed = 0;
    for (final ms in [40, 80, 120, 160, 200, 240, 280, 320]) {
      await tester.pump(Duration(milliseconds: ms - elapsed));
      elapsed = ms;
      expect(
        sheetProgress(tester, closedSheetKey),
        closeTo(1.0 - MotionCurves.popupClose.transform(ms / 360), 0.008),
        reason: 'in-place sheet close at ${ms}ms',
      );
    }

    await tester.pumpAndSettle();
    expect(find.text('in-place sheet'), findsNothing);
  });

  testWidgets('non-draggable in-place sheet still slides on the same curves', (
    tester,
  ) async {
    final sheetKey = GlobalKey();
    final sheet = await openInPlaceSheet(
      tester,
      sheetKey: sheetKey,
      enableDrag: false,
    );

    // The old non-draggable branch used a raw Opacity fade, which left the
    // sheet at its resting position for the whole transition. It must now
    // travel like every other in-place sheet.
    await tester.pump(const Duration(milliseconds: 80));
    expect(
      sheetProgress(tester, sheetKey),
      closeTo(MotionCurves.popupOpen.transform(80 / 400), 0.008),
    );
    await tester.pump(const Duration(milliseconds: 80));
    expect(
      sheetProgress(tester, sheetKey),
      closeTo(MotionCurves.popupOpen.transform(160 / 400), 0.008),
    );

    await tester.pumpAndSettle();
    expect(sheetProgress(tester, sheetKey), closeTo(1.0, 0.002));

    sheet.close();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(
      sheetProgress(tester, sheetKey),
      closeTo(1.0 - MotionCurves.popupClose.transform(80 / 360), 0.008),
    );
    await tester.pumpAndSettle();
    expect(find.text('in-place sheet'), findsNothing);
  });

  testWidgets('drag release continues on the curve without a position jump', (
    tester,
  ) async {
    final sheetKey = GlobalKey();
    final sheet = await openInPlaceSheet(tester, sheetKey: sheetKey);
    await tester.pumpAndSettle();
    expect(sheetProgress(tester, sheetKey), closeTo(1.0, 0.002));

    // Pull the sheet down slowly from its top drag zone so it stays past the
    // close threshold but below a fling. On release it should spring back to
    // open from wherever the finger left it.
    final gesture = await tester.startGesture(const Offset(400, 310));
    await tester.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final dragged = sheetProgress(tester, sheetKey);
    expect(dragged, inExclusiveRange(0.5, 0.95));

    await gesture.up();
    await tester.pump();
    final released = sheetProgress(tester, sheetKey);
    // The finger's position is preserved at the hand-off from drag to spring.
    expect(released, closeTo(dragged, 0.01));

    await tester.pump(const Duration(milliseconds: 80));
    final enter = MotionCurves.popupOpen.transform(80 / 400);
    expect(
      sheetProgress(tester, sheetKey),
      closeTo(released + (1.0 - released) * enter, 0.012),
      reason: 'release-to-open should ease from the released position',
    );

    await tester.pumpAndSettle();
    expect(sheetProgress(tester, sheetKey), closeTo(1.0, 0.002));

    sheet.close();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'dragging past the close threshold retracts on the shared spring',
    (
      tester,
    ) async {
      final sheetKey = GlobalKey();
      await openInPlaceSheet(tester, sheetKey: sheetKey);
      await tester.pumpAndSettle();
      expect(sheetProgress(tester, sheetKey), closeTo(1.0, 0.002));

      // Pull slowly past halfway so the sheet commits to closing.
      final gesture = await tester.startGesture(const Offset(400, 310));
      await tester.pump(const Duration(milliseconds: 16));
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      final dragged = sheetProgress(tester, sheetKey);
      expect(dragged, inExclusiveRange(0.05, 0.5));

      await gesture.up();
      await tester.pump();
      final released = sheetProgress(tester, sheetKey);
      expect(released, closeTo(dragged, 0.01));

      var elapsed = 0;
      for (final ms in [40, 80, 120, 160]) {
        await tester.pump(Duration(milliseconds: ms - elapsed));
        elapsed = ms;
        final remaining = 1.0 - MotionCurves.popupClose.transform(ms / 360);
        expect(
          sheetProgress(tester, sheetKey),
          closeTo(released * remaining, 0.012),
          reason:
              'release-to-close should keep the shared close spring at ${ms}ms',
        );
      }

      await tester.pumpAndSettle();
      expect(find.text('in-place sheet'), findsNothing);
    },
  );
}

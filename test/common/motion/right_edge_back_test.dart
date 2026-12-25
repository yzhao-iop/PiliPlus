import 'dart:io';

import 'package:PiliPlus/common/motion/page_transition.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

const _codec = StandardMethodCodec();

Widget _page(String key, Color color) => SizedBox.expand(
  key: ValueKey(key),
  child: ColoredBox(color: color),
);

Future<void> _sendBack(
  WidgetTester tester,
  String method, [
  Map<String, Object?>? args,
]) async {
  final data = _codec.encodeMethodCall(MethodCall(method, args));
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/backgesture',
    data,
    (_) {},
  );
  await tester.pump();
}

void main() {
  late Directory tempDir;
  late Transition originalTransition;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('pili-back-edge-test-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put('enableGlassEffect', true);
    GlassEffect.initialized = true;
    originalTransition = Get.rootController.defaultTransition;
    Get.rootController.defaultTransition = Transition.native;
  });

  tearDownAll(() async {
    GlassEffect.initialized = false;
    Get.rootController.defaultTransition = originalTransition;
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(MotionRouter.resetForTest);
  tearDown(MotionRouter.resetForTest);

  Future<NavigatorState> pumpPages(WidgetTester tester) async {
    MotionRouter.install([
      GetPage(
        name: '/',
        page: () => _page('under', const Color(0xFFFF0000)),
      ),
      GetPage(
        name: '/b',
        page: () => _page('top', const Color(0xFF0000FF)),
      ),
    ]);
    await tester.pumpWidget(
      const MaterialApp(
        onGenerateRoute: MotionRouter.generateRoute,
        initialRoute: '/',
      ),
    );
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MotionRouter.generateRoute(const RouteSettings(name: '/b')));
    await tester.pumpAndSettle();
    return tester.state<NavigatorState>(find.byType(Navigator));
  }

  double pageDx(WidgetTester tester, String key) {
    final translate = find
        .ancestor(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(FractionalTranslation),
        )
        .first;
    return tester.widget<FractionalTranslation>(translate).translation.dx;
  }

  List<double> scrimAlphas(WidgetTester tester) => tester
      .widgetList<ColoredBox>(find.byType(ColoredBox))
      .where((box) => box.color.r == 0 && box.color.g == 0 && box.color.b == 0)
      .map((box) => box.color.a)
      .toList();

  const rightStart = <String, Object?>{
    'touchOffset': <double>[795.0, 300.0],
    'progress': 0.0,
    'swipeEdge': 1,
  };
  const leftStart = <String, Object?>{
    'touchOffset': <double>[5.0, 300.0],
    'progress': 0.0,
    'swipeEdge': 0,
  };

  Map<String, Object?> rightUpdate(double progress) => <String, Object?>{
    'x': 800.0 - progress * 795.0,
    'y': 300.0,
    'progress': progress,
    'swipeEdge': 1,
  };

  testWidgets(
    'right-edge return mirrors the page and parallax under the finger, '
    'cancels back, and does not dim the revealed page',
    (tester) async {
      await pumpPages(tester);
      expect(pageDx(tester, 'top'), closeTo(0.0, 1e-9));
      // While fully covered the underlying route is detached by the overlay;
      // it re-enters the tree as soon as the return starts revealing it.
      expect(find.byKey(const ValueKey('under')), findsNothing);

      await _sendBack(tester, 'startBackGesture', rightStart);
      await _sendBack(tester, 'updateBackGestureProgress', rightUpdate(.4));

      // Raw primary is 1 - 0.4 = 0.6. The top page travels left, while the
      // revealed page enters from the right with mirrored parallax.
      expect(pageDx(tester, 'top'), closeTo(-0.4, 1e-9));
      expect(pageDx(tester, 'under'), closeTo(0.28 * 0.6, 1e-9));
      expect(scrimAlphas(tester), everyElement(0.0));

      await _sendBack(tester, 'updateBackGestureProgress', rightUpdate(.7));
      expect(pageDx(tester, 'top'), closeTo(-0.7, 1e-9));
      expect(pageDx(tester, 'under'), closeTo(0.28 * 0.3, 1e-9));
      expect(scrimAlphas(tester), everyElement(0.0));

      // Pulling the finger back toward the right during the same return
      // increases raw progress again. The destination must stay just as
      // bright and fully painted: no scrim/clip latch toggling per reversal.
      await _sendBack(tester, 'updateBackGestureProgress', rightUpdate(.68));
      expect(pageDx(tester, 'top'), closeTo(-.68, 1e-9));
      expect(pageDx(tester, 'under'), closeTo(0.28 * .32, 1e-9));
      expect(scrimAlphas(tester), everyElement(0.0));
      await _sendBack(tester, 'updateBackGestureProgress', rightUpdate(.72));
      expect(pageDx(tester, 'top'), closeTo(-.72, 1e-9));
      expect(pageDx(tester, 'under'), closeTo(0.28 * .28, 1e-9));
      expect(scrimAlphas(tester), everyElement(0.0));
      await _sendBack(tester, 'updateBackGestureProgress', rightUpdate(.7));

      await _sendBack(tester, 'cancelBackGesture');
      await tester.pump(const Duration(milliseconds: 50));
      final settling = pageDx(tester, 'top');
      expect(settling, greaterThan(-0.7));
      expect(settling, lessThan(0.0));
      // A cancelled return keeps the destination undimmed while the covering
      // page settles back over it; the scrim is only hidden, never flashed.
      expect(scrimAlphas(tester), everyElement(0.0));
      await tester.pumpAndSettle();
      expect(pageDx(tester, 'top'), closeTo(0.0, 1e-9));
      expect(find.byKey(const ValueKey('under')), findsNothing);
      expect(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .userGestureInProgress,
        isFalse,
      );

      // An ordinary back press after the cancelled right-edge pull must use
      // the normal rightward exit again.
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(pageDx(tester, 'top'), greaterThan(0.0));
      expect(pageDx(tester, 'under'), lessThan(0.0));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('top')), findsNothing);
      expect(pageDx(tester, 'under'), closeTo(0.0, 1e-9));
    },
  );

  testWidgets('committed right-edge return continues left from the finger', (
    tester,
  ) async {
    await pumpPages(tester);
    await _sendBack(tester, 'startBackGesture', rightStart);
    await _sendBack(tester, 'updateBackGestureProgress', rightUpdate(.4));
    expect(pageDx(tester, 'top'), closeTo(-0.4, 1e-9));

    await _sendBack(tester, 'commitBackGesture');
    await tester.pump(const Duration(milliseconds: 16));
    final continued = pageDx(tester, 'top');
    expect(continued, lessThan(-0.4));
    expect(continued, greaterThan(-1.0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('top')), findsNothing);
    expect(pageDx(tester, 'under'), closeTo(0.0, 1e-9));
    expect(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .userGestureInProgress,
      isFalse,
    );
  });

  testWidgets('left-edge predictive return keeps its rightward follow', (
    tester,
  ) async {
    await pumpPages(tester);
    await _sendBack(tester, 'startBackGesture', leftStart);
    await _sendBack(tester, 'updateBackGestureProgress', <String, Object?>{
      'x': 5.0 + .4 * 795.0,
      'y': 300.0,
      'progress': .4,
      'swipeEdge': 0,
    });
    expect(pageDx(tester, 'top'), closeTo(.4, 1e-9));
    expect(pageDx(tester, 'under'), closeTo(-0.28 * .6, 1e-9));
    expect(scrimAlphas(tester), everyElement(0.0));
    await _sendBack(tester, 'commitBackGesture');
    await tester.pump(const Duration(milliseconds: 16));
    expect(pageDx(tester, 'top'), greaterThan(.4));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('top')), findsNothing);
  });
}

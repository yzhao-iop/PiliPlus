import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:PiliPlus/common/motion/page_transition.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

const Color _background = Color(0xFF00FF00);

/// The revealed page is red with no push scrim covering it.
void _expectPageRed(Color pixel) {
  expect(pixel.a, 1.0);
  expect(pixel.r, 1.0);
  expect(pixel.g, 0.0);
  expect(pixel.b, 0.0);
}

Widget _redPage() => const SizedBox.expand(
  child: ColoredBox(color: Color(0xFFFF0000)),
);

Widget _transparentMarkedPage() => const Opacity(
  opacity: 0,
  child: GlassAmbientBackground(),
);

Widget _transparentUnmarkedPage() => const SizedBox.expand(
  child: ColoredBox(color: Color(0x00000000)),
);

Future<Color> _pixelAt(
  WidgetTester tester,
  GlobalKey boundaryKey,
  int x,
  int y,
) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(boundaryKey),
  );
  final ui.Image? image = await tester.runAsync(
    () => boundary.toImage(pixelRatio: 1.0),
  );
  expect(image, isNotNull);
  final width = image!.width;
  final ByteData? data = await tester.runAsync<ByteData?>(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  );
  image.dispose();
  expect(data, isNotNull);
  final offset = (y * width + x) * 4;
  return Color.fromARGB(
    data!.getUint8(offset + 3),
    data.getUint8(offset),
    data.getUint8(offset + 1),
    data.getUint8(offset + 2),
  );
}

void main() {
  late Directory tempDir;
  late Transition originalTransition;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('pili-cover-clip-test-');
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

  Future<GlobalKey> pumpApp(
    WidgetTester tester, {
    required Widget nextPage,
  }) async {
    final boundaryKey = GlobalKey();
    MotionRouter.install([
      GetPage(name: '/', page: _redPage),
      GetPage(name: '/b', page: () => nextPage),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: MotionRouter.generateRoute,
        initialRoute: '/',
        builder: (context, child) => RepaintBoundary(
          key: boundaryKey,
          child: ColoredBox(color: _background, child: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return boundaryKey;
  }

  Future<void> openAndPop(WidgetTester tester) async {
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MotionRouter.generateRoute(const RouteSettings(name: '/b')));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
  }

  double nextRouteDx(WidgetTester tester) {
    return tester
        .widgetList<FractionalTranslation>(find.byType(FractionalTranslation))
        .map((widget) => widget.translation.dx)
        .reduce(math.max);
  }

  testWidgets('skips the fully covered page but repaints it whole on return', (
    tester,
  ) async {
    final boundaryKey = await pumpApp(
      tester,
      nextPage: _transparentMarkedPage(),
    );
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;

    // Fully covered before the pop starts: the outgoing page paints nothing.
    await openAndPop(tester);
    expect(
      await _pixelAt(tester, boundaryKey, (width / 2).round(), 300),
      _background,
    );

    // Mid pop the revealed page must be painted in full. Clipping it to the
    // departing page's edge leaves a backdrop-coloured strip wherever that
    // page is transparent or late to paint (the grey-mask regression).
    await tester.pump(const Duration(milliseconds: 120));
    final edge = nextRouteDx(tester) * width;
    expect(edge, greaterThan(40.0));
    expect(edge, lessThan(width - 120.0));
    final visibleX = math.min(width - 40.0, edge - 40.0).round();
    final coveredX = math.min(width - 8.0, edge + 24.0).round();
    if (visibleX < edge) {
      _expectPageRed(await _pixelAt(tester, boundaryKey, visibleX, 300));
    }
    _expectPageRed(await _pixelAt(tester, boundaryKey, coveredX, 300));

    // A completed pop paints the whole page again.
    await tester.pumpAndSettle();
    _expectPageRed(
      await _pixelAt(tester, boundaryKey, (width - 8).round(), 300),
    );
  });

  testWidgets('leaves pages under unmarked routes unclipped', (tester) async {
    final boundaryKey = await pumpApp(
      tester,
      nextPage: _transparentUnmarkedPage(),
    );
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    await openAndPop(tester);
    await tester.pump(const Duration(milliseconds: 120));
    final edge = nextRouteDx(tester) * width;
    final coveredX = math.min(width - 40.0, edge + 24.0).round();
    _expectPageRed(await _pixelAt(tester, boundaryKey, coveredX, 300));
  });
}

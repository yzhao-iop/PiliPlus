import 'dart:io';

import 'package:PiliPlus/common/widgets/glass_popup_menu.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/video_popup_menu.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _FakeOwner extends BaseOwner {
  _FakeOwner() {
    mid = 1;
    name = 'tester';
  }
}

class _FakeStat extends BaseStat {
  _FakeStat() {
    view = 10;
    like = 1;
    danmu = 1;
  }
}

class _FakeVideo extends BaseSimpleVideoItemModel {
  _FakeVideo() {
    title = 'fake';
    owner = _FakeOwner();
    stat = _FakeStat();
  }
}

Widget _slot({required Widget child}) {
  return MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 29, height: 29, child: child),
      ),
    ),
  );
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('pili-glass-menu-test-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put('enableGlassEffect', true);
    // The menu's label depends on this observable; seed it so the static
    // initializer does not reach into the unopened accounts box.
    MineController.anonymity = RxBool(false);
    GlassEffect.initialized = true;
  });

  tearDownAll(() async {
    GlassEffect.initialized = false;
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  group('GlassEffect', () {
    test('keeps glass surfaces on the unified premium tier', () {
      const surface = GlassSurface(child: SizedBox.shrink());
      expect(surface.quality, GlassEffect.quality);
      expect(GlassEffect.quality.name, 'premium');
    });

    testWidgets('scales refraction with opacity ratio and strength', (
      tester,
    ) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.light),
          home: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(glassOverlaySettings(ctx).refractiveIndex, closeTo(1.24, 1e-6));

      await tester.runAsync(() async {
        await GStorage.setting.put('glassOpacity', 0.5);
        await GStorage.setting.put('glassRefraction', 0.5);
      });
      // opacity 0.5 × strength 0.5 = 0.25 of the preset's 0.24 excess.
      expect(
        glassOverlaySettings(ctx).refractiveIndex,
        closeTo(1.0 + 0.24 * 0.25, 1e-6),
      );

      await tester.runAsync(() async {
        await GStorage.setting.delete('glassOpacity');
        await GStorage.setting.delete('glassRefraction');
      });
      GlassEffect.previewOpacity = null;
      GlassEffect.previewRefraction = null;
    });
  });

  group('VideoPopupMenu', () {
    testWidgets('keeps the three-dot trigger when glass is active', (
      tester,
    ) async {
      await tester.pumpWidget(
        _slot(child: VideoPopupMenu(iconSize: 17, videoItem: _FakeVideo())),
      );
      await tester.pump(const Duration(milliseconds: 50));

      // GetX throws when an Obx closure reads no observable; the registered
      // regression rendered an error box in the 29x29 slot instead of the icon.
      expect(tester.takeException(), isNull);
      expect(find.byType(ErrorWidget), findsNothing);
      expect(find.byIcon(Icons.more_vert_outlined), findsOneWidget);
    });
  });

  group('GlassPopupMenuButton', () {
    testWidgets('keeps its icon and tooltip target', (tester) async {
      await tester.pumpWidget(
        _slot(
          child: GlassPopupMenuButton<void>(
            tooltip: '更多',
            icon: const Icon(Icons.more_vert_outlined, size: 17),
            itemBuilder: (context) => const [
              PopupMenuItem<void>(child: Text('测试')),
            ],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);
      expect(find.byType(ErrorWidget), findsNothing);
      expect(find.byIcon(Icons.more_vert_outlined), findsOneWidget);
    });

    testWidgets('system back closes the open menu and keeps the page', (
      tester,
    ) async {
      await tester.pumpWidget(
        _slot(
          child: GlassPopupMenuButton<void>(
            tooltip: '更多',
            icon: const Icon(Icons.more_vert_outlined, size: 17),
            itemBuilder: (context) => const [
              PopupMenuItem<void>(child: Text('测试')),
            ],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byIcon(Icons.more_vert_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('测试'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));

      expect(find.text('测试'), findsNothing);
      expect(find.byType(Scaffold), findsOneWidget);
    });
  });
}

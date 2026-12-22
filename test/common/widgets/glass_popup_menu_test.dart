import 'dart:io';

import 'package:PiliPlus/common/widgets/glass_popup_menu.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/video_popup_menu.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:PiliPlus/pages/setting/widgets/normal_item.dart';
import 'package:PiliPlus/pages/setting/widgets/switch_item.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassMenuItem, GlassMenu, GlassMenuController, GlassOverlayPresence;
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

class _MenuProbe extends StatefulWidget {
  const _MenuProbe({required this.onInit, required this.onDispose});

  final VoidCallback onInit;
  final VoidCallback onDispose;

  @override
  State<_MenuProbe> createState() => _MenuProbeState();
}

class _MenuProbeState extends State<_MenuProbe> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 12,
    child: ColoredBox(color: Color(0xFFABCDEF)),
  );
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

    testWidgets('applies opacity, frost and refraction independently', (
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
      expect(glassOverlaySettings(ctx).thickness, 40);

      await tester.runAsync(() async {
        await GStorage.setting.put('glassOpacity', 0.5);
        await GStorage.setting.put('glassRefraction', 0.5);
      });
      // Refraction follows its own slider, independent of opacity; opacity
      // only thins the tint.
      expect(
        glassOverlaySettings(ctx).refractiveIndex,
        closeTo(1.0 + 0.24 * 0.5, 1e-6),
      );
      expect(
        glassOverlaySettings(ctx).glassColor.a,
        closeTo(0x87 / 255 * 0.5, 1e-3),
      );

      await tester.runAsync(() async {
        await GStorage.setting.put('glassFrost', 0.0);
      });
      // No frost at all: the shader takes its clear refraction path.
      expect(glassOverlaySettings(ctx).frost, 0);
      expect(glassOverlaySettings(ctx).frostOpacity, 0);
      expect(glassOverlaySettings(ctx).chromaticAberration, greaterThan(0));

      await tester.runAsync(() async {
        await GStorage.setting.put('glassFrost', 0.5);
      });
      // 0.5 sits on the light preset baseline; it is nudged off so the
      // large-platter ramp cannot switch to the full-cloud fast path.
      final halfway = glassOverlaySettings(ctx);
      expect(halfway.frostOpacity, closeTo(0.494, 1e-6));
      expect(halfway.frostClamp, closeTo(0.4 * 0.5, 1e-6));
      expect(halfway.frost, 8);

      await tester.runAsync(() async {
        await GStorage.setting.delete('glassOpacity');
        await GStorage.setting.delete('glassFrost');
        await GStorage.setting.delete('glassRefraction');
      });
      GlassEffect.previewOpacity = null;
      GlassEffect.previewFrost = null;
      GlassEffect.previewRefraction = null;
      GlassEffect.notifyChanged();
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
    testWidgets('route transition does not rebuild menu items', (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      var itemBuilds = 0;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: Scaffold(
            body: GlassPopupMenuButton<void>(
              tooltip: '更多',
              icon: const Icon(Icons.more_vert_outlined, size: 17),
              itemBuilder: (context) {
                itemBuilds++;
                return const [PopupMenuItem<void>(child: Text('测试'))];
              },
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(itemBuilds, 1);

      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('next')),
        ),
      );
      await tester.pumpAndSettle();
      expect(itemBuilds, 1);

      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(itemBuilds, 1);
    });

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
      expect(GlassOverlayPresence.hasOverlay, isTrue);

      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));

      expect(find.text('测试'), findsNothing);
      expect(find.byType(Scaffold), findsOneWidget);
      expect(GlassOverlayPresence.hasOverlay, isFalse);
    });

    testWidgets('menu keeps item state through barrier and close', (
      tester,
    ) async {
      var inits = 0;
      var disposes = 0;
      final controller = GlassMenuController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: GlassMenu(
                controller: controller,
                trigger: const SizedBox(
                  key: ValueKey('menu-trigger'),
                  width: 34,
                  height: 34,
                  child: ColoredBox(color: Color(0xFF123456)),
                ),
                items: [
                  GlassMenuItem(
                    title: '测试',
                    onTap: () {},
                    trailing: _MenuProbe(
                      onInit: () => inits++,
                      onDispose: () => disposes++,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      controller.open();
      await tester.pump();
      var sawItem = false;
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.byType(_MenuProbe).evaluate().isNotEmpty) {
          sawItem = true;
          expect(inits, 1, reason: 'item recreated at open frame $i');
          expect(disposes, 0, reason: 'item disposed at open frame $i');
        }
      }
      expect(sawItem, isTrue);
      expect(find.byType(_MenuProbe), findsOneWidget);

      controller.close();
      await tester.pump();
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.byType(_MenuProbe).evaluate().isNotEmpty) {
          expect(inits, 1, reason: 'item recreated at close frame $i');
          expect(disposes, 0, reason: 'item disposed at close frame $i');
        }
        if (disposes == 1) break;
      }
      expect(inits, 1);
      expect(disposes, 1);
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.byType(_MenuProbe), findsNothing);
    });

    testWidgets('reuses measured label widths across menu builds', (
      tester,
    ) async {
      resetGlassMenuTextMeasure();
      late List<GlassMenuLayout> layouts;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              List<PopupMenuEntry<int>> entries() => const [
                PopupMenuItem(value: 1, child: Text('复制BV号')),
                PopupMenuItem(value: 2, child: Text('稍后再看')),
              ];
              layouts = [
                buildGlassMenu<int>(context, entries(), onSelected: (_) {}),
                buildGlassMenu<int>(context, entries(), onSelected: (_) {}),
              ];
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(layouts[0].width, layouts[1].width);
      expect(layouts[0].items.length, 2);
      // Each distinct label is shaped once; the wrap check and the second
      // menu build reuse the cached width.
      expect(glassMenuTextMeasureCount, 2);
    });
  });

  group('settings row popovers', () {
    Future<void> pushPopoverPage(WidgetTester tester, Widget body) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(body: body),
                    ),
                  ),
                  child: const Text('open page'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open page'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('system back closes a NormalItem popover, not the page', (
      tester,
    ) async {
      await pushPopoverPage(
        tester,
        NormalItem(
          title: '行设置',
          leading: const Icon(Icons.tune),
          popoverBuilder: (context, close, setState) => const Text('行弹层内容'),
        ),
      );
      expect(find.text('行设置'), findsOneWidget);

      await tester.tap(find.text('行设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('行弹层内容'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));

      expect(find.text('行弹层内容'), findsNothing);
      expect(find.text('行设置'), findsOneWidget);
    });

    testWidgets('system back closes a SetSwitchItem popover, not the page', (
      tester,
    ) async {
      await pushPopoverPage(
        tester,
        SetSwitchItem(
          title: '开关设置',
          setKey: 'glassPopoverBackTest',
          onTap: (_) {},
          popoverBuilder: (context, close, setState) => const Text('开关弹层内容'),
        ),
      );
      expect(find.text('开关设置'), findsOneWidget);

      await tester.tap(find.text('开关设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('开关弹层内容'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));

      expect(find.text('开关弹层内容'), findsNothing);
      expect(find.text('开关设置'), findsOneWidget);
    });
  });
}

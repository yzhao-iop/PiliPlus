import 'dart:io';

import 'package:PiliPlus/common/widgets/glass_popover_trigger.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Probe extends StatefulWidget {
  const _Probe({required this.onInit, required this.onDispose, this.child});

  final VoidCallback onInit;
  final VoidCallback onDispose;
  final Widget? child;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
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
  Widget build(BuildContext context) => widget.child ?? const SizedBox.expand();
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('pili-glass-popover-life-');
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

  Widget buildPopover({
    required VoidCallback onInit,
    required VoidCallback onDispose,
  }) {
    return MaterialApp(
      home: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: GlassPopoverTrigger(
              width: 300,
              height: 520,
              contentBuilder: (context, close) => _Probe(
                onInit: onInit,
                onDispose: onDispose,
                child: Stack(
                  children: [
                    const SizedBox.expand(
                      child: ColoredBox(color: Color(0xFFABCDEF)),
                    ),
                    Align(
                      alignment: Alignment.topLeft,
                      child: GestureDetector(
                        key: const ValueKey('probe-close'),
                        behavior: HitTestBehavior.opaque,
                        onTap: close,
                        child: const SizedBox(width: 48, height: 48),
                      ),
                    ),
                  ],
                ),
              ),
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
          ),
        ),
      ),
    );
  }

  testWidgets('content state survives open barrier and close blur', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2376);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    var inits = 0;
    var disposes = 0;
    var sawOpenContent = false;

    await tester.pumpWidget(
      buildPopover(
        onInit: () => inits++,
        onDispose: () => disposes++,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('trigger')));
    await tester.pump();
    // Step through the open morph: the barrier is inserted once clampedValue
    // passes 0.3, and the content subtree must keep its element and State.
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (find.byKey(const ValueKey('probe-close')).evaluate().isNotEmpty) {
        sawOpenContent = true;
        expect(inits, 1, reason: 'content recreated at open frame $i');
        expect(disposes, 0, reason: 'content disposed at open frame $i');
      }
    }
    expect(sawOpenContent, isTrue);
    expect(find.byKey(const ValueKey('probe-close')), findsOneWidget);

    // The close blur ramps in above the content; its State must stay alive
    // until the content itself fades out at the end of the close.
    await tester.tap(find.byKey(const ValueKey('probe-close')));
    await tester.pump();
    var sawCloseContent = false;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (find.byKey(const ValueKey('probe-close')).evaluate().isNotEmpty) {
        sawCloseContent = true;
        expect(inits, 1, reason: 'content recreated at close frame $i');
        expect(disposes, 0, reason: 'content disposed at close frame $i');
      }
      if (disposes == 1) break;
    }
    expect(sawCloseContent, isTrue);
    expect(inits, 1);
    expect(disposes, 1);
    await tester.pump(const Duration(milliseconds: 800));
    expect(inits, 1);
  });

  testWidgets(
    'close keeps the keyboard-clamped layout while the keyboard hides',
    (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2376);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      var inits = 0;
      var disposes = 0;

      await tester.pumpWidget(
        buildPopover(
          onInit: () => inits++,
          onDispose: () => disposes++,
        ),
      );

      await tester.tap(find.byKey(const ValueKey('trigger')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(tester.getSize(find.byType(_Probe)).height, 520);

      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getSize(find.byType(_Probe)).height, 468);

      await tester.tap(find.byKey(const ValueKey('probe-close')));
      await tester.pump();
      // The keyboard slides away during the close. The closing card must keep
      // the inset it started from instead of retargeting to 520 mid-collapse.
      tester.view.viewInsets = FakeViewPadding.zero;
      var sawClosing = false;
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.byType(_Probe).evaluate().isNotEmpty) {
          sawClosing = true;
          expect(
            tester.getSize(find.byType(_Probe)).height,
            468,
            reason: 'closing card retargeted at frame $i',
          );
          expect(inits, 1);
          expect(disposes, 0);
        }
        if (disposes == 1) break;
      }
      expect(sawClosing, isTrue);
      await tester.pump(const Duration(milliseconds: 800));

      // The next open reads the live keyboard inset again.
      await tester.tap(find.byKey(const ValueKey('trigger')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(inits, 2);
      expect(tester.getSize(find.byType(_Probe)).height, 520);
      await tester.pump(const Duration(milliseconds: 500));
    },
  );
}

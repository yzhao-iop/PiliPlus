import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<Uint8List> _capture(WidgetTester tester, Key key) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(key),
  );
  final image = await tester.runAsync(
    () => boundary.toImage(pixelRatio: 2.0),
  );
  expect(image, isNotNull);
  final data = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
  );
  image!.dispose();
  expect(data, isNotNull);
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('useInk paints the chip on the ancestor Material', (
    tester,
  ) async {
    final taps = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Material(
            type: MaterialType.transparency,
            child: Center(
              child: SearchText(
                text: '历史记录',
                useInk: true,
                onTap: taps.add,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      find.descendant(
        of: find.byType(SearchText),
        matching: find.byType(Material),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(SearchText),
        matching: find.byType(Ink),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(SearchText),
        matching: find.byType(InkWell),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byType(SearchText));
    expect(taps, ['历史记录']);
  });

  testWidgets('useInk matches the per-chip Material pixels', (tester) async {
    const oldKey = ValueKey('chip_old');
    const inkKey = ValueKey('chip_ink');
    Widget chip(Key key, {required bool useInk}) => RepaintBoundary(
      key: key,
      child: ColoredBox(
        color: const Color(0xFFFFFFFF),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: useInk
              ? Material(
                  type: MaterialType.transparency,
                  child: SearchText(
                    text: '白银之城',
                    useInk: true,
                    height: 1,
                    maxLines: 1,
                    fontSize: 14,
                    overflow: .ellipsis,
                    padding: const .fromLTRB(11, 8, 11, 0),
                    onTap: (_) {},
                  ),
                )
              : SearchText(
                  text: '白银之城',
                  height: 1,
                  maxLines: 1,
                  fontSize: 14,
                  overflow: .ellipsis,
                  padding: const .fromLTRB(11, 8, 11, 0),
                  onTap: (_) {},
                ),
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                chip(oldKey, useInk: false),
                chip(inkKey, useInk: true),
              ],
            ),
          ),
        ),
      ),
    );

    final oldBytes = await _capture(tester, oldKey);
    final inkBytes = await _capture(tester, inkKey);
    expect(inkBytes.length, oldBytes.length);
    expect(inkBytes, orderedEquals(oldBytes));
  });

  testWidgets('useInk tracks scrolling like per-chip Material', (
    tester,
  ) async {
    const oldKey = ValueKey('list_old');
    const inkKey = ValueKey('list_ink');
    final oldScroll = ScrollController();
    final inkScroll = ScrollController();
    addTearDown(oldScroll.dispose);
    addTearDown(inkScroll.dispose);
    final words = [for (var i = 0; i < 12; i++) '历史记录 $i'];
    Widget list(ScrollController controller) => SizedBox(
      width: 160,
      height: 120,
      child: ListView(
        controller: controller,
        padding: const EdgeInsets.all(4),
        physics: const ClampingScrollPhysics(),
        children: [
          for (final word in words)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SearchText(
                  text: word,
                  useInk: true,
                  height: 1,
                  maxLines: 1,
                  fontSize: 14,
                  overflow: .ellipsis,
                ),
              ),
            ),
        ],
      ),
    );
    Widget oldList(ScrollController controller) => SizedBox(
      width: 160,
      height: 120,
      child: ListView(
        controller: controller,
        padding: const EdgeInsets.all(4),
        physics: const ClampingScrollPhysics(),
        children: [
          for (final word in words)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SearchText(
                  text: word,
                  height: 1,
                  maxLines: 1,
                  fontSize: 14,
                  overflow: .ellipsis,
                  useInk: false,
                ),
              ),
            ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RepaintBoundary(
                  key: oldKey,
                  child: ColoredBox(
                    color: const Color(0xFFFFFFFF),
                    child: oldList(oldScroll),
                  ),
                ),
                RepaintBoundary(
                  key: inkKey,
                  child: ColoredBox(
                    color: const Color(0xFFFFFFFF),
                    child: Material(
                      type: MaterialType.transparency,
                      child: list(inkScroll),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    oldScroll.jumpTo(37);
    inkScroll.jumpTo(37);
    await tester.pump();

    final oldBytes = await _capture(tester, oldKey);
    final inkBytes = await _capture(tester, inkKey);
    expect(inkBytes.length, oldBytes.length);
    expect(inkBytes, orderedEquals(oldBytes));
  });
}

import 'dart:io';

import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/rendering.dart' show BackdropKey, RenderBackdropFilter;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('pili-glass-badge-test-');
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

  group('GlassCoverBadge', () {
    testWidgets('joins the enclosing BackdropGroup with one shared filter', (
      tester,
    ) async {
      final groupKey = BackdropKey();
      await tester.pumpWidget(
        MaterialApp(
          home: BackdropGroup(
            backdropKey: groupKey,
            child: const Stack(
              children: [
                GlassCoverBadge(text: '01:00', isStack: false),
                GlassCoverBadge(text: '02:00', isStack: false),
              ],
            ),
          ),
        ),
      );

      final filters = tester
          .renderObjectList<RenderBackdropFilter>(
            find.byType(BackdropFilter),
          )
          .toList();
      expect(filters, hasLength(2));
      for (final filter in filters) {
        expect(filter.backdropKey, same(groupKey));
      }
      expect(
        filters[1].filterConfig.filter,
        same(filters[0].filterConfig.filter),
      );
    });

    testWidgets('falls back to an ungrouped blur without BackdropGroup', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Stack(
            children: [
              GlassCoverBadge(text: '01:00', isStack: false),
            ],
          ),
        ),
      );

      final filter = tester.renderObject<RenderBackdropFilter>(
        find.byType(BackdropFilter),
      );
      expect(filter.backdropKey, isNull);
    });
  });
}

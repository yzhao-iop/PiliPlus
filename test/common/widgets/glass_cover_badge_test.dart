import 'dart:io';
import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/rendering.dart'
    show BackdropKey, RenderBackdropFilter, RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _SolidImageProvider extends ImageProvider<_SolidImageProvider> {
  const _SolidImageProvider(this.image);

  final ui.Image image;

  @override
  Future<_SolidImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _SolidImageProvider key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    SynchronousFuture(ImageInfo(image: image)),
  );
}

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
    testWidgets('never joins an enclosing BackdropGroup', (tester) async {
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
        expect(filter.backdropKey, isNull);
      }
      expect(
        filters[1].filterConfig.filter,
        same(filters[0].filterConfig.filter),
      );
    });

    testWidgets('frosts its own cover locally without a backdrop pass', (
      tester,
    ) async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
        ..drawRect(
          const Rect.fromLTWH(0, 0, 16, 18),
          Paint()..color = Colors.red,
        )
        ..drawRect(
          const Rect.fromLTWH(16, 0, 16, 18),
          Paint()..color = Colors.blue,
        );
      final image = recorder.endRecording().toImageSync(32, 18);
      addTearDown(image.dispose);
      final boundaryKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: boundaryKey,
              child: SizedBox(
                width: 160,
                height: 90,
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: ColoredBox(color: Colors.white),
                    ),
                    GlassCoverBadge(
                      text: '01:00',
                      right: 7,
                      bottom: 6,
                      coverSrc: 'https://example.com/cover.jpg',
                      coverWidth: 160,
                      coverHeight: 90,
                      coverImage: _SolidImageProvider(image),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(BackdropFilter), findsNothing);
      final paint = find.descendant(
        of: find.byType(GlassCoverBadge),
        matching: find.byType(CustomPaint),
      );
      expect(paint, findsOneWidget);
      expect(tester.takeException(), isNull);

      final rect = tester.getRect(paint);
      final boundaryRect = tester.getRect(find.byKey(boundaryKey));
      final local = rect.shift(-boundaryRect.topLeft);
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final rendered = await tester.runAsync(boundary.toImage);
      final bytes = await tester.runAsync(
        () => rendered!.toByteData(format: ui.ImageByteFormat.rawRgba),
      );
      expect(bytes, isNotNull);
      final pixels = bytes!.buffer.asUint8List();
      var redSum = 0;
      var blueSum = 0;
      var count = 0;
      for (var y = local.top.ceil(); y < local.bottom.floor(); y++) {
        for (var x = local.left.ceil(); x < local.right.floor(); x++) {
          final i = (y * 160 + x) * 4;
          redSum += pixels[i];
          blueSum += pixels[i + 2];
          count++;
        }
      }
      expect(count, greaterThan(0));
      // The badge sits on the cover's blue half, so its local frost must pick
      // up that half rather than the white page or the red side.
      expect(blueSum / count, greaterThan(redSum / count + 30));
    });

    testWidgets('renders the plain badge while glass is off', (tester) async {
      GlassEffect.initialized = false;
      GlassEffect.notifyActiveChanged();
      addTearDown(() {
        GlassEffect.initialized = true;
        GlassEffect.notifyActiveChanged();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Stack(
            children: [
              GlassCoverBadge(
                text: '01:00',
                right: 7,
                bottom: 6,
                coverSrc: 'https://example.com/cover.jpg',
                coverWidth: 160,
                coverHeight: 90,
              ),
            ],
          ),
        ),
      );

      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('01:00'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(GlassCoverBadge),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );
    });
  });
}

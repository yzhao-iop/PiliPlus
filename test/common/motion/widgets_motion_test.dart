import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:PiliPlus/common/widgets/loading_widget/m3e_loading_indicator.dart';
import 'package:PiliPlus/common/widgets/marquee.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _skeletonApp({required bool disableAnimations}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: const Center(
        child: Skeleton(
          child: SizedBox(key: ValueKey('sk'), width: 120, height: 20),
        ),
      ),
    ),
  );
}

Widget _indicatorApp({
  required bool disableAnimations,
  bool tickerEnabled = true,
}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: TickerMode(
        enabled: tickerEnabled,
        child: const Center(child: M3ELoadingIndicator()),
      ),
    ),
  );
}

Widget _marqueeHost({required bool disableAnimations}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: const Directionality(
      textDirection: TextDirection.ltr,
      child: DefaultTextStyle(
        style: TextStyle(fontSize: 14),
        child: Center(
          child: SizedBox(
            width: 60,
            child: MarqueeText(
              'a very long scrolling marquee title',
              style: TextStyle(fontSize: 14),
            ),
          ),
        ),
      ),
    ),
  );
}

Finder _m3eAnimated() => find.descendant(
  of: find.byType(M3ELoadingIndicator),
  matching: find.byType(AnimatedBuilder),
);

void main() {
  group('Skeleton', () {
    testWidgets('animates only while active and respawns after pause',
        (tester) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      await tester.pumpWidget(_skeletonApp(disableAnimations: false));
      expect(find.byType(ShaderMask), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.hasScheduledFrame, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });

    testWidgets('drops the shader and ticker under reduced motion',
        (tester) async {
      await tester.pumpWidget(_skeletonApp(disableAnimations: true));
      expect(find.byKey(const ValueKey('sk')), findsOneWidget);
      expect(find.byType(ShaderMask), findsNothing);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pumpWidget(_skeletonApp(disableAnimations: false));
      expect(find.byType(ShaderMask), findsOneWidget);

      await tester.pumpWidget(_skeletonApp(disableAnimations: true));
      expect(find.byKey(const ValueKey('sk')), findsOneWidget);
      expect(find.byType(ShaderMask), findsNothing);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('M3ELoadingIndicator', () {
    testWidgets('pauses when ticker mode is disabled', (tester) async {
      await tester.pumpWidget(_indicatorApp(disableAnimations: false));
      expect(_m3eAnimated(), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.hasScheduledFrame, isTrue);

      await tester.pumpWidget(
        _indicatorApp(disableAnimations: false, tickerEnabled: false),
      );
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pumpWidget(_indicatorApp(disableAnimations: false));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.hasScheduledFrame, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders a static indicator under reduced motion',
        (tester) async {
      await tester.pumpWidget(_indicatorApp(disableAnimations: true));
      expect(_m3eAnimated(), findsNothing);
      expect(find.byType(RawM3ELoadingIndicator), findsOneWidget);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pumpWidget(_indicatorApp(disableAnimations: false));
      expect(_m3eAnimated(), findsOneWidget);

      await tester.pumpWidget(_indicatorApp(disableAnimations: true));
      expect(_m3eAnimated(), findsNothing);
      expect(find.byType(RawM3ELoadingIndicator), findsOneWidget);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('Marquee', () {
    testWidgets('parks its ticker under reduced motion and resumes after',
        (tester) async {
      await tester.pumpWidget(_marqueeHost(disableAnimations: true));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pumpWidget(_marqueeHost(disableAnimations: false));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.hasScheduledFrame, isTrue);

      await tester.pumpWidget(_marqueeHost(disableAnimations: true));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('disposes its ticker cleanly', (tester) async {
      await tester.pumpWidget(_marqueeHost(disableAnimations: false));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}

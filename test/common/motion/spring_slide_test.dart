import 'package:PiliPlus/common/motion/spring_slide.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  @override
  Widget build(BuildContext context) => const SizedBox(width: 80, height: 40);
}

Widget _host(bool visible, {bool disableAnimations = false}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topCenter,
        child: SpringSlide(
          visible: visible,
          spring: Springs.snappy,
          child: const _Counter(),
        ),
      ),
    ),
  );
}

Offset _translation(WidgetTester tester) {
  final widget = tester.widget<FractionalTranslation>(
    find.byType(FractionalTranslation),
  );
  return widget.translation;
}

void main() {
  testWidgets('slides between hidden and visible with a spring', (
    tester,
  ) async {
    await tester.pumpWidget(_host(false));
    expect(_translation(tester), const Offset(0, 1));
    final state = tester.state<_CounterState>(find.byType(_Counter));

    await tester.pumpWidget(_host(true));
    final positionAtStart = _translation(tester).dy;
    expect(positionAtStart, inInclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 50));
    expect(_translation(tester).dy, inExclusiveRange(0, 1));

    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 8),
    );
    expect(_translation(tester).dy, closeTo(0, .005));
    expect(
      identical(state, tester.state<_CounterState>(find.byType(_Counter))),
      isTrue,
    );

    // Retarget mid-flight keeps the child mounted and settles hidden.
    await tester.pumpWidget(_host(false));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pumpWidget(_host(true));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pumpWidget(_host(false));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 8),
    );
    expect(_translation(tester).dy, closeTo(1, .01));
  });

  testWidgets('hideSpring slows dismissal when provided', (tester) async {
    Widget host(bool visible, MotionSpring? hideSpring) {
      return MediaQuery(
        data: const MediaQueryData(),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topCenter,
            child: SpringSlide(
              visible: visible,
              spring: Springs.snappy,
              hideSpring: hideSpring,
              child: const _Counter(),
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(host(true, Springs.smooth));
    await tester.pumpWidget(host(false, Springs.smooth));
    await tester.pump(const Duration(milliseconds: 60));
    final slowHide = _translation(tester).dy;

    await tester.pumpWidget(host(true, Springs.snappy));
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.pumpWidget(host(false, Springs.snappy));
    await tester.pump(const Duration(milliseconds: 60));
    final fastHide = _translation(tester).dy;

    expect(slowHide, lessThan(fastHide));
  });

  testWidgets('returns a static child when motion is reduced', (tester) async {
    await tester.pumpWidget(_host(true, disableAnimations: true));
    expect(find.byType(FractionalTranslation), findsNothing);
    expect(find.byType(AnimatedBuilder), findsNothing);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(_host(false, disableAnimations: true));
    expect(find.byType(FractionalTranslation), findsOneWidget);
    expect(_translation(tester), const Offset(0, 1));
    expect(find.byType(AnimatedBuilder), findsNothing);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('follows a scroll-driven target slower on dismissal', (
    tester,
  ) async {
    Widget host(double target, {bool disableAnimations = false}) {
      return MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topCenter,
            child: SpringFractionalTranslation(
              target: target,
              spring: Springs.snappy,
              hideSpring: Springs.smooth,
              child: const _Counter(),
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(host(0));
    expect(_translation(tester), Offset.zero);
    final state = tester.state<_CounterState>(find.byType(_Counter));

    await tester.pumpWidget(host(1));
    await tester.pump(const Duration(milliseconds: 60));
    final hideProgress = _translation(tester).dy;
    expect(hideProgress, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(_translation(tester).dy, closeTo(1, .01));

    // Returning to rest is quicker than leaving, and never overshoots past
    // the resting edge.
    await tester.pumpWidget(host(0));
    await tester.pump(const Duration(milliseconds: 60));
    final showProgress = 1 - _translation(tester).dy;
    expect(showProgress, greaterThan(hideProgress));
    await tester.pumpAndSettle();
    expect(_translation(tester).dy, closeTo(0, .005));

    // A partial scroll offset settles at that fraction, not at an edge.
    await tester.pumpWidget(host(.4));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pumpAndSettle();
    expect(_translation(tester).dy, closeTo(.4, .01));
    expect(
      identical(state, tester.state<_CounterState>(find.byType(_Counter))),
      isTrue,
    );

    await tester.pumpWidget(host(0));
    await tester.pumpWidget(host(1));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('fractional follower snaps when motion is reduced', (
    tester,
  ) async {
    Widget host(double target) {
      return MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topCenter,
            child: SpringFractionalTranslation(
              target: target,
              child: const _Counter(),
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(host(0));
    expect(find.byType(AnimatedBuilder), findsNothing);
    expect(_translation(tester), Offset.zero);
    await tester.pumpWidget(host(1));
    expect(_translation(tester), const Offset(0, 1));
    expect(find.byType(AnimatedBuilder), findsNothing);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('disposes cleanly mid-flight', (tester) async {
    await tester.pumpWidget(_host(false));
    await tester.pumpWidget(_host(true));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

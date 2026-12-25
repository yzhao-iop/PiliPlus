import 'package:PiliPlus/common/motion/page_transition.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_bottom_sheet.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart' show GlassEffect;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class _PredictiveRoute extends PageRoute<void> {
  _PredictiveRoute({required this.builder})
    : super(settings: const RouteSettings());

  final WidgetBuilder builder;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 300);

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return GlassSpringPageTransition(
      route: this,
      primaryAnimation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

class _TransitionHost extends StatefulWidget {
  const _TransitionHost({
    required this.child,
    this.initialValue = 1.0,
    this.secondaryValue,
  });

  final Widget Function(
    AnimationController controller,
    Animation<double> secondary,
  )
  child;
  final double initialValue;
  final double? secondaryValue;

  @override
  State<_TransitionHost> createState() => _TransitionHostState();
}

class _TransitionHostState extends State<_TransitionHost>
    with TickerProviderStateMixin {
  late final AnimationController _primary = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: widget.initialValue,
  );
  AnimationController? _secondary;

  @override
  void initState() {
    super.initState();
    final secondaryValue = widget.secondaryValue;
    if (secondaryValue != null) {
      _secondary = AnimationController(vsync: this, value: secondaryValue);
    }
  }

  @override
  void dispose() {
    _primary.dispose();
    _secondary?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child(
      _primary,
      _secondary ?? kAlwaysDismissedAnimation,
    );
  }
}

Widget _transition({
  required double initialValue,
  double? secondaryValue,
  bool disableAnimations = false,
  required Widget Function(
    AnimationController controller,
    Animation<double> secondary,
  )
  child,
}) {
  return MediaQuery(
    data: MediaQueryData(
      size: const Size(800, 600),
      disableAnimations: disableAnimations,
    ),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: _TransitionHost(
        initialValue: initialValue,
        secondaryValue: secondaryValue,
        child: child,
      ),
    ),
  );
}

void main() {
  setUp(MotionRouter.resetForTest);
  tearDown(() {
    MotionRouter.resetForTest();
    GlassEffect.initialized = false;
  });

  group('MotionRouter', () {
    test('installs pages once and resolves MotionPageRoutes', () {
      final pages = [
        GetPage(
          name: '/a',
          page: () => const SizedBox(key: ValueKey('a')),
        ),
        GetPage(
          name: '/b',
          page: () => const SizedBox(key: ValueKey('b')),
        ),
      ];
      MotionRouter.install(pages);
      final installed = Get.routeTree.routes.length;
      MotionRouter.install(pages);
      expect(Get.routeTree.routes.length, installed);

      final route = MotionRouter.generateRoute(
        const RouteSettings(name: '/b'),
      );
      expect(route, isA<MotionPageRoute<dynamic>>());
      expect(route.settings.name, '/b');

      final initial = MotionRouter.initialRoutes('/a');
      expect(initial, hasLength(1));
      expect(initial.single, isA<MotionPageRoute<dynamic>>());
      expect(initial.single.settings.name, '/a');
    });

    test('falls back to unknownRoute and throws without one', () {
      MotionRouter.install([
        GetPage(name: '/a', page: () => const SizedBox()),
      ]);
      final unknown = GetPage(
        name: '/404',
        page: () => const SizedBox(key: ValueKey('404')),
      );
      final route = MotionRouter.generateRoute(
        const RouteSettings(name: '/missing'),
        unknownRoute: unknown,
      );
      expect(route, isA<MotionPageRoute<dynamic>>());
      expect(route.settings.name, '/404');
      expect(
        () => MotionRouter.generateRoute(const RouteSettings(name: '/missing')),
        throwsFlutterError,
      );
    });

    test('non-glass routes keep the default transition path', () {
      GlassEffect.initialized = false;
      final route = MotionPageRoute<void>(
        page: () => const SizedBox(),
        settings: const RouteSettings(name: '/x'),
      );
      expect(route.usesGlassSpring, isFalse);
      expect(route.transitionDuration, isNotNull);
      expect(route.reverseTransitionDuration, isNotNull);
    });
  });

  group('GlassSpringPageTransition', () {
    testWidgets('translates on the spring curve and draws the scrim', (
      tester,
    ) async {
      late AnimationController controller;
      await tester.pumpWidget(
        _transition(
          initialValue: 1,
          child: (c, secondary) {
            controller = c;
            return GlassSpringPageTransition(
              primaryAnimation: c,
              secondaryAnimation: secondary,
              child: const SizedBox.expand(key: ValueKey('page')),
            );
          },
        ),
      );
      expect(
        tester
            .widget<FractionalTranslation>(find.byType(FractionalTranslation))
            .translation,
        Offset.zero,
      );

      controller.value = .5;
      await tester.pump();
      final expected = 1 - MotionCurves.page.transform(.5);
      expect(
        tester
            .widget<FractionalTranslation>(find.byType(FractionalTranslation))
            .translation
            .dx,
        closeTo(expected, 1e-9),
      );
      expect(
        tester.widget<ColoredBox>(find.byType(ColoredBox)).color.a,
        0,
      );
    });

    testWidgets('pop follows the flipped curve so it moves off the press', (
      tester,
    ) async {
      late AnimationController controller;
      await tester.pumpWidget(
        _transition(
          initialValue: 1,
          child: (c, secondary) {
            controller = c;
            return GlassSpringPageTransition(
              primaryAnimation: c,
              secondaryAnimation: secondary,
              controller: c,
              canStartEdgePop: () => true,
              child: const SizedBox.expand(key: ValueKey('page')),
            );
          },
        ),
      );
      controller.reverse();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final raw = controller.value;
      final expected = 1 - MotionCurves.page.flipped.transform(raw);
      final dx = tester
          .widget<FractionalTranslation>(find.byType(FractionalTranslation))
          .translation
          .dx;
      expect(raw, closeTo(1 - 50 / 300, 1e-3));
      expect(dx, closeTo(expected, 1e-6));
      // A spring curve evaluated un-flipped on reverse would still be within
      // a couple of percent of the start here.
      expect(dx, greaterThan(.25));
    });

    testWidgets('outgoing page recedes and dims from secondary animation', (
      tester,
    ) async {
      await tester.pumpWidget(
        _transition(
          initialValue: 1,
          secondaryValue: .5,
          child: (c, secondary) => GlassSpringPageTransition(
            primaryAnimation: c,
            secondaryAnimation: secondary,
            child: const SizedBox.expand(key: ValueKey('page')),
          ),
        ),
      );
      final curved = MotionCurves.page.transform(.5);
      expect(
        tester
            .widget<FractionalTranslation>(find.byType(FractionalTranslation))
            .translation
            .dx,
        closeTo(-.28 * curved, 1e-9),
      );
      expect(
        tester.widget<ColoredBox>(find.byType(ColoredBox)).color.a,
        closeTo((.18 * curved).clamp(0, .18), 1e-5),
      );
    });

    testWidgets('receding page returns on the flipped curve during pop', (
      tester,
    ) async {
      late AnimationController secondary;
      await tester.pumpWidget(
        _transition(
          initialValue: 1,
          secondaryValue: 1,
          child: (c, s) {
            secondary = s as AnimationController;
            return GlassSpringPageTransition(
              primaryAnimation: c,
              secondaryAnimation: s,
              child: const SizedBox.expand(key: ValueKey('page')),
            );
          },
        ),
      );
      secondary
        ..duration = const Duration(milliseconds: 300)
        ..reverse();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final raw = secondary.value;
      final expected = MotionCurves.page.flipped.transform(raw);
      final dx = tester
          .widget<FractionalTranslation>(find.byType(FractionalTranslation))
          .translation
          .dx;
      expect(dx, closeTo(-.28 * expected, 1e-6));
      expect(dx, greaterThan(-.28));
      // A pop reveals this page rather than sending it away, so the push
      // dimming scrim must stay transparent while it is uncovered.
      expect(tester.widget<ColoredBox>(find.byType(ColoredBox)).color.a, 0);
    });

    testWidgets(
      'revealing pop keeps the scrim clear through finger reversals and a '
      'fresh push restores it',
      (
        tester,
      ) async {
        late AnimationController secondary;
        await tester.pumpWidget(
          _transition(
            initialValue: 1,
            secondaryValue: 1,
            child: (c, s) {
              secondary = s as AnimationController;
              return GlassSpringPageTransition(
                primaryAnimation: c,
                secondaryAnimation: s,
                child: const SizedBox.expand(key: ValueKey('page')),
              );
            },
          ),
        );
        expect(
          tester.widget<ColoredBox>(find.byType(ColoredBox)).color.a,
          closeTo(.18, 1e-5),
        );
        // Moving the covering route back reveals this page: no dimming.
        secondary.value = .6;
        await tester.pump();
        expect(tester.widget<ColoredBox>(find.byType(ColoredBox)).color.a, 0);
        // Pulling back toward the covering position during the same return
        // gesture must not re-dim or re-clip the revealed page.
        for (final value in [.7, .8, .75, .9, .6]) {
          secondary.value = value;
          await tester.pump();
          expect(tester.widget<ColoredBox>(find.byType(ColoredBox)).color.a, 0);
        }
        // A cancelled gesture finishes at the covered endpoint. That hidden
        // endpoint clears the latch, so the next push dims as usual.
        secondary.value = 1;
        await tester.pump();
        expect(
          tester.widget<ColoredBox>(find.byType(ColoredBox)).color.a,
          closeTo(.18, 1e-5),
        );
        secondary.value = 0;
        await tester.pump();
        expect(tester.widget<ColoredBox>(find.byType(ColoredBox)).color.a, 0);
        secondary.value = .5;
        await tester.pump();
        expect(
          tester.widget<ColoredBox>(find.byType(ColoredBox)).color.a,
          closeTo((.18 * MotionCurves.page.transform(.5)).clamp(0, .18), 1e-5),
        );
      },
    );

    testWidgets('edge drag past threshold pops and rejects inner starts', (
      tester,
    ) async {
      late AnimationController controller;
      var pops = 0;
      final active = <bool>[];
      await tester.pumpWidget(
        _transition(
          initialValue: 1,
          child: (c, secondary) {
            controller = c;
            return GlassSpringPageTransition(
              primaryAnimation: c,
              secondaryAnimation: secondary,
              controller: c,
              canStartEdgePop: () => true,
              onGestureActiveChanged: active.add,
              onPopRequested: () => pops++,
              child: const SizedBox.expand(key: ValueKey('page')),
            );
          },
        ),
      );

      // A drag away from the left edge is ignored.
      final inner = await tester.startGesture(const Offset(120, 300));
      await inner.moveBy(const Offset(150, 0));
      await tester.pump(const Duration(milliseconds: 50));
      expect(controller.value, 1.0);
      expect(active, isEmpty);
      await inner.up();
      await tester.pump(const Duration(milliseconds: 50));
      expect(pops, 0);

      // A left-edge drag drives the controller and pops when released low.
      final edge = await tester.startGesture(const Offset(5, 300));
      await edge.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await edge.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(controller.value, lessThan(1.0));
      expect(active, contains(true));
      await edge.moveBy(const Offset(450, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(controller.value, lessThan(.55));
      await edge.up();
      await tester.pump();
      expect(pops, 1);
    });

    testWidgets('short shared edge drag settles back on the spring', (
      tester,
    ) async {
      late AnimationController controller;
      var pops = 0;
      final active = <bool>[];
      await tester.pumpWidget(
        _transition(
          initialValue: 1,
          child: (c, secondary) {
            controller = c;
            return GlassSpringPageTransition(
              primaryAnimation: c,
              secondaryAnimation: secondary,
              controller: c,
              canStartEdgePop: () => true,
              onGestureActiveChanged: active.add,
              onPopRequested: () => pops++,
              child: const SizedBox.expand(key: ValueKey('page')),
            );
          },
        ),
      );

      final edge = await tester.startGesture(const Offset(5, 300));
      await tester.pump(const Duration(milliseconds: 100));
      await edge.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 100));
      await edge.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 300));
      await edge.moveBy(const Offset(1, 0));
      await tester.pump(const Duration(milliseconds: 300));
      final valueBeforeRelease = controller.value;
      expect(valueBeforeRelease, greaterThan(.55));
      await edge.up();
      await tester.pump();
      expect(pops, 0);
      await tester.pumpAndSettle(
        const Duration(milliseconds: 16),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 8),
      );
      expect(pops, 0);
      expect(controller.value, closeTo(1.0, .01));
      expect(active.last, isFalse);
    });

    testWidgets('returns the child directly under reduced motion', (
      tester,
    ) async {
      await tester.pumpWidget(
        _transition(
          initialValue: .5,
          disableAnimations: true,
          child: (c, secondary) => GlassSpringPageTransition(
            primaryAnimation: c,
            secondaryAnimation: secondary,
            controller: c,
            canStartEdgePop: () => true,
            child: const SizedBox.expand(key: ValueKey('page')),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('page')), findsOneWidget);
      expect(find.byType(FractionalTranslation), findsNothing);
      expect(find.byType(RawGestureDetector), findsNothing);
    });

    testWidgets('disposes cleanly mid-settle', (tester) async {
      late AnimationController controller;
      await tester.pumpWidget(
        _transition(
          initialValue: 1,
          child: (c, secondary) {
            controller = c;
            return GlassSpringPageTransition(
              primaryAnimation: c,
              secondaryAnimation: secondary,
              controller: c,
              canStartEdgePop: () => true,
              onGestureActiveChanged: (_) {},
              onPopRequested: () {},
              child: const SizedBox.expand(key: ValueKey('page')),
            );
          },
        ),
      );
      final edge = await tester.startGesture(const Offset(5, 300));
      await edge.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await edge.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await edge.up();
      await tester.pump(const Duration(milliseconds: 30));
      expect(controller.value, lessThan(1.0));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'predictive back drives the route and reveals the destination',
      (
        tester,
      ) async {
        final navigatorKey = GlobalKey<NavigatorState>();
        const codec = StandardMethodCodec();
        Future<void> sendBack(
          String method, [
          Map<String, Object?>? args,
        ]) async {
          final data = codec.encodeMethodCall(MethodCall(method, args));
          await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
            'flutter/backgesture',
            data,
            (_) {},
          );
          await tester.pump();
        }

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: Size(800, 600)),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Navigator(
                key: navigatorKey,
                onGenerateRoute: (_) => _PredictiveRoute(
                  builder: (_) => const Text('page a'),
                ),
              ),
            ),
          ),
        );
        navigatorKey.currentState!.push(
          _PredictiveRoute(builder: (_) => const Text('page b')),
        );
        await tester.pumpAndSettle();
        expect(find.text('page b'), findsOneWidget);
        expect(find.text('page a'), findsNothing);

        // Start and drag the system back gesture to 40 %.
        await sendBack('startBackGesture', <String, Object?>{
          'touchOffset': <double>[5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0,
        });
        await sendBack('updateBackGestureProgress', <String, Object?>{
          'x': 100.0,
          'y': 300.0,
          'progress': 0.4,
          'swipeEdge': 0,
        });
        // The destination page appears under the finger and the top page
        // follows the raw gesture progress linearly (no spring curve on top).
        expect(find.text('page a'), findsOneWidget);
        final topTranslation = tester
            .widgetList<FractionalTranslation>(
              find.ancestor(
                of: find.text('page b'),
                matching: find.byType(FractionalTranslation),
              ),
            )
            .first
            .translation;
        expect(topTranslation.dx, closeTo(0.4, 1e-6));

        // Releasing short of the system threshold cancels and restores page b.
        await sendBack('cancelBackGesture');
        await tester.pumpAndSettle();
        expect(find.text('page b'), findsOneWidget);
        expect(find.text('page a'), findsNothing);

        // Dragging far enough and releasing commits the pop.
        await sendBack('startBackGesture', <String, Object?>{
          'touchOffset': <double>[5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0,
        });
        await sendBack('updateBackGestureProgress', <String, Object?>{
          'x': 600.0,
          'y': 300.0,
          'progress': 0.7,
          'swipeEdge': 0,
        });
        double pageBTranslation() => tester
            .widgetList<FractionalTranslation>(
              find.ancestor(
                of: find.text('page b'),
                matching: find.byType(FractionalTranslation),
              ),
            )
            .first
            .translation
            .dx;
        expect(pageBTranslation(), closeTo(0.7, 1e-6));
        await sendBack('commitBackGesture');
        await tester.pump(const Duration(milliseconds: 16));
        // Commit continues from the finger position instead of snapping back
        // to the fully-open page first.
        expect(pageBTranslation(), greaterThan(0.7));
        await tester.pumpAndSettle();
        expect(find.text('page a'), findsOneWidget);
        expect(find.text('page b'), findsNothing);
      },
    );

    testWidgets('builder honours reduced motion', (tester) async {
      late BuildContext normalContext;
      late BuildContext reducedContext;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              MediaQuery(
                data: const MediaQueryData(),
                child: Builder(
                  builder: (context) {
                    normalContext = context;
                    return const SizedBox();
                  },
                ),
              ),
              MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: Builder(
                  builder: (context) {
                    reducedContext = context;
                    return const SizedBox();
                  },
                ),
              ),
            ],
          ),
        ),
      );
      final route = PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const SizedBox(),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      );
      const child = Text('page');
      final normal = const GlassSpringPageTransitionsBuilder().buildTransitions(
        route,
        normalContext,
        kAlwaysCompleteAnimation,
        kAlwaysDismissedAnimation,
        child,
      );
      expect(normal, isA<GlassSpringPageTransition>());

      final reduced = const GlassSpringPageTransitionsBuilder()
          .buildTransitions(
            route,
            reducedContext,
            kAlwaysCompleteAnimation,
            kAlwaysDismissedAnimation,
            child,
          );
      expect(reduced, same(child));
    });
  });

  group('GlassPredictiveBackScope', () {
    const codec = StandardMethodCodec();
    Future<void> sendBack(
      WidgetTester tester,
      String method, [
      Map<String, Object?>? args,
    ]) async {
      final data = codec.encodeMethodCall(MethodCall(method, args));
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        data,
        (_) {},
      );
      await tester.pump();
    }

    testWidgets(
      'dialog follows predictive back, cancels, and commits without snapping',
      (tester) async {
        final navigatorKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigatorKey,
            home: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showGlassDialog<void>(
                    context: context,
                    builder: (_) =>
                        const AlertDialog(content: Text('glass dialog')),
                  ),
                  child: const Text('open dialog'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open dialog'));
        await tester.pumpAndSettle();
        expect(find.text('glass dialog'), findsOneWidget);
        final route = ModalRoute.of(
          tester.element(find.text('glass dialog')),
        )!;
        double progress() => route.animation!.value;
        expect(progress(), closeTo(1.0, 1e-6));

        await sendBack(tester, 'startBackGesture', <String, Object?>{
          'touchOffset': <double>[5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0,
        });
        await sendBack(tester, 'updateBackGestureProgress', <String, Object?>{
          'x': 100.0,
          'y': 300.0,
          'progress': 0.4,
          'swipeEdge': 0,
        });
        // The scrim and platter follow the finger linearly.
        expect(progress(), closeTo(0.6, 1e-6));
        expect(find.text('glass dialog'), findsOneWidget);

        await sendBack(tester, 'cancelBackGesture');
        await tester.pumpAndSettle();
        expect(progress(), closeTo(1.0, 1e-6));
        expect(find.text('glass dialog'), findsOneWidget);
        expect(navigatorKey.currentState!.userGestureInProgress, isFalse);

        await sendBack(tester, 'startBackGesture', <String, Object?>{
          'touchOffset': <double>[5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0,
        });
        await sendBack(tester, 'updateBackGestureProgress', <String, Object?>{
          'x': 600.0,
          'y': 300.0,
          'progress': 0.7,
          'swipeEdge': 0,
        });
        expect(progress(), closeTo(0.3, 1e-6));
        await sendBack(tester, 'commitBackGesture');
        await tester.pump(const Duration(milliseconds: 16));
        // Commit continues shrinking from the finger position instead of
        // snapping back to the fully-open dialog first.
        final mid = progress();
        expect(mid, lessThan(0.3));
        expect(mid, greaterThan(0.0));
        expect(find.text('glass dialog'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.text('glass dialog'), findsNothing);
        expect(navigatorKey.currentState!.userGestureInProgress, isFalse);
      },
    );

    testWidgets(
      'modal bottom sheet follows predictive back, cancels, and commits',
      (tester) async {
        final navigatorKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigatorKey,
            home: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showGlassModalBottomSheet<void>(
                    context: context,
                    builder: (_) => const SizedBox(
                      height: 200,
                      child: Center(child: Text('glass sheet')),
                    ),
                  ),
                  child: const Text('open sheet'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open sheet'));
        await tester.pumpAndSettle();
        expect(find.text('glass sheet'), findsOneWidget);
        final route = ModalRoute.of(
          tester.element(find.text('glass sheet')),
        )!;
        double progress() => route.animation!.value;
        expect(progress(), closeTo(1.0, 1e-6));

        await sendBack(tester, 'startBackGesture', <String, Object?>{
          'touchOffset': <double>[5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0,
        });
        await sendBack(tester, 'updateBackGestureProgress', <String, Object?>{
          'x': 100.0,
          'y': 300.0,
          'progress': 0.4,
          'swipeEdge': 0,
        });
        expect(progress(), closeTo(0.6, 1e-6));
        expect(find.text('glass sheet'), findsOneWidget);

        await sendBack(tester, 'cancelBackGesture');
        await tester.pumpAndSettle();
        expect(progress(), closeTo(1.0, 1e-6));
        expect(find.text('glass sheet'), findsOneWidget);
        expect(navigatorKey.currentState!.userGestureInProgress, isFalse);

        await sendBack(tester, 'startBackGesture', <String, Object?>{
          'touchOffset': <double>[5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0,
        });
        await sendBack(tester, 'updateBackGestureProgress', <String, Object?>{
          'x': 600.0,
          'y': 300.0,
          'progress': 0.7,
          'swipeEdge': 0,
        });
        expect(progress(), closeTo(0.3, 1e-6));
        await sendBack(tester, 'commitBackGesture');
        await tester.pump(const Duration(milliseconds: 16));
        final mid = progress();
        expect(mid, lessThan(0.3));
        expect(mid, greaterThan(0.0));
        expect(find.text('glass sheet'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.text('glass sheet'), findsNothing);
        expect(navigatorKey.currentState!.userGestureInProgress, isFalse);
      },
    );
  });
}

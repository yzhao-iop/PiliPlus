import 'dart:io';

import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_dialog_morph.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('pili-glass-dialog-test-');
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

  setUp(GlassMorphHandoff.reset);

  testWidgets('glass alert uses morph route without a FadeTransition', (
    tester,
  ) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                result = await showGlassDialog<String>(
                  context: context,
                  builder: (context) => GlassAlertDialog(
                    title: const Text('morph title'),
                    content: const Text('morph body'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop('ok'),
                        child: const Text('confirm'),
                      ),
                    ],
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('morph title'), findsOneWidget);
    final route = ModalRoute.of(tester.element(find.text('morph title')));
    expect(route, isA<GlassDialogMorphRoute<String>>());
    expect(find.byType(Dialog), findsNothing);
    expect(
      find.ancestor(
        of: find.text('morph title'),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    await tester.pumpAndSettle();
    expect(find.byType(AdaptiveLiquidGlassLayer), findsWidgets);
    await tester.tap(find.text('confirm'));
    await tester.pumpAndSettle();
    expect(find.text('morph title'), findsNothing);
    expect(result, 'ok');
  });

  testWidgets(
    'barrier dismisses and reduced motion shows the settled platter',
    (
      tester,
    ) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showGlassDialog<void>(
                  context: context,
                  builder: (_) => const GlassSimpleDialog(
                    title: Text('reduced title'),
                    children: [Text('reduced row')],
                  ),
                ),
                child: const Text('open reduced'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open reduced'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('reduced title'), findsOneWidget);
      final route = ModalRoute.of(tester.element(find.text('reduced title')));
      expect(route, isA<GlassDialogMorphRoute<void>>());
      expect(
        (route! as GlassDialogMorphRoute<void>).transitionDuration,
        Duration.zero,
      );
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.text('reduced title'), findsNothing);
    },
  );

  testWidgets('dialog content state survives measurement and morph settle', (
    tester,
  ) async {
    final stateKey = GlobalKey<_CounterState>();
    var builds = 0;
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showGlassDialog<void>(
                context: context,
                builder: (_) => GlassAlertDialog(
                  title: const Text('state title'),
                  content: StatefulBuilder(
                    builder: (context, setState) {
                      builds++;
                      return _Counter(key: stateKey);
                    },
                  ),
                ),
              ),
              child: const Text('open state'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open state'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('state title'), findsOneWidget);
    final state = stateKey.currentState;
    expect(state, isNotNull);
    final buildsDuringMorph = builds;
    await tester.pump(const Duration(milliseconds: 120));
    expect(stateKey.currentState, same(state));
    expect(builds, buildsDuringMorph);
    await tester.pumpAndSettle();
    expect(stateKey.currentState, same(state));
    expect(find.text('count 0'), findsOneWidget);
    await tester.tap(find.text('increment'));
    await tester.pump();
    expect(find.text('count 1'), findsOneWidget);
    expect(stateKey.currentState, same(state));
  });

  test('handoff offer is consumed once and releases pending offers', () {
    const rect = Rect.fromLTWH(20, 30, 200, 42);
    final token = GlassMorphHandoff.offer(rect);
    expect(GlassMorphHandoff.take(), rect);
    expect(GlassMorphHandoff.take(), isNull);
    expect(GlassMorphHandoff.claimedSince(token), isTrue);
    final pending = GlassMorphHandoff.offer(rect);
    GlassMorphHandoff.releaseIfPending(pending);
    expect(GlassMorphHandoff.take(), isNull);
  });

  testWidgets('a glass dialog hands off from a dismissing menu route', (
    tester,
  ) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    late BuildContext homeContext;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Builder(
          builder: (context) {
            homeContext = context;
            return Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  _OfferingRoute(
                    onOpenDialog: () => showGlassDialog<void>(
                      context: homeContext,
                      builder: (_) => GlassAlertDialog(
                        title: const Text('blacklist title'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(homeContext).pop(),
                            child: const Text('cancel'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                child: const Text('open source'),
              ),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('open source'));
    await tester.pumpAndSettle();
    expect(find.text('menu row'), findsOneWidget);
    await tester.tap(find.text('menu row'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('menu row'), findsNothing);
    expect(find.text('blacklist title'), findsOneWidget);
    expect(
      ModalRoute.of(tester.element(find.text('blacklist title'))),
      isA<GlassDialogMorphRoute<void>>(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('cancel'));
    await tester.pumpAndSettle();
    expect(find.text('blacklist title'), findsNothing);
    expect(find.text('open source'), findsOneWidget);
  });

  testWidgets('a context menu row tap fires its action exactly once', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showGlassContextMenu<void>(
                  context: context,
                  targetRect: const Rect.fromLTWH(400, 400, 200, 80),
                  actions: [
                    GlassContextMenuAction(
                      onPressed: () => taps++,
                      child: const Text('menu action'),
                    ),
                  ],
                ),
                child: const Text('open menu'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open menu'));
    await tester.pumpAndSettle();
    expect(find.text('menu action'), findsOneWidget);
    await tester.tap(find.text('menu action'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(find.text('menu action'), findsNothing);
  });
}

class _Counter extends StatefulWidget {
  const _Counter({super.key});

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('count $count'),
        TextButton(
          onPressed: () => setState(() => count++),
          child: const Text('increment'),
        ),
      ],
    );
  }
}

class _OfferingRoute extends PopupRoute<void> {
  _OfferingRoute({required this.onOpenDialog});

  final VoidCallback onOpenDialog;
  final ValueNotifier<bool> _handedOff = ValueNotifier(false);

  void handOff() => _handedOff.value = true;

  @override
  void dispose() {
    _handedOff.dispose();
    super.dispose();
  }

  @override
  Color? get barrierColor => const Color(0x33000000);

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => 'menu';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return ValueListenableBuilder<bool>(
      valueListenable: _handedOff,
      builder: (context, hidden, child) =>
          hidden ? const SizedBox.shrink() : child!,
      child: Material(
        type: MaterialType.transparency,
        child: Center(
          child: Builder(
            builder: (rowContext) => TextButton(
              onPressed: () {
                final route = ModalRoute.of(rowContext)!;
                final box = rowContext.findRenderObject()! as RenderBox;
                final token = GlassMorphHandoff.offer(
                  box.localToGlobal(Offset.zero) & box.size,
                  sourceRoute: route,
                );
                onOpenDialog();
                if (GlassMorphHandoff.claimedSince(token)) {
                  handOff();
                  route.navigator!.removeRoute(route);
                } else {
                  GlassMorphHandoff.releaseIfPending(token);
                  Navigator.of(rowContext).pop();
                }
              },
              child: const Text('menu row'),
            ),
          ),
        ),
      ),
    );
  }
}

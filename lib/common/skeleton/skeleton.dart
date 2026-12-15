import 'dart:ui' as ui;

import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:material_ui/material_ui.dart';

class Skeleton extends StatefulWidget {
  final Widget child;

  const Skeleton({super.key, required this.child});

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const _period = Duration(milliseconds: 1000);

  AnimationController? _controller;
  Color color = const Color(0x00000000);
  final matrix = Matrix4.identity();
  bool _animationsDisabled = false;
  bool _appActive = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _appActive = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    color = ColorScheme.of(context).surface.withAlpha(10);
    _animationsDisabled = isMotionDisabled(context);
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    _syncTicker();
  }

  void _syncTicker() {
    final shouldRun = !_animationsDisabled && _appActive;
    if (shouldRun) {
      final controller = _controller ??= AnimationController.unbounded(
        vsync: this,
      );
      if (!controller.isAnimating) {
        controller.repeat(min: -0.5, max: 1.5, period: _period);
      }
      return;
    }
    final controller = _controller;
    if (controller == null) return;
    controller.stop(canceled: false);
    if (_animationsDisabled) {
      // Drop the ticker entirely under reduce motion; a post-frame dispose
      // lets the AnimatedBuilder above unsubscribe first.
      _controller = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!controller.isAnimating) controller.dispose();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    // Reduced motion (or the speed setting at 关闭): static placeholder, no
    // ShaderMask wrapper, no running ticker.
    if (_animationsDisabled || controller == null) return widget.child;
    final colors = [Colors.transparent, color, color, Colors.transparent];
    // Only the mask's shader moves; rebuilding the whole placeholder subtree on
    // every tick would walk a card's full widget tree sixty times a second for
    // a change no descendant can see.
    return AnimatedBuilder(
      animation: controller,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (Rect bounds) {
          final width = bounds.width;
          final height = bounds.height;
          matrix[12] = width * controller.value;
          return ui.Gradient.linear(
            Offset(0, 0.35 * height),
            Offset(width, 0.95 * height),
            colors,
            const [0.1, 0.3, 0.5, 0.7],
            TileMode.clamp,
            matrix.storage,
          );
        },
        child: child,
      ),
    );
  }
}

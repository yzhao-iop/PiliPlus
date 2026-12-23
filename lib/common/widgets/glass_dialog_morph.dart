import 'dart:math' as math;
import 'dart:ui' show ImageFilter, SemanticsRole, lerpDouble;

import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/page_transition.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:liquid_glass_widgets/utils/liquid_morph_physics.dart';
import 'package:material_ui/material_ui.dart';

const double _platterRadius = GlassRadii.platter;

/// Configuration reported by the app's glass platter widgets when they are
/// hosted by [GlassDialogMorphRoute].
class GlassDialogMorphConfig {
  const GlassDialogMorphConfig({
    required this.label,
    required this.insetPadding,
    required this.clipBehavior,
    required this.alignment,
    required this.constraints,
  });

  final String label;
  final EdgeInsets insetPadding;
  final Clip clipBehavior;
  final AlignmentGeometry? alignment;
  final BoxConstraints? constraints;
}

/// Mutable slot owned by the presenter and filled during the first build of
/// the dialog body, before the first layout.
class GlassDialogMorphSlot {
  GlassDialogMorphConfig? config;
}

/// Tells `GlassAlertDialog` / `GlassSimpleDialog` that the surrounding morph
/// route owns the glass platter, the semantics route and the Dialog inset
/// work; they only build their body and report their resting configuration.
class GlassDialogMorphScope extends InheritedWidget {
  const GlassDialogMorphScope({
    super.key,
    required this.slot,
    required super.child,
  });

  final GlassDialogMorphSlot slot;

  static GlassDialogMorphScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassDialogMorphScope>();

  @override
  bool updateShouldNotify(GlassDialogMorphScope oldWidget) => false;
}

/// The route that owns a glass dialog's whole motion.
///
/// Unlike Material's `DialogRoute`, its page is never wrapped in a
/// [FadeTransition] / `OpacityLayer`: a translucent opacity pass disables the
/// glass backdrop path and replaces refraction with a flat fallback tint. The
/// barrier and the morphing platter are siblings here, so the platter stays on
/// the real backdrop from its first frame to its last.
class GlassDialogMorphRoute<T> extends PopupRoute<T> {
  GlassDialogMorphRoute({
    required this.context,
    required this.builder,
    required this.capturedThemes,
    required this.dismissibleValue,
    required this.barrierColorValue,
    required this.barrierLabelValue,
    required this.useSafeArea,
    required this.reduceMotionAtPush,
    required this.anchorRect,
    super.settings,
    super.requestFocus,
    super.traversalEdgeBehavior,
  });

  final BuildContext context;
  final WidgetBuilder builder;
  final CapturedThemes capturedThemes;
  final bool dismissibleValue;
  final Color barrierColorValue;
  final String barrierLabelValue;
  final bool useSafeArea;
  final bool reduceMotionAtPush;
  final Rect? anchorRect;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => dismissibleValue;

  @override
  String? get barrierLabel => barrierLabelValue;

  Duration _scaled(Duration base) =>
      reduceMotionAtPush ? Duration.zero : MotionClock.scale(base);

  @override
  Duration get transitionDuration => _scaled(const Duration(milliseconds: 420));

  @override
  Duration get reverseTransitionDuration =>
      _scaled(const Duration(milliseconds: 440));

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return GlassPredictiveBackScope(
      route: this,
      child: _GlassDialogMorphPresenter<T>(
        route: this,
        routeAnimation: animation,
        capturedThemes: capturedThemes,
        builder: builder,
        barrierDismissible: dismissibleValue,
        barrierColor: barrierColorValue,
        barrierLabel: barrierLabelValue,
        useSafeArea: useSafeArea,
        reduceMotionAtPush: reduceMotionAtPush,
        anchorRect: anchorRect,
      ),
    );
  }
}

class _GlassDialogMorphPresenter<T> extends StatefulWidget {
  const _GlassDialogMorphPresenter({
    required this.route,
    required this.routeAnimation,
    required this.capturedThemes,
    required this.builder,
    required this.barrierDismissible,
    required this.barrierColor,
    required this.barrierLabel,
    required this.useSafeArea,
    required this.reduceMotionAtPush,
    required this.anchorRect,
  });

  final GlassDialogMorphRoute<T> route;
  final Animation<double> routeAnimation;
  final CapturedThemes capturedThemes;
  final WidgetBuilder builder;
  final bool barrierDismissible;
  final Color barrierColor;
  final String barrierLabel;
  final bool useSafeArea;
  final bool reduceMotionAtPush;
  final Rect? anchorRect;

  @override
  State<_GlassDialogMorphPresenter<T>> createState() =>
      _GlassDialogMorphPresenterState<T>();
}

class _GlassDialogMorphPresenterState<T>
    extends State<_GlassDialogMorphPresenter<T>>
    with TickerProviderStateMixin {
  late final GlassMorphController _morph;
  late final Widget _builtChild;
  final GlassDialogMorphSlot _slot = GlassDialogMorphSlot();
  final GlobalKey _contentKey = GlobalKey();

  late bool _reduce;
  bool _measured = false;
  bool _fallback = false;
  bool _closing = false;
  bool _checkingSize = false;
  bool _openingStarted = false;
  Rect _restingRect = Rect.zero;
  Size _measuredSize = Size.zero;
  Rect _triggerRect = Rect.zero;

  @override
  void initState() {
    super.initState();
    _reduce = widget.reduceMotionAtPush;
    _morph = GlassMorphController(
      vsync: this,
      speed: MorphSpeed.fast,
    )..setDisableAnimations(_reduce);
    _builtChild = widget.capturedThemes.wrap(Builder(builder: widget.builder));
    widget.routeAnimation.addStatusListener(_onRouteStatus);
    WidgetsBinding.instance.addPostFrameCallback(_afterFirstFrame);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = widget.reduceMotionAtPush || isMotionDisabled(context);
    if (reduce != _reduce) {
      _reduce = reduce;
      _morph.setDisableAnimations(reduce);
    }
  }

  @override
  void dispose() {
    widget.routeAnimation.removeStatusListener(_onRouteStatus);
    _morph.dispose();
    super.dispose();
  }

  void _onRouteStatus(AnimationStatus status) {
    if (status != AnimationStatus.reverse || _closing) return;
    _closing = true;
    if (_reduce) {
      if (mounted) setState(() {});
      return;
    }
    _morph.close();
  }

  void _afterFirstFrame(Duration _) {
    if (!mounted) return;
    final config = _slot.config;
    if (config == null) {
      // The builder did not return a glass platter (for example a full-screen
      // platform view). Keep the old route's plain behaviour for that content.
      setState(() => _fallback = true);
      return;
    }
    final box = _contentKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      WidgetsBinding.instance.addPostFrameCallback(_afterFirstFrame);
      return;
    }
    final available = _availableRect(context, config);
    final size = box.size;
    if (size.width > available.width + 0.5 ||
        size.height > available.height + 0.5) {
      // Re-measure once under the real dialog inset bounds when the natural
      // size would have exceeded them.
      if (!_checkingSize) {
        _checkingSize = true;
        setState(() {});
        WidgetsBinding.instance.addPostFrameCallback(_afterFirstFrame);
        return;
      }
    }
    _measuredSize = size;
    _restingRect = _restingRectFor(context, config, size);
    _triggerRect = _resolveTriggerRect(context);
    setState(() {
      _measured = true;
      _checkingSize = false;
    });
    if (!_openingStarted) {
      _openingStarted = true;
      if (!_reduce) _morph.open();
    }
  }

  Size _measurementMax(BuildContext context) {
    final config = _slot.config;
    if (config == null) {
      final screen = MediaQuery.sizeOf(context);
      return Size(screen.width, screen.height);
    }
    final available = _availableRect(context, config);
    return available.size;
  }

  Rect _availableRect(BuildContext context, GlassDialogMorphConfig config) {
    final media = MediaQuery.of(context);
    final screen = media.size;
    final safe = widget.useSafeArea ? media.padding : EdgeInsets.zero;
    final insets = media.viewInsets;
    final inset = config.insetPadding;
    final left = safe.left + inset.left;
    final top = safe.top + inset.top;
    final right = math.max(
      left,
      screen.width - safe.right - inset.right,
    );
    final bottom = math.max(
      top,
      screen.height - safe.bottom - inset.bottom - insets.bottom,
    );
    return Rect.fromLTRB(left, top, right, bottom);
  }

  Rect _restingRectFor(
    BuildContext context,
    GlassDialogMorphConfig config,
    Size natural,
  ) {
    final available = _availableRect(context, config);
    final width = math.min(natural.width, available.width);
    final height = math.min(natural.height, available.height);
    final alignment = (config.alignment ?? Alignment.center).resolve(
      Directionality.of(context),
    );
    final freeX = math.max(0.0, available.width - width);
    final freeY = math.max(0.0, available.height - height);
    final left = available.left + (freeX * (alignment.x + 1) * 0.5);
    final top = available.top + (freeY * (alignment.y + 1) * 0.5);
    return Rect.fromLTWH(left, top, width, height);
  }

  Rect _resolveTriggerRect(BuildContext context) {
    final offered = widget.anchorRect;
    if (offered != null && !offered.isEmpty) {
      return Rect.fromLTRB(
        offered.left.clamp(-400.0, 100000.0),
        offered.top.clamp(-400.0, 100000.0),
        offered.right.clamp(0.0, 100000.0),
        offered.bottom.clamp(0.0, 100000.0),
      );
    }
    final size = MediaQuery.sizeOf(context);
    return Rect.fromCenter(
      center: size.center(Offset.zero),
      width: 32,
      height: 32,
    );
  }

  void _scheduleSizeCheck() {
    if (_closing || _reduce) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _closing || !_measured) return;
      final config = _slot.config;
      final box = _contentKey.currentContext?.findRenderObject() as RenderBox?;
      if (config == null || box == null || !box.hasSize) return;
      final size = box.size;
      if ((size.width - _measuredSize.width).abs() <= 0.5 &&
          (size.height - _measuredSize.height).abs() <= 0.5) {
        return;
      }
      final rect = _restingRectFor(context, config, size);
      setState(() {
        _measuredSize = size;
        _restingRect = rect;
      });
    });
  }

  Widget _scopedChild() =>
      GlassDialogMorphScope(slot: _slot, child: _builtChild);

  Widget _buildFallback(BuildContext context) {
    final alpha = _reduce ? 1.0 : widget.routeAnimation.value.clamp(0.0, 1.0);
    final effective = widget.barrierColor.withValues(
      alpha: (widget.barrierColor.a * alpha).clamp(0.0, 1.0),
    );
    return Stack(
      children: [
        Positioned.fill(child: _barrier(context, effective)),
        Positioned.fill(
          child: IgnorePointer(
            ignoring: alpha <= 0.001,
            child: FadeTransition(
              opacity: widget.routeAnimation,
              child: _scopedChild(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _barrier(BuildContext context, Color color) {
    return BlockSemantics(
      child: Semantics(
        container: true,
        label: widget.barrierDismissible ? widget.barrierLabel : null,
        onDismiss: widget.barrierDismissible ? _dismiss : null,
        onTap: widget.barrierDismissible ? _dismiss : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: widget.barrierDismissible && !_closing ? _dismiss : null,
          child: ColoredBox(color: color),
        ),
      ),
    );
  }

  void _dismiss() {
    if (!widget.route.isCurrent || _closing) return;
    widget.route.navigator?.pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_fallback) return _buildFallback(context);
    if (!_measured || _slot.config == null) {
      final max = _measurementMax(context);
      return Offstage(
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            key: _contentKey,
            constraints: BoxConstraints(
              maxWidth: max.width,
              maxHeight: max.height,
            ),
            child: NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (_) {
                _scheduleSizeCheck();
                return true;
              },
              child: SizeChangedLayoutNotifier(child: _scopedChild()),
            ),
          ),
        ),
      );
    }
    return _buildMorph(context, _slot.config!);
  }

  Widget _buildMorph(BuildContext context, GlassDialogMorphConfig config) {
    final size = MediaQuery.sizeOf(context);
    final trigger = _triggerRect.isEmpty
        ? Rect.fromCenter(
            center: size.center(Offset.zero),
            width: 32,
            height: 32,
          )
        : _triggerRect;
    final tw = trigger.width;
    final th = trigger.height;
    final compactCore = math.min(tw, th);
    final triggerCenter = trigger.center;
    final travelDx = _restingRect.center.dx - triggerCenter.dx;
    final travelDy = _restingRect.center.dy - triggerCenter.dy;
    final scaleDelta = LiquidMorphPhysics.computeScaleDelta(
      sourceSize: Size(math.max(1.0, compactCore), math.max(1.0, compactCore)),
      targetSize: Size(_restingRect.width, math.max(1.0, _restingRect.height)),
    );
    final contentAlignX = _restingRect.width > 0
        ? (((triggerCenter.dx - _restingRect.left) / _restingRect.width) * 2 -
                  1)
              .clamp(-1.0, 1.0)
        : 0.0;
    final contentAlignY = _restingRect.height > 0
        ? (((triggerCenter.dy - _restingRect.top) / _restingRect.height) * 2 -
                  1)
              .clamp(-1.0, 1.0)
        : 0.0;
    final contentAnchor = Alignment(contentAlignX, contentAlignY);
    final outerScope = GlassMaterializeScope.maybeOf(context);
    final settings = glassOverlaySettings(context);
    const quality = GlassEffect.quality;
    final barrierColor = widget.barrierColor;
    final maxHeight = math.max(1.0, _availableRect(context, config).height);

    final Widget content = ConstrainedBox(
      key: _contentKey,
      constraints: BoxConstraints(
        minWidth: _restingRect.width,
        maxWidth: _restingRect.width,
        maxHeight: maxHeight,
      ),
      child: NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _scheduleSizeCheck();
          return true;
        },
        child: SizeChangedLayoutNotifier(child: _scopedChild()),
      ),
    );
    final Widget stableCard = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: _restingRect.width,
        maxWidth: _restingRect.width,
        minHeight: _restingRect.height,
        maxHeight: maxHeight,
      ),
      child: content,
    );

    return AnimatedBuilder(
      animation: _morph,
      child: stableCard,
      builder: (context, hoistedCard) {
        final state = _morph.computeState(
          finalDx: travelDx,
          finalDy: travelDy,
          scaleDelta: scaleDelta,
          adaptiveDamping: true,
        );
        final rawValue = _morph.value;
        final clampedValue = rawValue.clamp(0.0, 1.0);
        final bool isSettled =
            _reduce ||
            (!_closing &&
                !_morph.isClosing &&
                !_morph.animation.isAnimating &&
                clampedValue >= 0.95);
        final bool showPlatter =
            _reduce || !_closing || state.isPlatterActive || !_morph.isClosing;

        Rect currentRect;
        double currentRadius;
        if (isSettled) {
          currentRect = _restingRect;
          currentRadius = _platterRadius;
        } else if (_morph.isClosing) {
          final geo = LiquidMorphPhysics.computeClosingTeardropGeometry(
            rawValue: rawValue,
            pathT: state.pathT,
            triggerCenter: triggerCenter,
            triggerSize: Size(tw, th),
            restingRect: _restingRect,
            targetRadius: _platterRadius,
            effectivePush: Offset(state.triggerPushDx, state.triggerPushDy),
            elapsedSeconds: _morph.phaseElapsedSeconds,
            closeStartProgress: _morph.closeStartProgress,
            disableAnimations: _morph.disableAnimations,
          );
          currentRect = geo.rect;
          currentRadius = geo.borderRadius;
        } else {
          final sizeProgress = state.sizeT.clamp(0.0, 1.25);
          final w = math.max(
            1.0,
            lerpDouble(compactCore, _restingRect.width, sizeProgress)!,
          );
          final h = math.max(
            1.0,
            lerpDouble(compactCore, _restingRect.height, sizeProgress)!,
          );
          final detach = 1.0 - state.anchorScale * 0.55;
          final pathT = state.sizeT + (state.pathT - state.sizeT) * detach;
          final left = triggerCenter.dx + travelDx * pathT - w * 0.5;
          final top = triggerCenter.dy + travelDy * pathT - h * 0.5;
          currentRect = Rect.fromLTWH(left, top, w, h);
          currentRadius = LiquidMorphPhysics.computeCornerRadius(
            currentSize: Size(w, h),
            triggerRadius: compactCore * 0.5,
            targetRadius: _platterRadius,
            progress: sizeProgress.clamp(0.0, 1.0),
          );
        }

        final double glassOpacity = _reduce
            ? 1.0
            : _morph.isClosing
            ? state.platterOpacity.clamp(0.0, 1.0)
            : 1.0;
        final double rawContentOpacity = _reduce
            ? 1.0
            : _morph.isClosing
            ? state.contentOpacity
            : ((state.sizeT - 0.22) / 0.63).clamp(0.0, 1.0);
        final double contentBlurSigma = _reduce || !_morph.isClosing
            ? 0.0
            : state.contentBlurSigma;
        final double contentScale = _restingRect.width > 0
            ? (currentRect.width / _restingRect.width).clamp(0.2, 1.2)
            : 1.0;
        final double containerScale = _reduce
            ? 1.0
            : state.containerScale.clamp(0.2, 1.2);

        final Widget platterChild = Transform.scale(
          scale: containerScale,
          alignment: Alignment.center,
          child: Stack(
            alignment: contentAnchor,
            clipBehavior: Clip.none,
            children: [
              OverflowBox(
                alignment: contentAnchor,
                minWidth: _restingRect.width,
                maxWidth: _restingRect.width,
                minHeight: 0,
                maxHeight: maxHeight,
                child: ImageFiltered(
                  enabled: contentBlurSigma >= 0.05,
                  imageFilter: ImageFilter.blur(
                    sigmaX: math.max(0.01, contentBlurSigma),
                    sigmaY: math.max(0.01, contentBlurSigma),
                    tileMode: TileMode.decal,
                  ),
                  child: Transform.scale(
                    scale: contentScale,
                    alignment: contentAnchor,
                    child: Opacity(
                      opacity: rawContentOpacity.clamp(0.0, 1.0),
                      child: hoistedCard!,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

        final platterWidget = GlassMaterializeScope(
          glassProgress: glassOpacity * (outerScope?.glassProgress ?? 1.0),
          contentOpacity: outerScope?.contentOpacity ?? 1.0,
          contentSigma: outerScope?.contentSigma ?? 0.0,
          child: GlassContainer(
            useOwnLayer: false,
            settings: settings,
            quality: quality,
            allowElevation: false,
            width: math.max(1.0, currentRect.width),
            height: math.max(1.0, currentRect.height),
            shape: LiquidRoundedSuperellipse(borderRadius: currentRadius),
            clipBehavior: Clip.antiAlias,
            child: platterChild,
          ),
        );

        final barrierAlpha = _reduce ? 1.0 : clampedValue;
        final effectiveBarrier = barrierColor.withValues(
          alpha: (barrierColor.a * barrierAlpha).clamp(0.0, 1.0),
        );

        return Stack(
          children: [
            Positioned.fill(child: _barrier(context, effectiveBarrier)),
            if (showPlatter)
              Positioned.fill(
                child: AdaptiveLiquidGlassLayer(
                  settings: settings,
                  quality: quality,
                  blendAmount: state.blend,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: currentRect.left,
                        top: currentRect.top,
                        child: Semantics(
                          role: SemanticsRole.dialog,
                          scopesRoute: true,
                          namesRoute: true,
                          explicitChildNodes: true,
                          label: config.label,
                          child: IgnorePointer(
                            ignoring:
                                (!_reduce && clampedValue < 0.8) || _closing,
                            child: platterWidget,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

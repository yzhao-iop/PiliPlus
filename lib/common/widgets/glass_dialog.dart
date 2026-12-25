import 'dart:math' as math;

import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/page_transition.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_dialog_morph.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/glass_typography.dart';
import 'package:flutter/gestures.dart' show GestureBinding, PointerDownEvent;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart' hide Springs;

const double _glassDialogRadius = GlassRadii.platter;

/// Drop-in [showDialog] that puts the dialog on the app's motion clock.
///
/// Material's dialog route enters and leaves on a fixed 150 ms fade that never
/// reads [GlassMotion.durationScale], which left dialogs running on a second
/// clock beside the popovers and the sheets. While the effect is on, only the
/// route's duration and curve change: the barrier, theme capture, safe area
/// and semantics stay Material's own, and `_GlassDialogEntrance` drives the
/// platter's grow from the same animation.
///
/// With the effect off this is exactly [showDialog] — same route, same 150 ms
/// Material fade — so the MD3 app is untouched.
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useSafeArea = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  TraversalEdgeBehavior? traversalEdgeBehavior,
  bool fullscreenDialog = false,
  bool? requestFocus,
  AnimationStyle? animationStyle,
  bool useGlassMorph = true,
}) {
  if (GlassEffect.isActive &&
      useGlassMorph &&
      animationStyle == null &&
      !fullscreenDialog) {
    final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
    final capturedThemes = InheritedTheme.capture(
      from: context,
      to: navigator.context,
    );
    final handed = GlassMorphHandoff.take();
    final sourceRoute = handed == null
        ? null
        : GlassMorphHandoff.claimedSourceRoute;
    Rect? anchorRect = handed;
    if (anchorRect == null && anchorPoint != null) {
      anchorRect = Rect.fromCenter(
        center: anchorPoint,
        width: 32,
        height: 32,
      );
    }
    if (anchorRect == null) {
      final origin = _DialogTouchOrigin.fresh();
      if (origin != null) {
        anchorRect = Rect.fromCenter(
          center: origin,
          width: 32,
          height: 32,
        );
      }
    }
    final reduceMotion =
        isMotionDisabled(context) ||
        GlassAccessibilityData.of(context).reduceMotion;
    final theme = Theme.of(context);
    final resolvedBarrierColor =
        barrierColor ?? theme.dialogTheme.barrierColor ?? Colors.black54;
    final resolvedBarrierLabel =
        barrierLabel ??
        MaterialLocalizations.of(context).modalBarrierDismissLabel;
    final future = navigator.push<T>(
      GlassDialogMorphRoute<T>(
        context: context,
        builder: builder,
        capturedThemes: capturedThemes,
        dismissibleValue: barrierDismissible,
        barrierColorValue: resolvedBarrierColor,
        barrierLabelValue: resolvedBarrierLabel,
        useSafeArea: useSafeArea,
        reduceMotionAtPush: reduceMotion,
        anchorRect: anchorRect,
        settings: routeSettings,
        requestFocus: requestFocus,
        traversalEdgeBehavior: traversalEdgeBehavior,
      ),
    );
    if (handed != null) {
      GlassMorphHandoff.clearClaimedSource();
      if (sourceRoute != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final nav = sourceRoute.navigator;
          if (nav != null && sourceRoute.isActive) {
            nav.removeRoute(sourceRoute);
          }
        });
      }
    }
    return future;
  }
  return showDialog<T>(
    context: context,
    builder: (dialogContext) {
      final child = builder(dialogContext);
      final route = ModalRoute.of(dialogContext);
      if (route != null) {
        return GlassPredictiveBackScope(route: route, child: child);
      }
      return child;
    },
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor,
    barrierLabel: barrierLabel,
    useSafeArea: useSafeArea,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
    traversalEdgeBehavior: traversalEdgeBehavior,
    fullscreenDialog: fullscreenDialog,
    requestFocus: requestFocus,
    // A caller that already picked a style keeps it; otherwise the glass
    // clock applies while the effect is on and Material's own timing stays
    // when it is off.
    animationStyle:
        animationStyle ??
        (GlassEffect.isActive ? _glassDialogStyle(context) : null),
  );
}

/// The dialog's place on the unified motion clock: a spring platter rise.
///
/// Built per call because the speed setting can change while the app runs.
/// This style drives the glass-on stock `DialogRoute` fallback (used when the
/// caller opts out of the morph route or supplies its own style). Material's
/// `DialogRoute` currently reads only `duration` and the curves, so that
/// fallback retracts over the entrance window; the standard glass path is
/// [GlassDialogMorphRoute], whose reverse lasts the shared 360 ms retraction.
AnimationStyle _glassDialogStyle(BuildContext context) {
  if (isMotionDisabled(context)) {
    return const AnimationStyle(
      duration: Duration.zero,
      reverseDuration: Duration.zero,
      curve: Curves.linear,
      reverseCurve: Curves.linear,
    );
  }
  return AnimationStyle(
    duration: MotionClock.scale(Springs.popupOpen.duration),
    reverseDuration: MotionClock.scale(Springs.popupClose.duration),
    curve: MotionCurves.popupOpen,
    reverseCurve: MotionCurves.popupClose.flipped,
  );
}

/// Drop-in replacements for [AlertDialog] and [SimpleDialog] that render the
/// iOS 26/27 glass platter while [GlassEffect] is on.
///
/// `AlertDialog`/`SimpleDialog` build a full-screen `Align` box around their
/// `Material`, so a platter wrapped *around* them would stretch to the whole
/// screen. Instead these keep [Dialog] for the route/inset work, leave its
/// `Material` transparent and draw the glass inside the dialog's child, where
/// it hugs the content.
///
/// Both constructors mirror their Material counterparts, so call sites only
/// change the class name; with the effect off they return the plain dialog.
class GlassAlertDialog extends StatelessWidget {
  const GlassAlertDialog({
    super.key,
    this.icon,
    this.iconPadding,
    this.iconColor,
    this.title,
    this.titlePadding,
    this.titleTextStyle,
    this.content,
    this.contentPadding,
    this.contentTextStyle,
    this.actions,
    this.actionsPadding,
    this.actionsAlignment,
    this.actionsOverflowAlignment,
    this.actionsOverflowDirection,
    this.actionsOverflowButtonSpacing,
    this.buttonPadding,
    this.backgroundColor,
    this.elevation,
    this.shadowColor,
    this.surfaceTintColor,
    this.semanticLabel,
    this.insetPadding,
    this.clipBehavior,
    this.shape,
    this.alignment,
    this.constraints,
    this.scrollable = false,
  });

  final Widget? icon;
  final EdgeInsetsGeometry? iconPadding;
  final Color? iconColor;
  final Widget? title;
  final EdgeInsetsGeometry? titlePadding;
  final TextStyle? titleTextStyle;
  final Widget? content;
  final EdgeInsetsGeometry? contentPadding;
  final TextStyle? contentTextStyle;
  final List<Widget>? actions;
  final EdgeInsetsGeometry? actionsPadding;
  final MainAxisAlignment? actionsAlignment;
  final OverflowBarAlignment? actionsOverflowAlignment;
  final VerticalDirection? actionsOverflowDirection;
  final double? actionsOverflowButtonSpacing;
  final EdgeInsetsGeometry? buttonPadding;
  final Color? backgroundColor;
  final double? elevation;
  final Color? shadowColor;
  final Color? surfaceTintColor;
  final String? semanticLabel;
  final EdgeInsets? insetPadding;
  final Clip? clipBehavior;
  final ShapeBorder? shape;
  final AlignmentGeometry? alignment;
  final BoxConstraints? constraints;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    return GlassOpticsBuilder(
      builder: (context) {
        if (!GlassEffect.isActive) {
          return _buildMaterial();
        }
        return _buildGlass(context);
      },
    );
  }

  Widget _buildMaterial() {
    return AlertDialog(
      icon: icon,
      iconPadding: iconPadding,
      iconColor: iconColor,
      title: title,
      titlePadding: titlePadding,
      titleTextStyle: titleTextStyle,
      content: content,
      contentPadding: contentPadding,
      contentTextStyle: contentTextStyle,
      actions: actions,
      actionsPadding: actionsPadding,
      actionsAlignment: actionsAlignment,
      actionsOverflowAlignment: actionsOverflowAlignment,
      actionsOverflowDirection: actionsOverflowDirection,
      actionsOverflowButtonSpacing: actionsOverflowButtonSpacing,
      buttonPadding: buttonPadding,
      backgroundColor: backgroundColor,
      elevation: elevation,
      shadowColor: shadowColor,
      surfaceTintColor: surfaceTintColor,
      semanticLabel: semanticLabel,
      insetPadding: insetPadding,
      clipBehavior: clipBehavior,
      shape: shape,
      alignment: alignment,
      constraints: constraints,
      scrollable: scrollable,
    );
  }

  Widget _buildGlass(BuildContext context) {
    final theme = Theme.of(context);
    final dialogTheme = theme.dialogTheme;
    final textDirection = Directionality.maybeOf(context);

    Widget? iconWidget;
    if (icon != null) {
      final belowIsTitle = title != null;
      final belowIsContent = !belowIsTitle && content != null;
      iconWidget = Padding(
        padding:
            iconPadding?.resolve(textDirection) ??
            EdgeInsets.only(
              left: 24,
              top: 24,
              right: 24,
              bottom: belowIsTitle ? 16 : (belowIsContent ? 0 : 24),
            ),
        child: IconTheme(
          data: IconThemeData(
            color:
                iconColor ??
                dialogTheme.iconColor ??
                theme.colorScheme.secondary,
          ),
          child: icon!,
        ),
      );
    }

    Widget? titleWidget;
    if (title != null) {
      titleWidget = Padding(
        padding:
            titlePadding?.resolve(textDirection) ??
            EdgeInsets.only(
              left: 28,
              top: icon == null ? 20 : 0,
              right: 28,
              bottom: content == null ? 20 : 6,
            ),
        child: DefaultTextStyle(
          style: GlassTypography.platterTitle(
            context,
            titleTextStyle ??
                dialogTheme.titleTextStyle ??
                theme.textTheme.titleMedium ??
                const TextStyle(),
          ),
          textAlign: icon == null ? TextAlign.start : TextAlign.center,
          child: Semantics(
            namesRoute: false,
            container: true,
            child: title,
          ),
        ),
      );
    }

    Widget? contentWidget;
    if (content != null) {
      contentWidget = Padding(
        padding:
            contentPadding?.resolve(textDirection) ??
            EdgeInsets.only(
              left: 28,
              top: 6,
              right: 28,
              bottom: 16,
            ),
        child: DefaultTextStyle(
          style: GlassTypography.body(
            context,
            contentTextStyle ??
                dialogTheme.contentTextStyle ??
                theme.textTheme.bodyMedium ??
                const TextStyle(),
          ),
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            child: content,
          ),
        ),
      );
    }

    Widget? actionsWidget;
    if (actions != null) {
      final spacing = (buttonPadding?.horizontal ?? 16) / 2;
      actionsWidget = Padding(
        padding:
            actionsPadding ??
            dialogTheme.actionsPadding ??
            const EdgeInsets.fromLTRB(12, 4, 12, 6),
        child: OverflowBar(
          alignment: actionsAlignment ?? MainAxisAlignment.end,
          spacing: spacing,
          overflowAlignment:
              actionsOverflowAlignment ?? OverflowBarAlignment.end,
          overflowDirection: actionsOverflowDirection ?? VerticalDirection.down,
          overflowSpacing: actionsOverflowButtonSpacing ?? 0,
          children: actions!,
        ),
      );
    }

    final List<Widget> columnChildren;
    if (scrollable) {
      columnChildren = <Widget>[
        if (title != null || content != null)
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (iconWidget != null) iconWidget,
                  if (titleWidget != null) titleWidget,
                  if (contentWidget != null) contentWidget,
                ],
              ),
            ),
          ),
        if (actionsWidget != null) actionsWidget,
      ];
    } else {
      columnChildren = <Widget>[
        if (iconWidget != null) iconWidget,
        if (titleWidget != null) titleWidget,
        if (contentWidget != null) Flexible(child: contentWidget),
        if (actionsWidget != null) actionsWidget,
      ];
    }

    final child = IntrinsicWidth(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: columnChildren,
      ),
    );
    final resolvedInset =
        insetPadding ??
        dialogTheme.insetPadding ??
        const EdgeInsets.symmetric(horizontal: 40, vertical: 24);
    final morph = GlassDialogMorphScope.maybeOf(context);
    if (morph != null) {
      morph.slot.config = GlassDialogMorphConfig(
        label:
            semanticLabel ?? MaterialLocalizations.of(context).alertDialogLabel,
        insetPadding: resolvedInset,
        clipBehavior: clipBehavior ?? dialogTheme.clipBehavior ?? Clip.none,
        alignment: alignment,
        constraints: constraints,
      );
      return _glassDialogMorphBody(
        context: context,
        constraints: constraints,
        child: child,
      );
    }
    return _glassDialogPlatter(
      context: context,
      label:
          semanticLabel ?? MaterialLocalizations.of(context).alertDialogLabel,
      insetPadding: resolvedInset,
      clipBehavior: clipBehavior ?? dialogTheme.clipBehavior ?? Clip.none,
      shape: shape,
      alignment: alignment,
      constraints: constraints,
      child: child,
    );
  }
}

/// Drop-in replacement for [SimpleDialog] that renders the iOS 26/27 glass
/// platter while [GlassEffect] is on. See [GlassAlertDialog].
class GlassSimpleDialog extends StatelessWidget {
  const GlassSimpleDialog({
    super.key,
    this.title,
    this.titlePadding,
    this.titleTextStyle,
    this.children,
    this.contentPadding,
    this.contentTextStyle,
    this.backgroundColor,
    this.elevation,
    this.shadowColor,
    this.surfaceTintColor,
    this.semanticLabel,
    this.insetPadding,
    this.clipBehavior,
    this.shape,
    this.alignment,
    this.constraints,
  });

  final Widget? title;
  final EdgeInsetsGeometry? titlePadding;
  final TextStyle? titleTextStyle;
  final List<Widget>? children;
  final EdgeInsetsGeometry? contentPadding;
  final TextStyle? contentTextStyle;
  final Color? backgroundColor;
  final double? elevation;
  final Color? shadowColor;
  final Color? surfaceTintColor;
  final String? semanticLabel;
  final EdgeInsets? insetPadding;
  final Clip? clipBehavior;
  final ShapeBorder? shape;
  final AlignmentGeometry? alignment;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    return GlassOpticsBuilder(
      builder: (context) {
        if (!GlassEffect.isActive) {
          return _buildMaterial(context);
        }
        return _buildGlass(context);
      },
    );
  }

  Widget _buildMaterial(BuildContext context) {
    return SimpleDialog(
      title: title,
      titlePadding: titlePadding ?? const EdgeInsets.fromLTRB(24, 24, 24, 0),
      titleTextStyle: titleTextStyle,
      children: children,
      contentPadding: contentPadding ?? const EdgeInsets.fromLTRB(0, 12, 0, 16),
      contentTextStyle: contentTextStyle,
      backgroundColor: backgroundColor,
      elevation: elevation,
      shadowColor: shadowColor,
      surfaceTintColor: surfaceTintColor,
      semanticLabel: semanticLabel,
      insetPadding: insetPadding,
      clipBehavior: clipBehavior,
      shape: shape,
      alignment: alignment,
      constraints: constraints,
    );
  }

  Widget _buildGlass(BuildContext context) {
    final theme = Theme.of(context);
    final dialogTheme = theme.dialogTheme;
    final textDirection = Directionality.maybeOf(context);
    final label =
        semanticLabel ?? MaterialLocalizations.of(context).dialogLabel;

    Widget? titleWidget;
    if (title != null) {
      titleWidget = Padding(
        padding:
            titlePadding?.resolve(textDirection) ??
            const EdgeInsets.fromLTRB(28, 20, 28, 12),
        child: DefaultTextStyle(
          style: GlassTypography.platterTitle(
            context,
            titleTextStyle ??
                dialogTheme.titleTextStyle ??
                theme.textTheme.titleMedium ??
                const TextStyle(),
          ),
          child: Semantics(
            namesRoute: false,
            container: true,
            child: title,
          ),
        ),
      );
    }

    Widget? contentWidget;
    if (children != null) {
      final pad = (contentPadding ?? const EdgeInsets.all(12)).resolve(
        textDirection,
      );
      // Rows are drawn with the same 12dp platter inset the glass menus use,
      // so a call site that only asked for vertical padding still lines its
      // rows up with the title and with every other settings overlay.
      final glassPad = EdgeInsets.fromLTRB(
        math.max(pad.left, 12),
        pad.top,
        math.max(pad.right, 12),
        pad.bottom,
      );
      contentWidget = Flexible(
        child: SingleChildScrollView(
          padding: glassPad,
          child: ListTileTheme(
            data: glassListTileTheme(context),
            child: DefaultTextStyle(
              style:
                  contentTextStyle ??
                  dialogTheme.contentTextStyle ??
                  theme.textTheme.bodyMedium ??
                  const TextStyle(),
              child: ListBody(children: children!),
            ),
          ),
        ),
      );
    }

    final child = IntrinsicWidth(
      stepWidth: 56,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (titleWidget != null) titleWidget,
          if (contentWidget != null) contentWidget,
        ],
      ),
    );
    final resolvedInset =
        insetPadding ??
        dialogTheme.insetPadding ??
        const EdgeInsets.symmetric(horizontal: 40, vertical: 24);
    final morph = GlassDialogMorphScope.maybeOf(context);
    if (morph != null) {
      morph.slot.config = GlassDialogMorphConfig(
        label: label,
        insetPadding: resolvedInset,
        clipBehavior: clipBehavior ?? dialogTheme.clipBehavior ?? Clip.none,
        alignment: alignment,
        constraints: constraints,
      );
      return _glassDialogMorphBody(
        context: context,
        constraints: constraints,
        child: child,
      );
    }
    return _glassDialogPlatter(
      context: context,
      label: label,
      insetPadding: resolvedInset,
      clipBehavior: clipBehavior ?? dialogTheme.clipBehavior ?? Clip.none,
      shape: shape,
      alignment: alignment,
      constraints: constraints,
      child: child,
    );
  }
}

/// The dialog body that sits inside either the app-owned glass platter or the
/// morph presenter's single morphing glass layer.
Widget _glassDialogMorphBody({
  required BuildContext context,
  required BoxConstraints? constraints,
  required Widget child,
}) {
  return Material(
    type: MaterialType.transparency,
    child: ListTileTheme(
      data: glassListTileTheme(context),
      child: ConstrainedBox(
        constraints: constraints ?? const BoxConstraints(minWidth: 280),
        child: child,
      ),
    ),
  );
}

/// The glass platter shared by [GlassAlertDialog] and [GlassSimpleDialog].
///
/// [Dialog] still handles the route, insets and centring, but its `Material`
/// is made transparent; the glass is drawn inside the child so it hugs the
/// content instead of filling the screen. The inner transparent [Material]
/// keeps ink splashes of buttons and list rows above the glass, where they
/// stay visible.
Widget _glassDialogPlatter({
  required BuildContext context,
  required String label,
  required EdgeInsets insetPadding,
  required Clip clipBehavior,
  required ShapeBorder? shape,
  required AlignmentGeometry? alignment,
  required BoxConstraints? constraints,
  required Widget child,
}) {
  final platter = GlassContainer(
    useOwnLayer: true,
    // Follows the app's single render tier so dialogs refract like every
    // other glass surface; the constant lives in GlassEffect.quality.
    quality: GlassEffect.quality,
    settings: glassOverlaySettings(context),
    shape: const LiquidRoundedSuperellipse(borderRadius: _glassDialogRadius),
    clipBehavior: Clip.antiAlias,
    child: _glassDialogMorphBody(
      context: context,
      constraints: constraints,
      child: child,
    ),
  );
  Widget buildDialog(
    BuildContext context,
    Animation<double> animation,
    ValueChanged<Size> onPlatterSize,
  ) {
    final reduce = isMotionDisabled(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      insetPadding: insetPadding,
      clipBehavior: clipBehavior,
      shape:
          shape ??
          const LiquidRoundedSuperellipse(borderRadius: _glassDialogRadius),
      alignment: alignment,
      constraints: constraints,
      // The glass shader materializes on top of the scale, so the platter
      // condenses into place instead of appearing at full strength on the
      // first frame. The entrance owns the scale, hence `scaleFrom: 1.0`.
      child: reduce
          ? platter
          : GlassMaterializeTransition(
              animation: animation,
              scaleFrom: 1.0,
              contentSigma: 6.0,
              child: _PlatterExtent(onExtent: onPlatterSize, child: platter),
            ),
    );
  }

  final reduce = isMotionDisabled(context);
  return Semantics(
    scopesRoute: true,
    explicitChildNodes: true,
    namesRoute: true,
    label: label,
    // The route only cross-fades, so the platter is given its own entrance:
    // it grows out of the point that was last touched and condenses into
    // place, which is the same idea as the menu morph, only radial. A dialog
    // opened without a touch (a shortcut, a controller) simply fades up where
    // it lands. Under reduced motion the platter is laid out directly: no
    // entrance builder, no transform, no materialize listener.
    child: reduce
        ? buildDialog(
            context,
            const AlwaysStoppedAnimation<double>(1.0),
            (_) {},
          )
        : _GlassDialogEntrance(builder: buildDialog),
  );
}

/// Grows a dialog out of the point that was last touched.
///
/// Material's dialog route is a plain cross-fade, which reads as the platter
/// simply popping into the middle of the screen. This scales the platter up
/// from 65 % and drifts it a short way toward the touch, so the window appears
/// to come from the row that opened it while still opening in place: the
/// travel is capped at [_GlassDialogEntranceState._maxTravel], because a
/// trigger in a screen corner is otherwise half a display away and the dialog
/// would look like it flies in from the edge.
///
/// It reads the route's own animation rather than owning a controller, so the
/// grow and the route's fade are one motion on one clock: [showGlassDialog]
/// stretches that animation to [GlassMotion.dialogRiseDuration] while the
/// effect is on, and a dialog pushed by anything else simply inherits that
/// route's timing.
///
/// The grow is normalised by the platter's own size: every dialog runs on the
/// same 333 ms clock, so a grow of a fixed percentage moves a tall platter's
/// corners several times further than a short one's in the same time, and the
/// tall one reads as snapping open while the short one looks smooth. Holding
/// the corner travel constant instead keeps the perceived speed the same at
/// any size, which is also what iOS does — large panels barely scale.
class _GlassDialogEntrance extends StatefulWidget {
  const _GlassDialogEntrance({required this.builder});

  final Widget Function(
    BuildContext context,
    Animation<double> animation,
    ValueChanged<Size> onPlatterSize,
  )
  builder;

  @override
  State<_GlassDialogEntrance> createState() => _GlassDialogEntranceState();
}

class _GlassDialogEntranceState extends State<_GlassDialogEntrance> {
  /// Longest distance the platter drifts toward the touch that opened it.
  ///
  /// A dialog comes to rest in the middle of the screen, so the touch is only
  /// a hint of where it came from. A button in a screen corner sits half a
  /// display away from that resting place, and travelling the whole distance
  /// reads as the window flying in from the edge rather than opening in place.
  static const double _maxTravel = 48.0;

  /// Corner travel the grow is tuned to, in logical pixels.
  ///
  /// The 35 % grow was tuned on the 320 x 280 alert platter, whose corners sit
  /// 213 px from the centre, so this is what that platter's corner covers.
  static const double _referenceTravel = 74.0;

  /// Bounds on the grow: a tiny platter must still read as arriving, and a
  /// near-full-screen one must not visibly shrink.
  static const double _minGrow = 0.06;
  static const double _maxGrow = 0.35;

  /// Half-diagonal of the laid-out platter, known from the frame after the
  /// first layout. Until then the reference grow is used, which is exactly the
  /// old behaviour for the alert-sized platters that make up most dialogs.
  double? _platterRadius;

  /// Fixed at mount: the finger that opened this dialog is the one the
  /// platter grows out of, even if the content rebuilds mid-flight.
  late final Offset? _origin = _DialogTouchOrigin.fresh();

  void _measurePlatter(Size size) {
    if (size.isEmpty) return;
    final radius = Offset(size.width, size.height).distance / 2;
    if (radius <= 0 || radius == _platterRadius) return;
    setState(() => _platterRadius = radius);
  }

  @override
  Widget build(BuildContext context) {
    if (isMotionDisabled(context)) {
      return widget.builder(
        context,
        const AlwaysStoppedAnimation<double>(1.0),
        _measurePlatter,
      );
    }
    final animation =
        ModalRoute.of(context)?.animation ??
        const AlwaysStoppedAnimation<double>(1.0);
    final origin = _origin;
    final centre = MediaQuery.sizeOf(context).center(Offset.zero);
    final travel = origin == null ? Offset.zero : _clampTravel(origin - centre);
    final radius = _platterRadius;
    final grow = radius == null
        ? _maxGrow
        : (_referenceTravel / radius).clamp(_minGrow, _maxGrow).toDouble();
    return AnimatedBuilder(
      animation: animation,
      // Built once, not per frame: the dialog subtree must not rebuild 60
      // times for one entrance.
      child: widget.builder(context, animation, _measurePlatter),
      builder: (context, child) {
        // `showGlassDialog` hands the route an `AnimationStyle` and the route
        // applies that curve when it creates its animation, so the value is
        // read as-is — the same value the platter's materialize transition
        // uses. Curving it again stacked two `easeOutQuart`s into
        // `1 - (1 - t)^16`, which put ~95 % of the travel in the first 60 ms:
        // invisible on a short platter, a hard snap on a tall one.
        final t = animation.value;
        // Scaling the full-screen `Dialog` box scales the centred platter
        // about the screen centre, which is where it comes to rest.
        return Transform.translate(
          offset: travel * (1 - t),
          child: Transform.scale(scale: 1 - grow * (1 - t), child: child!),
        );
      },
    );
  }

  static Offset _clampTravel(Offset delta) {
    final distance = delta.distance;
    if (distance <= _maxTravel) return delta;
    return delta * (_maxTravel / distance);
  }
}

/// Reports the laid-out size of its child one frame after laying it out.
///
/// The entrance sits above the platter and needs its extent to size the grow,
/// but a dialog's size only exists once the route has laid it out. The report
/// therefore arrives one frame late, which the materialize effect hides: the
/// glass is still at zero visibility on the frame the correction lands.
class _PlatterExtent extends StatefulWidget {
  const _PlatterExtent({required this.onExtent, required this.child});

  final ValueChanged<Size> onExtent;
  final Widget child;

  @override
  State<_PlatterExtent> createState() => _PlatterExtentState();
}

class _PlatterExtentState extends State<_PlatterExtent> {
  /// The entrance is a one-shot, so only the size it starts from matters. A
  /// platter that later grows (an `AnimatedSize` inside the dialog) would
  /// otherwise rebuild the whole dialog subtree on every frame of that grow.
  bool _reported = false;

  @override
  Widget build(BuildContext context) {
    if (_reported) return widget.child;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _reported) return;
      final size = context.size;
      if (size == null || size.isEmpty) return;
      _reported = true;
      widget.onExtent(size);
    });
    return widget.child;
  }
}

/// Remembers where the finger last landed.
///
/// A dialog is opened from a tap, but by the time its route builds the tap is
/// already gone and nothing in the widget tree still holds it. A global
/// pointer route is the one place it survives; it is installed on the first
/// glass dialog and costs a single branch per pointer event.
class _DialogTouchOrigin {
  static Offset? _position;
  static DateTime? _at;
  static bool _installed = false;

  static void _install() {
    if (_installed) return;
    _installed = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute((event) {
      if (event is PointerDownEvent) {
        _position = event.position;
        _at = DateTime.now();
      }
    });
  }

  /// The touch that opened this dialog, or null when it was opened some other
  /// way (a shortcut, a controller) or the last touch is already stale.
  static Offset? fresh() {
    _install();
    final at = _at;
    final position = _position;
    if (at == null || position == null) return null;
    if (DateTime.now().difference(at) > const Duration(milliseconds: 900)) {
      return null;
    }
    return position;
  }
}

import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

const double _glassSheetTopRadius = GlassRadii.platter;

/// Drop-in replacement for [showModalBottomSheet] that draws the sheet on a
/// liquid glass platter while [GlassEffect] is on.
///
/// The sheet's own [Material] is made transparent and the caller's builder is
/// wrapped in a [GlassContainer] whose top corners follow the sheet radius, so
/// every call site gets the same treatment without touching its content. The
/// inner transparent [Material] keeps list-row and button ink splashes above
/// the glass, where they stay visible.
///
/// The builder is also wrapped in a [ListTileTheme] that gives its rows the
/// [GlassOverlayMetrics] geometry (44dp, 24dp radius, 16dp inset, 12dp icon
/// gap), so a sheet written with plain [ListTile]s reads as the same control
/// as the [SettingOverlayRow]s used by glass dialogs. Text styles are left to
/// the rows, and the whole theme only exists on the glass branch.
Future<T?> showGlassModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  String? barrierLabel,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  Color? barrierColor,
  bool isScrollControlled = false,
  double scrollControlDisabledMaxHeightRatio = 9 / 16,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  RouteSettings? routeSettings,
  AnimationController? transitionAnimationController,
  Offset? anchorPoint,
  bool? requestFocus,
}) {
  if (!GlassEffect.isActive) {
    return showModalBottomSheet<T>(
      context: context,
      builder: builder,
      backgroundColor: backgroundColor,
      barrierLabel: barrierLabel,
      elevation: elevation,
      shape: shape,
      clipBehavior: clipBehavior,
      constraints: constraints,
      barrierColor: barrierColor,
      isScrollControlled: isScrollControlled,
      scrollControlDisabledMaxHeightRatio: scrollControlDisabledMaxHeightRatio,
      useRootNavigator: useRootNavigator,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      showDragHandle: showDragHandle,
      useSafeArea: useSafeArea,
      routeSettings: routeSettings,
      transitionAnimationController: transitionAnimationController,
      anchorPoint: anchorPoint,
      requestFocus: requestFocus,
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierLabel: barrierLabel,
    elevation: 0,
    // The glass platter clips itself; the sheet's Material must not cut it
    // with the opaque theme shape.
    clipBehavior: Clip.none,
    constraints: constraints,
    barrierColor: barrierColor,
    isScrollControlled: isScrollControlled,
    scrollControlDisabledMaxHeightRatio: scrollControlDisabledMaxHeightRatio,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    showDragHandle: showDragHandle,
    useSafeArea: useSafeArea,
    routeSettings: routeSettings,
    transitionAnimationController: transitionAnimationController,
    anchorPoint: anchorPoint,
    requestFocus: requestFocus,
    builder: (context) {
      final platter = GlassContainer(
        useOwnLayer: true,
        // `standard` is the package's own choice for modal sheets: the premium
        // pipeline re-captures the backdrop on every frame, which a tall
        // scrolling sheet cannot afford.
        quality: GlassQuality.standard,
        settings: glassOverlaySettings(context),
        shape: const LiquidVerticalRoundedSuperellipse(
          topRadius: _glassSheetTopRadius,
          bottomRadius: 0,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: ListTileTheme.merge(
            // `merge` takes the fields, not a `ListTileThemeData`: the sheet
            // keeps the app-wide tile theme and only takes the glass geometry.
            minTileHeight: GlassOverlayMetrics.rowHeight,
            minLeadingWidth: 0,
            contentPadding: GlassOverlayMetrics.rowPadding,
            horizontalTitleGap: GlassOverlayMetrics.iconGap,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(
                Radius.circular(GlassOverlayMetrics.rowRadius),
              ),
            ),
            child: builder(context),
          ),
        ),
      );
      // The route slides the sheet up; materializing the glass on the same
      // animation makes it condense as it rises instead of arriving already
      // at full strength. The route owns the motion, hence `scaleFrom: 1.0`.
      final routeAnimation = ModalRoute.of(context)?.animation;
      return routeAnimation == null
          ? platter
          : GlassMaterializeTransition(
              animation: routeAnimation,
              scaleFrom: 1.0,
              contentSigma: 6.0,
              child: platter,
            );
    },
  );
}

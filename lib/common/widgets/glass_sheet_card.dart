import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The card a video bottom sheet draws on.
///
/// The sheets over the player keep their rows, sliders and paddings; only the
/// surface under them changes, so 弹幕设置, 字幕设置 and the quality pickers read
/// as the same glass control as the rest of the app instead of as opaque
/// panels over the video. With the effect off the card is the Material card
/// the player has always used.
class GlassSheetCard extends StatelessWidget {
  const GlassSheetCard({super.key, required this.child, this.margin});

  final Widget child;

  /// The gap the card keeps from the sheet's edges; a sheet that already
  /// pads itself around the card leaves this null.
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final card = GlassAdaptive(
      material: (context) => Material(
        clipBehavior: Clip.hardEdge,
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        child: child,
      ),
      // The transparent Material keeps list-row and button splashes above the
      // glass, where they stay visible.
      glass: (context) => GlassContainer(
        useOwnLayer: true,
        quality: GlassQuality.standard,
        settings: glassOverlaySettings(context),
        shape: const LiquidRoundedSuperellipse(
          borderRadius: GlassRadii.platter,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: ListTileTheme(
            data: glassListTileTheme(context),
            child: child,
          ),
        ),
      ),
    );
    final margin = this.margin;
    return margin == null ? card : Padding(padding: margin, child: card);
  }
}

/// A full-height sheet page over the player, glass while the effect is on.
///
/// Panels such as 选集, 稍后再看, 笔记 and 分段信息 were written as opaque
/// `Material(color: surface)` pages. In the glass preset they share the same
/// top-rounded platter as [GlassSheetCard] and [showGlassModalBottomSheet], and
/// their list rows inherit the overlay row theme; with the effect off the
/// original opaque surface stays.
class GlassSheetSurface extends StatelessWidget {
  const GlassSheetSurface({
    super.key,
    required this.child,
    this.materialBuilder,
  });

  final Widget child;

  /// Builds the glass-off surface; defaults to a surface-coloured [Material].
  final WidgetBuilder? materialBuilder;

  @override
  Widget build(BuildContext context) {
    return GlassAdaptive(
      material:
          materialBuilder ??
          (context) => Material(
            color: Theme.of(context).colorScheme.surface,
            child: child,
          ),
      glass: (context) => GlassContainer(
        useOwnLayer: true,
        quality: GlassQuality.standard,
        settings: glassOverlaySettings(context),
        shape: const LiquidVerticalRoundedSuperellipse(
          topRadius: GlassRadii.platter,
          bottomRadius: 0,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: ListTileTheme(
            data: glassListTileTheme(context),
            child: child,
          ),
        ),
      ),
    );
  }
}

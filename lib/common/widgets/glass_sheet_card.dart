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
          child: child,
        ),
      ),
    );
    final margin = this.margin;
    return margin == null ? card : Padding(padding: margin, child: card);
  }
}

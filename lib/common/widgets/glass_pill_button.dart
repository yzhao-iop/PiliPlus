import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The app's single prominent action pill.
///
/// Follow buttons and other call-to-action pills share this class, so tuning
/// it here changes every one of them at once. With the glass effect on it
/// renders the reference package's lens — iOS 26's `glassProminent` while the
/// action is available, the lighter `.glass` for a secondary state such as
/// "已关注"; with the effect off the caller's Material [fallback] renders
/// unchanged.
class GlassPillButton extends StatelessWidget {
  const GlassPillButton({
    super.key,
    required this.onPressed,
    required this.child,
    required this.fallback,
    this.prominent = true,
    this.tintColor,
    this.height = 36,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    this.semanticLabel,
  });

  final VoidCallback? onPressed;

  /// Content drawn on the lens; pass text (and icons) whose colours contrast
  /// with the current state, since the lens itself only supplies the surface.
  final Widget child;

  /// Rendered instead when the glass effect is off, so the call site keeps its
  /// Material look for users who disable the effect.
  final Widget fallback;

  /// Uses the heavier, more opaque glass of a primary call to action. Pass
  /// `false` for a secondary state so the lens stays light.
  final bool prominent;

  /// Accent flooded through the prominent lens, usually
  /// `colorScheme.primary`.
  final Color? tintColor;

  final double height;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          return fallback;
        }
        return GlassButton.custom(
          onTap: onPressed ?? () {},
          enabled: onPressed != null,
          height: height,
          style: prominent
              ? GlassButtonStyle.prominent
              : GlassButtonStyle.filled,
          tintColor: prominent ? tintColor : null,
          useOwnLayer: true,
          // Small surface that animates on press, so the single-pass shader
          // keeps the whole interaction on the frame budget; premium captures
          // a texture every frame and is documented as unsuitable here.
          quality: GlassQuality.standard,
          // A capsule, not a true ellipse: an oval stretched across a wide row
          // reads as a squashed lens, while this keeps the straight top and
          // bottom edges a button needs. The shader clamps the radius to half
          // the height, so any width still ends in perfect semicircles.
          shape: LiquidRoundedRectangle(borderRadius: height / 2),
          label: semanticLabel ?? '',
          child: Padding(padding: padding, child: child),
        );
      },
    );
  }
}

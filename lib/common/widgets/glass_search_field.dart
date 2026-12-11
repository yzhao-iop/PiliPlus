import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:material_ui/material_ui.dart';

/// Puts a search [TextField] in a floating capsule, the same shape as the
/// search bar on the home page.
///
/// Search pages used to place a borderless field straight on the ambient
/// background, which left the hint and the caret floating with no surface of
/// their own. The capsule gives the field a readable backing on every search
/// page and turns it into glass when the effect is on; with the effect off it
/// falls back to the same lightly tinted capsule, so the field never loses its
/// outline.
class GlassSearchField extends StatelessWidget {
  const GlassSearchField({
    super.key,
    required this.child,
    this.borderRadius = 24,
    this.verticalPadding = 4,
  });

  /// The search field itself, normally a borderless [TextField].
  final Widget child;

  final double borderRadius;

  /// Space above and below the capsule inside the app bar toolbar.
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    // The hint and caret used to sit a few pixels from the capsule's edge;
    // the left inset gives them the same breathing room the home search bar
    // gets from its leading icon.
    const inner = EdgeInsets.only(left: 14, right: 4);
    final colorScheme = ColorScheme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: verticalPadding),
      child: GlassSurface(
        borderRadius: borderRadius,
        padding: inner,
        settings: glassOverlaySettings(context),
        fallback: DecoratedBox(
          decoration: ShapeDecoration(
            color: colorScheme.onSecondaryContainer.withValues(alpha: 0.05),
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(borderRadius),
            ),
          ),
          child: Padding(padding: inner, child: child),
        ),
        child: child,
      ),
    );
  }
}

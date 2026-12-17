import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// A floating action button whose surface is a liquid glass lens.
///
/// A floating control over scrolling content is what the package calls a
/// glass target, while the list itself stays opaque. The button is the
/// package's own [GlassIconButton], so the press glow, squash animation and
/// icon contrast come from the reference implementation.
class GlassFab extends StatelessWidget {
  const GlassFab({
    super.key,
    required this.onPressed,
    required this.icon,
    this.tooltip,
    this.size = 56,
  });

  final VoidCallback onPressed;
  final Widget icon;
  final String? tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          return FloatingActionButton(
            heroTag: null,
            onPressed: onPressed,
            tooltip: tooltip,
            child: icon,
          );
        }
        final Widget button = GlassIconButton(
          icon: icon,
          onPressed: onPressed,
          size: size,
          iconColor: ColorScheme.of(context).onSurface,
          useOwnLayer: true,
          // Floating chrome shares the app's single render tier and tuned
          // optics (opacity and refraction) so it matches every other glass
          // surface.
          quality: GlassEffect.quality,
          settings: glassOverlaySettings(context),
          semanticLabel: tooltip,
        );
        return tooltip == null
            ? button
            : Tooltip(message: tooltip!, child: button);
      },
    );
  }
}

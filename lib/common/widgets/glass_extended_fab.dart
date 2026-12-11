import 'package:PiliPlus/common/widgets/glass_pill_button.dart';
import 'package:material_ui/material_ui.dart';

/// The app's page-level extended action pill, formerly a
/// [FloatingActionButton.extended].
///
/// Every page that floats a labelled action over its content renders through
/// this class, so the lens and the Material fallback are tuned in one place.
/// The pill keeps the FAB's icon-plus-label layout: an 18 dp leading glyph and
/// the label at 14 sp, both drawn in `onSurface` because the lens only
/// supplies the surface.
class GlassExtendedFab extends StatelessWidget {
  const GlassExtendedFab({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.tooltip,
    this.height = 44,
  });

  final VoidCallback? onPressed;

  /// The label text; pass an `Obx` when the text changes with state.
  final Widget label;

  /// Leading glyph, drawn at 18 dp on the lens.
  final IconData? icon;

  final String? tooltip;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final pill = GlassPillButton(
      onPressed: onPressed,
      prominent: false,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      semanticLabel: tooltip,
      child: Row(
        mainAxisSize: .min,
        spacing: 8,
        children: [
          if (icon != null)
            Icon(icon, size: 18, color: colorScheme.onSurface),
          DefaultTextStyle.merge(
            style: TextStyle(fontSize: 14, color: colorScheme.onSurface),
            child: label,
          ),
        ],
      ),
      fallback: FloatingActionButton.extended(
        onPressed: onPressed,
        icon: icon == null ? null : Icon(icon, size: 20),
        label: label,
        tooltip: tooltip,
      ),
    );
    return tooltip == null ? pill : Tooltip(message: tooltip!, child: pill);
  }
}

import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// One inset group of settings rows.
///
/// This is the pattern the main settings page has used from the start: the
/// rows sit on a flat, opaque card (iOS draws grouped lists flat; a refractive
/// card under every row would also cost a shader layer per group), while the
/// controls on top stay lifted glass lenses. Every settings page shares it so
/// a second-level page cannot drift away from the main one.
///
/// With the effect off it renders the rows as they were before, or [fallback]
/// when a page had its own container.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
    this.fallback,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  /// Rendered instead of the rows while the effect is off; defaults to the
  /// same rows without the card.
  final Widget? fallback;

  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: crossAxisAlignment,
      children: children,
    );
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.activeRevision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          return fallback ?? Padding(padding: padding, child: column);
        }
        return GlassContainer.card(
          surfaceStyle: GlassSurfaceStyle.solid,
          padding: padding,
          clipBehavior: Clip.antiAlias,
          child: column,
        );
      },
    );
  }
}

/// The standard horizontal inset for a settings list.
///
/// Matches the main settings page: 12 logical pixels beside the screen edge,
/// plus whatever the display cutout takes.
EdgeInsets settingsGroupInset(BuildContext context) {
  final viewPadding = MediaQuery.viewPaddingOf(context);
  return EdgeInsets.only(
    left: viewPadding.left + 12,
    right: viewPadding.right + 12,
  );
}

/// The full padding for a settings page body.
EdgeInsets settingsGroupPadding(
  BuildContext context, {
  double top = 8,
  double bottom = 100,
}) {
  final viewPadding = MediaQuery.viewPaddingOf(context);
  return EdgeInsets.only(
    left: viewPadding.left + 12,
    right: viewPadding.right + 12,
    top: top,
    bottom: viewPadding.bottom + bottom,
  );
}

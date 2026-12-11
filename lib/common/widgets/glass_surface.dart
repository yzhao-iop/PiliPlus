import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Global switch for the liquid glass surfaces.
///
/// The optics come from `liquid_glass_widgets` (iOS 27 theme preset,
/// premium quality). Only floating chrome should be glass; page content
/// stays opaque so reading is not affected.
abstract final class GlassEffect {
  /// Bumped whenever the user toggles the effect, so every glass surface
  /// rebuilds and picks the new state up immediately.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Set once [LiquidGlassWidgets.initialize] succeeds in `main`.
  static bool initialized = false;

  static bool get isActive => initialized && Pref.enableGlassEffect;

  static void notifyChanged() => revision.value++;
}

/// Optics for floating surfaces that carry text over live content.
///
/// Mirrors how the package renders its own iOS 26/27 alert platters: the
/// preset's frost cloud (0.5 in light, 0.65 in dark) is raised to full
/// opacity so sharp background text cannot ghost through and wash the
/// labels out, while the preset's refraction, rim and tint are kept.
LiquidGlassSettings glassOverlaySettings(BuildContext context) {
  final base = Theme.maybeBrightnessOf(context) == Brightness.dark
      ? LiquidGlassSettings.ios27Dark
      : LiquidGlassSettings.ios27Light;
  return base.copyWith(frostOpacity: 1.0);
}

/// A liquid glass surface that falls back to [fallback] (or [child]) when
/// the effect is disabled or the renderer failed to initialize.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.fallback,
    this.borderRadius = 24,
    this.borderSide = BorderSide.none,
    this.padding,
    this.settings,
    this.quality = GlassQuality.premium,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;

  /// Rendered instead of the glass when the effect is off.
  final Widget? fallback;

  final double borderRadius;
  final BorderSide borderSide;
  final EdgeInsetsGeometry? padding;

  /// Optics override; when null the ambient iOS 27 theme preset applies.
  final LiquidGlassSettings? settings;

  final GlassQuality quality;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, child) {
        if (!GlassEffect.isActive) {
          return fallback ?? child!;
        }
        return GlassContainer(
          useOwnLayer: true,
          quality: quality,
          settings: settings,
          padding: padding,
          clipBehavior: clipBehavior,
          shape: LiquidRoundedSuperellipse(
            borderRadius: borderRadius,
            side: borderSide,
          ),
          child: child,
        );
      },
      child: child,
    );
  }
}

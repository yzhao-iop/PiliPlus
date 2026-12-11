import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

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
    this.quality = GlassQuality.premium,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;

  /// Rendered instead of the glass when the effect is off.
  final Widget? fallback;

  final double borderRadius;
  final BorderSide borderSide;
  final EdgeInsetsGeometry? padding;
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

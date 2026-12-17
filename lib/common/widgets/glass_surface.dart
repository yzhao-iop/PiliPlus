import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/glass_typography.dart';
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

  /// Opacity override used while the settings slider is being dragged; null
  /// when no preview is running.
  static double? previewOpacity;

  /// Refraction override used while the settings slider is being dragged.
  static double? previewRefraction;

  /// Opacity of every glass surface: the user's setting, or the live preview
  /// while the slider is held.
  static double get opacity =>
      (previewOpacity ?? Pref.glassOpacity).clamp(.3, 1.0);

  /// Configured refraction ratio of the preset, 0 (flat glass) to 1 (the
  /// iOS 27 preset), or the live preview while the slider is held.
  static double get refractionSetting =>
      (previewRefraction ?? Pref.glassRefraction).clamp(0.0, 1.0);

  /// Effective refraction applied to the glass optics: the configured ratio
  /// scaled by the opacity ratio, so turning the glass more transparent also
  /// softens its bend instead of leaving full refraction on a clear pane.
  static double get refraction =>
      (opacity * refractionSetting).clamp(0.0, 1.0);

  static bool get isActive => initialized && Pref.enableGlassEffect;

  /// Render tier requested by every glass surface in the app.
  ///
  /// The iOS 27 settings in [glassOverlaySettings] are tuned for
  /// [GlassQuality.premium]: backdrop capture, the paraxial lens, chromatic
  /// dispersion and rim light only exist in that shader. Every app call site
  /// reads this single constant, so switching it back to
  /// [GlassQuality.standard] drops real refraction everywhere at once.
  /// Non-Impeller renderers still fall back to the lightweight standard
  /// shader inside `AdaptiveGlass`.
  static const GlassQuality quality = GlassQuality.premium;

  static void notifyChanged() => revision.value++;
}

/// Optics for floating surfaces that carry text over live content.
///
/// The preset hides what scrolls underneath with two layers: a shallow frost
/// cloud (8 px, opacity 0.5 in light and 0.65 in dark) and the tint its
/// `glassColor` carries (a 53% white veil in light, 12% in dark), which the
/// engine tracks as the face-presence factor and dissolves toward a plain
/// blur as it drops. The tint is what dominates the look, so the user's
/// opacity fades both layers together: scaling only the frost, as this did
/// before, changed almost nothing on screen. Refraction follows the same
/// ratio, via [GlassEffect.refraction], so a clearer pane bends the page less;
/// rim and speculars stay untouched, so the surface still reads as glass at
/// any setting. The default is full opacity and refraction, which keeps the
/// preset exactly.
///
/// Both variants are rebuilt only when the opacity or refraction changes:
/// [LiquidGlassSettings] is immutable, so caching them keeps every glass
/// surface from allocating a fresh settings object on each build.
LiquidGlassSettings _overlayLight = LiquidGlassSettings.ios27Light;
LiquidGlassSettings _overlayDark = LiquidGlassSettings.ios27Dark;
double _overlayOpacity = -1;
double _overlayRefraction = -1;

LiquidGlassSettings glassOverlaySettings(BuildContext context) {
  final opacity = GlassEffect.opacity;
  final refraction = GlassEffect.refraction;
  if (opacity != _overlayOpacity || refraction != _overlayRefraction) {
    _overlayOpacity = opacity;
    _overlayRefraction = refraction;
    _overlayLight = _faded(
      LiquidGlassSettings.ios27Light,
      opacity,
      refraction,
    );
    _overlayDark = _faded(LiquidGlassSettings.ios27Dark, opacity, refraction);
  }
  return Theme.maybeBrightnessOf(context) == Brightness.dark
      ? _overlayDark
      : _overlayLight;
}

/// Scales the preset's two opacity-bearing layers by [opacity] and its
/// refractive index by [refraction].
///
/// `standardOpacityMultiplier` is deliberately left at 1: the standard
/// renderer applies it to `glassColor.a` on its own, so raising it here would
/// apply the same fade twice. The refractive index scales the excess over
/// 1.0, so 0 leaves a flat frosted pane and 1 keeps the preset exactly.
LiquidGlassSettings _faded(
  LiquidGlassSettings base,
  double opacity,
  double refraction,
) {
  return base.copyWith(
    frostOpacity: opacity,
    glassColor: base.glassColor.withValues(alpha: base.glassColor.a * opacity),
    refractiveIndex: 1.0 + (base.refractiveIndex - 1.0) * refraction,
  );
}

/// Lifts an accent to a tone that reads clearly on small glass controls.
///
/// The tonal palette of a neutral seed (blue-grey, grey) hands back a muted,
/// dark tone (e.g. `#495E8A`) that looks like a grey-black smudge on a glass
/// surface. Vivid accents pass through unchanged; muted ones are raised along
/// their own hue, and a colour with no hue at all falls back to the native
/// iOS green. Switches and prominent action pills share this one rule.
Color glassVividAccent(Color accent) {
  final hsv = HSVColor.fromColor(accent);
  if (hsv.saturation < 0.12) {
    return const Color(0xFF34C759);
  }
  if (hsv.saturation >= 0.55 && hsv.value >= 0.55) {
    return accent;
  }
  return hsv
      .withSaturation(math.max(hsv.saturation, 0.62))
      .withValue(math.max(hsv.value, 0.72))
      .toColor();
}

/// The flat backdrop behind the app while the glass effect is on.
///
/// Page scaffolds and app bars go transparent while the effect is on (see
/// `ThemeUtils`), so one opaque canvas-coloured layer sits behind the whole
/// navigator. It used to carry a top-primary to bottom-tertiary gradient to
/// give the chrome something to refract; on a dark theme that read as a bright
/// band at the top and bottom with pure black through the middle, and in light
/// themes it tinted every page. A uniform canvas colour keeps the background
/// indistinguishable from the non-glass app while the floating glass surfaces
/// still refract whatever content sits directly under them.
class GlassAmbientBackground extends StatelessWidget {
  const GlassAmbientBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          return const SizedBox.shrink();
        }
        final theme = Theme.of(context);
        // `canvasColor` rather than `surface`: it stays pure black under the
        // pure-black theme, so the backdrop never washes it out to grey.
        return RepaintBoundary(
          child: ColoredBox(color: theme.canvasColor),
        );
      },
    );
  }
}

/// Wraps a page root so the page carries the backdrop colour itself.
///
/// A page that paints its own solid backdrop stays opaque, so route transitions
/// slide one complete page over another instead of letting the previous
/// page's content show through a transparent one. Renders [child] unchanged
/// when the effect is off.
class GlassPageBackground extends StatelessWidget {
  const GlassPageBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, child) {
        if (!GlassEffect.isActive) return child!;
        return Stack(
          fit: StackFit.expand,
          children: [const GlassAmbientBackground(), child!],
        );
      },
      child: child,
    );
  }
}

/// The blur is constant, so build the filter once instead of on every frame.
final ui.ImageFilter _appBarBlur = ui.ImageFilter.blur(
  sigmaX: 20,
  sigmaY: 20,
  tileMode: ui.TileMode.clamp,
);

/// Glass backing for an app bar.
///
/// Material app bars are transparent while the glass effect is on (see
/// `ThemeUtils`), so a pinned bar would let scrolling content run directly
/// under its title. Pass it as `SliverAppBar.flexibleSpace` or
/// `AppBar.flexibleSpace`; when the effect is off it renders nothing, leaving
/// the bar exactly as it was.
///
/// This is the same treatment the reference package gives its own
/// `GlassAppBar` scroll-under surface: a heavy blur plus a strong surface
/// tint and a hairline, not a refractive platter. Refraction on a full-width
/// bar would distort the content it covers, which is exactly where text has
/// to stay crisp.
class GlassAppBarBacking extends StatelessWidget {
  const GlassAppBarBacking({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) return const SizedBox.shrink();
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return GlassFrostedBackdrop(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: (isDark ? Colors.white : Colors.black).withValues(
                    alpha: .10,
                  ),
                  width: .5,
                ),
              ),
            ),
            child: const SizedBox.expand(),
          ),
        );
      },
    );
  }
}

/// A frosted, non-refractive backdrop for content that scrolls under a
/// pinned or floating bar.
///
/// Full-width bars sit behind long stretches of text, so unlike
/// [GlassSurface] they must not refract what they cover. This blurs the
/// backdrop and lays a strong surface tint over it, which is the same
/// treatment the reference package gives its own `GlassAppBar`.
class GlassFrostedBackdrop extends StatelessWidget {
  const GlassFrostedBackdrop({super.key, required this.child, this.color});

  final Widget child;

  /// Surface colour to tint with; defaults to the theme canvas colour.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return ClipRect(
      child: BackdropFilter(
        filter: _appBarBlur,
        child: ColoredBox(
          color: (color ?? theme.canvasColor).withValues(
            alpha: isDark ? .72 : .80,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// The one corner-radius scale every glass surface uses.
///
/// Floating chrome comes in three kinds, and each kind keeps a single radius
/// so a dialog, a sheet, a menu, a search capsule and a toast cannot drift
/// apart screen by screen:
///
/// * [platter] — large floating surfaces: dialogs, bottom sheets and menus.
/// * [card] — content bars and cards that sit on a page.
/// * [chip] — small inline surfaces.
///
/// Capsules are not a constant: pass half the control's height through
/// [capsule], so the ends stay perfect semicircles at any size.
abstract final class GlassRadii {
  static const double platter = 28;
  static const double card = 16;
  static const double chip = 8;

  /// The capsule radius for a control of [height].
  static double capsule(double height) => height / 2;
}

/// The one set of measurements every second-level settings surface is drawn
/// to.
///
/// A settings row can expand into either a menu (a list of values) or a
/// popover (a slider, a checklist). Both use the same morph out of the row, so
/// they must also share a width, a row height, a text size and a press scale —
/// otherwise two rows on the same page open surfaces that read as two
/// different controls. Every number here is read from this class, never typed
/// at a call site.
abstract final class GlassOverlayMetrics {
  /// The platter width of a settings popover — a slider, a multi-select, or a
  /// picker of icons and colors.
  ///
  /// Fixed, not fitted: these hold controls rather than labels, so there is
  /// nothing to fit, and a panel that changed width from row to row is what
  /// makes a settings page feel assembled from parts. A menu of values does
  /// fit its labels instead — see `buildGlassMenu` — because a short menu
  /// padded out to this width reads as a half-empty column.
  static const double popoverWidth = 320;

  /// Height of one row inside a menu or popover.
  static const double rowHeight = 44;

  /// Radius of one row inside a menu or popover.
  static const double rowRadius = 24;

  /// Padding inside the platter, around its rows.
  static const EdgeInsets platterPadding = EdgeInsets.all(12);

  /// Padding inside one row, left/right, top/bottom.
  static const EdgeInsets rowPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 8,
  );

  /// Label size for a row, and for the value it carries.
  static const double titleSize = 14;

  /// Leading icon size inside a row.
  static const double iconSize = 17;

  /// Trailing check size on the row holding the current value.
  static const double checkSize = 18;

  /// The gap between a row's icon and its label.
  static const double iconGap = 12;

  /// How long a row takes to squash and wash when pressed.
  static const Duration pressDuration = Duration(milliseconds: 150);

  /// The scale a row squashes to while pressed.
  static const double pressScale = 0.98;
}

/// Row geometry for Material list rows embedded in a glass overlay.
///
/// Settings dialogs, sheets and menus build their rows from
/// `SettingOverlayRow` or `GlassMenuRow`, but a few surfaces still hand a
/// plain `ListTile`, `RadioListTile` or `CheckboxListTile` to a platter. This
/// theme gives those rows the same 44dp height, 16/8 padding, 12dp icon gap,
/// 24dp radius and glass typography as every other overlay row, so an embedded
/// list cannot fall back to Material's 56dp row inside glass.
ListTileThemeData glassListTileTheme(BuildContext context) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  return ListTileTheme.of(context).copyWith(
    minTileHeight: GlassOverlayMetrics.rowHeight,
    minLeadingWidth: 0,
    contentPadding: GlassOverlayMetrics.rowPadding,
    horizontalTitleGap: GlassOverlayMetrics.iconGap,
    iconColor: GlassTypography.iconColor(context),
    textColor: GlassTypography.primary(context).color,
    titleTextStyle: GlassTypography.primary(
      context,
      const TextStyle(fontSize: GlassOverlayMetrics.titleSize),
    ),
    subtitleTextStyle: GlassTypography.secondary(
      context,
      theme.textTheme.labelMedium ?? TextStyle(color: scheme.outline),
    ),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(
        Radius.circular(GlassOverlayMetrics.rowRadius),
      ),
    ),
  );
}

/// A liquid glass surface that falls back to [fallback] (or [child]) when
/// the effect is disabled or the renderer failed to initialize.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.fallback,
    this.borderRadius = GlassRadii.card,
    this.borderSide = BorderSide.none,
    this.padding,
    this.settings,
    this.quality = GlassEffect.quality,
    this.clipBehavior = Clip.antiAlias,
    this.clipExpansion = EdgeInsets.zero,
  });

  final Widget child;

  /// Rendered instead of the glass when the effect is off.
  final Widget? fallback;

  final double borderRadius;
  final BorderSide borderSide;
  final EdgeInsetsGeometry? padding;

  /// Optics override; when null the overlay optics apply — the iOS 27 preset
  /// faded to the user's glass opacity, the same pair dialogs and menus use.
  ///
  /// Leave it null unless a surface genuinely needs different optics. The
  /// opacity is resolved inside this widget's revision builder, so a surface
  /// follows the slider even when its parent never rebuilds; passing a
  /// pre-resolved object here would pin it to the opacity that was current
  /// when that parent last built.
  final LiquidGlassSettings? settings;

  final GlassQuality quality;
  final Clip clipBehavior;

  /// Extra space (logical pixels) the premium own layer keeps around its
  /// bounds, so an ancestor [Transform.scale] cannot hard-clip the glass.
  final EdgeInsets clipExpansion;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, child) {
        if (!GlassEffect.isActive) {
          return fallback ?? child!;
        }
        final shape = LiquidRoundedSuperellipse(
          borderRadius: borderRadius,
          side: borderSide,
        );
        final optics = settings ?? glassOverlaySettings(context);
        // A glass surface nested inside another glass surface (a selected
        // check/radio mark on a popover, dialog or sheet platter, for one)
        // must not mount a second premium layer: its BackdropFilter would sit
        // inside the parent's pass - and, during an opening morph, inside the
        // content's Opacity saveLayer - forcing an extra nested subpass over
        // the whole parent platter on every frame of the animation. Render the
        // tint-and-rim vibrancy fill the package uses for nested glass
        // instead, exactly as AdaptiveGlass does for its own grouped controls.
        final nestedInGlass =
            context
                .dependOnInheritedWidgetOfExactType<InheritedLiquidGlass>()
                ?.avoidsRefraction ??
            false;
        if (nestedInGlass) {
          return AdaptiveGlass.vibrancy(
            shape: shape,
            settings: optics,
            child: padding == null
                ? child!
                : Padding(padding: padding!, child: child),
          );
        }
        return GlassContainer(
          useOwnLayer: true,
          quality: quality,
          settings: optics,
          padding: padding,
          clipBehavior: clipBehavior,
          clipExpansion: clipExpansion,
          shape: shape,
          child: child,
        );
      },
      child: child,
    );
  }
}

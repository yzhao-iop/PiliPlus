import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/glass_typography.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Marks pages that paint an opaque full-screen glass backdrop.
///
/// Route transitions use this mark to cull an underlying page wherever an
/// incoming opaque page already covers it, without guessing from route types:
/// only pages that actually include [GlassAmbientBackground] (through
/// [SimpleScaffold], [GlassPageBackground] or their own build) qualify.
abstract final class GlassOpaquePage {
  static final Expando<bool> _marked = Expando<bool>('GlassOpaquePage');

  static void mark(Route<dynamic>? route) {
    if (route is PageRoute<dynamic>) _marked[route] = true;
  }

  static bool isMarked(Route<dynamic>? route) =>
      route != null && (_marked[route] ?? false);
}

/// Global switch for the liquid glass surfaces.
///
/// The optics come from `liquid_glass_widgets` (iOS 27 theme preset,
/// premium quality). Only floating chrome should be glass; page content
/// stays opaque so reading is not affected.
abstract final class GlassEffect {
  /// Bumped whenever the glass optics change: a committed setting or a live
  /// preview tick while a settings slider is dragged. Glass surfaces listen
  /// here (through [GlassOpticsBuilder]) so they pick up the new looks.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Bumped only when [isActive] is toggled on or off. Widgets that merely
  /// choose between the glass and Material branches listen here, so a live
  /// preview tick does not rebuild the static settings page around the
  /// slider.
  static final ValueNotifier<int> activeRevision = ValueNotifier<int>(0);

  /// Set once [LiquidGlassWidgets.initialize] succeeds in `main`.
  static bool initialized = false;

  /// Opacity override used while the settings slider is being dragged; null
  /// when no preview is running.
  static double? previewOpacity;

  /// Frost override used while the settings slider is being dragged.
  static double? previewFrost;

  /// Refraction override used while the settings slider is being dragged.
  static double? previewRefraction;

  /// Tint opacity of every glass surface: the user's setting, or the live
  /// preview while the slider is held.
  static double get opacity =>
      (previewOpacity ?? Pref.glassOpacity).clamp(.3, 1.0);

  /// Frost veil of every glass surface, 0 (clear refracting glass) to 1
  /// (full frost cloud), or the live preview while the slider is held.
  static double get frost => (previewFrost ?? Pref.glassFrost).clamp(0.0, 1.0);

  /// Configured refraction ratio of the preset, 0 (flat glass) to 1 (the
  /// iOS 27 preset), or the live preview while the slider is held.
  static double get refraction =>
      (previewRefraction ?? Pref.glassRefraction).clamp(0.0, 1.0);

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

  /// Call after the optics ([opacity], [frost], [refraction] or their live
  /// previews) change. Surfaces update; branch-only widgets stay untouched.
  static void notifyChanged() => revision.value++;

  /// Call after toggling [isActive]. Both notifiers fire so the branch
  /// widgets and every glass surface rebuild together.
  static void notifyActiveChanged() {
    activeRevision.value++;
    revision.value++;
  }
}

/// Rebuilds [builder] whenever the glass optics change, but skips preview
/// ticks while another route covers this page.
///
/// A page kept alive under the pushed settings route still listens to
/// [GlassEffect.revision]; without this guard every drag event of a preview
/// slider would rebuild its popovers and glass controls although they cannot
/// be seen. The [ModalRoute] dependency makes the widget rebuild as soon as
/// it becomes current again, so it picks up the final settings without
/// missing a commit.
class GlassOpticsBuilder extends StatefulWidget {
  const GlassOpticsBuilder({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  State<GlassOpticsBuilder> createState() => _GlassOpticsBuilderState();
}

class _GlassOpticsBuilderState extends State<GlassOpticsBuilder> {
  ModalRoute<dynamic>? _route;
  bool? _routeIsCurrent;
  Widget? _cached;
  int _cachedRevision = -1;
  int _cachedActiveRevision = -1;

  @override
  void initState() {
    super.initState();
    GlassEffect.revision.addListener(_onOpticsChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    final isCurrent = _route?.isCurrent ?? true;
    // Becoming covered or current only changes whether optics ticks are
    // applied, not the surface's own layout. Keep the cached subtree so a
    // route transition does not rebuild every glass control on both pages on
    // its first frame; a revision change still refreshes it in [build].
    // Any other dependency change (theme, media query, ...) clears the cache
    // so the builder can read the new context as before.
    if (_routeIsCurrent == isCurrent) {
      _cached = null;
    }
    _routeIsCurrent = isCurrent;
  }

  @override
  void didUpdateWidget(GlassOpticsBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    _cached = null;
  }

  @override
  void dispose() {
    GlassEffect.revision.removeListener(_onOpticsChanged);
    super.dispose();
  }

  void _onOpticsChanged() {
    if (!mounted) return;
    // Overlay children (popover platters, dialog bodies) sit outside a route
    // and are always visible; a route below another one is covered.
    final route = _route;
    if (route != null && !route.isCurrent) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final revision = GlassEffect.revision.value;
    final activeRevision = GlassEffect.activeRevision.value;
    final cached = _cached;
    if (cached != null &&
        _cachedRevision == revision &&
        _cachedActiveRevision == activeRevision) {
      return cached;
    }
    _cachedRevision = revision;
    _cachedActiveRevision = activeRevision;
    return _cached = widget.builder(context);
  }
}

/// Optics for floating surfaces that carry text over live content.
///
/// The preset hides what scrolls underneath with two layers: a shallow frost
/// cloud (8 px) and the tint its `glassColor` carries (a 53% white veil in
/// light, 12% in dark), which the engine tracks as the face-presence factor
/// and dissolves toward a plain blur as it drops. Three user sliders spread
/// the trade-offs that used to be hard-coded:
///
/// * [GlassEffect.opacity] scales the tint's alpha, so lowering it thins the
///   face veil while leaving the frost and the bend alone.
/// * [GlassEffect.frost] is the frost cloud over the backdrop: `0` drops the
///   cloud and renders clear refracting glass (the shader's displaced sample
///   with dispersion); `0..1` runs the ghost path with the cloud laid over
///   the sharp refracted copy at that opacity and scales the directional
///   wash with it; `1` keeps a near-full cloud so labels sit on an almost
///   opaque frost. The value stays below 1.0 so the large-platter ramp never
///   switches to the full-cloud fast path, which drops the refracted ghost
///   and turns the surface into plain blur.
/// * [GlassEffect.refraction] scales the refractive index's excess over 1.0,
///   which drives the rim lens, the face lens and the dispersion together.
///
/// A 0.3 ghost blur keeps the sharp rows crisp while staying on the shader's
/// 16-tap ghost loop, and the 40 dp bevel widens the rim lens band.
///
/// Both variants are rebuilt only when a slider changes:
/// [LiquidGlassSettings] is immutable, so caching them keeps every glass
/// surface from allocating a fresh settings object on each build.
LiquidGlassSettings _overlayLight = LiquidGlassSettings.ios27Light;
LiquidGlassSettings _overlayDark = LiquidGlassSettings.ios27Dark;
double _overlayOpacity = -1;
double _overlayFrost = -1;
double _overlayRefraction = -1;

LiquidGlassSettings glassOverlaySettings(BuildContext context) {
  final opacity = GlassEffect.opacity;
  final frost = GlassEffect.frost;
  final refraction = GlassEffect.refraction;
  if (opacity != _overlayOpacity ||
      frost != _overlayFrost ||
      refraction != _overlayRefraction) {
    _overlayOpacity = opacity;
    _overlayFrost = frost;
    _overlayRefraction = refraction;
    _overlayLight = _faded(
      LiquidGlassSettings.ios27Light,
      opacity,
      frost,
      refraction,
    );
    _overlayDark = _faded(
      LiquidGlassSettings.ios27Dark,
      opacity,
      frost,
      refraction,
    );
  }
  return Theme.maybeBrightnessOf(context) == Brightness.dark
      ? _overlayDark
      : _overlayLight;
}

/// Applies [opacity], [frost] and [refraction] to one preset.
///
/// `standardOpacityMultiplier` is deliberately left at 1: the standard
/// renderer applies it to `glassColor.a` on its own, so raising it here would
/// apply the same fade twice. The refractive index scales the excess over
/// 1.0, so 0 leaves a flat pane and 1 keeps the preset's bend.
LiquidGlassSettings _faded(
  LiquidGlassSettings base,
  double opacity,
  double frost,
  double refraction,
) {
  final clear = frost <= 0.001;
  // Above this the cloud is opaque enough to read as full frost; keeping the
  // ghost path (instead of hitting 1.0) keeps the rim lens active at 100%.
  var cloud = clear ? 0.0 : frost.clamp(0.001, 0.97);
  // The package ramps the cloud to 1.0 on large platters when the value
  // matches its preset baseline; nudge an exact match off the baseline so an
  // explicit choice is not overridden into the no-refraction fast path.
  if (!clear && (cloud - base.frostOpacity).abs() < 0.006) {
    cloud = base.frostOpacity < 0.5
        ? base.frostOpacity + 0.006
        : base.frostOpacity - 0.006;
  }
  return base.copyWith(
    frost: clear ? 0 : base.frost,
    frostOpacity: cloud,
    frostClamp: base.frostClamp * frost,
    blur: 0.3,
    thickness: 40,
    // The clear path is the only one that reads chromatic aberration; a
    // small amount splits red and blue at the displaced rim and face.
    chromaticAberration: clear ? 0.12 : base.chromaticAberration,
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
      valueListenable: GlassEffect.activeRevision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          return const SizedBox.shrink();
        }
        GlassOpaquePage.mark(ModalRoute.of(context));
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
      valueListenable: GlassEffect.activeRevision,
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
      valueListenable: GlassEffect.activeRevision,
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
    return GlassOpticsBuilder(
      builder: (context) {
        if (!GlassEffect.isActive) {
          return fallback ?? child;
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
                ? child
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
    );
  }
}

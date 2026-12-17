import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The app's glass controls that the reference package does not ship.
///
/// Every one of them follows the same contract as [GlassToggleSwitch]: with
/// the effect on it renders the glass lens, with it off it falls back to the
/// Material widget the call site used before, and the choice is rebuilt from
/// [GlassEffect.revision] so the whole app follows the setting and the
/// opacity slider at once.

/// A slider with a glass track and a jelly thumb.
///
/// Material's [Slider] is kept as the fallback, so a call site only swaps the
/// widget name and keeps its parameters.
class GlassSliderControl extends StatelessWidget {
  const GlassSliderControl({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.label,
    this.secondaryTrackValue,
    this.padding,
    this.semanticFormatterCallback,
  });

  final double value;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  final double min;
  final double max;
  final int? divisions;

  /// Material's value-indicator text. The package's slider has no bubble, so
  /// on the glass track this only names the slider for screen readers.
  final String? label;

  /// The value a Material slider fills a second track segment to, used to show
  /// how far a setting sits from its default. The glass track cannot carry a
  /// second segment, so a marker is drawn at that point instead.
  final double? secondaryTrackValue;

  /// Material's track inset. The glass slider has its own and ignores it.
  final EdgeInsetsGeometry? padding;

  final String Function(double)? semanticFormatterCallback;

  static const double _trackHeight = 6;
  static const double _thumbRadius = 14;

  @override
  Widget build(BuildContext context) {
    final safeValue = value.clamp(min, max).toDouble();
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          return Slider(
            value: safeValue,
            min: min,
            max: max,
            divisions: divisions,
            label: label,
            secondaryTrackValue: secondaryTrackValue,
            padding: padding,
            onChanged: onChanged,
            onChangeStart: onChangeStart,
            onChangeEnd: onChangeEnd,
            semanticFormatterCallback: semanticFormatterCallback,
          );
        }
        final scheme = Theme.of(context).colorScheme;
        final slider = GlassSlider(
          value: safeValue,
          min: min,
          max: max,
          divisions: divisions,
          label: label,
          onChanged: onChanged,
          onChangeStart: onChangeStart,
          onChangeEnd: onChangeEnd,
          activeColor: glassVividAccent(scheme.primary),
          inactiveColor: scheme.onSurface.withValues(alpha: .14),
          trackHeight: _trackHeight,
          thumbRadius: _thumbRadius,
          useOwnLayer: true,
          settings: glassOverlaySettings(context),
          quality: GlassEffect.quality,
          semanticFormatterCallback: semanticFormatterCallback,
        );
        final secondary = secondaryTrackValue;
        if (secondary == null) return slider;
        return LayoutBuilder(
          builder: (context, constraints) {
            final fraction = ((secondary - min) / (max - min)).clamp(0.0, 1.0);
            // The package lays the track out between the two thumb radii, so
            // the marker has to use the same inset to sit on the value.
            final x = _thumbRadius +
                (constraints.maxWidth - _thumbRadius * 2) * fraction;
            return Stack(
              children: [
                slider,
                Positioned(
                  left: x - 1,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 2,
                        height: _trackHeight + 6,
                        decoration: BoxDecoration(
                          color: scheme.onSurface.withValues(alpha: .35),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// A checkbox indicator: a glass lens tinted with the accent when checked, a
/// plain hairline ring when not.
///
/// An unchecked row therefore costs no shader layer, which matters in a list
/// of dozens of rows. The row owns the tap; pass [onTap] only where the mark
/// itself is the target, which then widens it to a 44 px touch area.
class GlassCheckMark extends StatelessWidget {
  const GlassCheckMark({
    super.key,
    required this.value,
    this.size = 22,
    this.onTap,
    this.semanticLabel,
  });

  final bool value;
  final double size;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return _GlassMark(
      value: value,
      size: size,
      radius: GlassRadii.chip,
      checkedGlyph: Icon(
        Icons.check_rounded,
        size: size * .68,
        color: Colors.white,
      ),
      onTap: onTap,
      semanticLabel: semanticLabel,
      radio: false,
    );
  }
}

/// The radio counterpart of [GlassCheckMark]: a circular lens with a dot.
class GlassRadioMark extends StatelessWidget {
  const GlassRadioMark({
    super.key,
    required this.value,
    this.size = 22,
    this.onTap,
    this.semanticLabel,
  });

  final bool value;
  final double size;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return _GlassMark(
      value: value,
      size: size,
      radius: GlassRadii.capsule(size),
      checkedGlyph: Container(
        width: size * .38,
        height: size * .38,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
      ),
      onTap: onTap,
      semanticLabel: semanticLabel,
      radio: true,
    );
  }
}

class _GlassMark extends StatelessWidget {
  const _GlassMark({
    required this.value,
    required this.size,
    required this.radius,
    required this.checkedGlyph,
    required this.radio,
    this.onTap,
    this.semanticLabel,
  });

  final bool value;
  final double size;
  final double radius;
  final Widget checkedGlyph;
  final bool radio;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = glassVividAccent(scheme.primary);
    final mark = ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        if (!value) {
          return Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: scheme.onSurface.withValues(alpha: .32),
                width: 1.4,
              ),
            ),
          );
        }
        final fill = DecoratedBox(
          decoration: BoxDecoration(
            color: accent.withValues(alpha: .88),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Center(child: checkedGlyph),
        );
        final tile = SizedBox.square(dimension: size, child: fill);
        if (!GlassEffect.isActive) return tile;
        return GlassSurface(
          borderRadius: radius,
          quality: GlassEffect.quality,
          child: tile,
        );
      },
    );
    final target = onTap == null
        ? mark
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            // Keep the visual mark at its size while the hit area reaches the
            // 44 px iOS minimum.
            child: Padding(
              padding: EdgeInsets.all((44 - size) / 2),
              child: mark,
            ),
          );
    return Semantics(
      label: semanticLabel,
      checked: value,
      inMutuallyExclusiveGroup: radio,
      child: target,
    );
  }
}

/// A loading spinner with a glass ring.
///
/// The fallback is deliberately left unsized, so a page that relied on the
/// Material widget's constraints keeps its layout while the effect is off.
class GlassProgress extends StatelessWidget {
  const GlassProgress({
    super.key,
    this.value,
    this.size = 20,
    this.strokeWidth = 2.5,
    this.color,
    this.semanticLabel,
  });

  final double? value;
  final double size;
  final double strokeWidth;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          return SizedBox.square(
            dimension: size,
            child: CircularProgressIndicator(
              value: value,
              strokeWidth: strokeWidth,
              color: color,
              semanticsLabel: semanticLabel,
            ),
          );
        }
        // Reduced motion: show a still arc instead of an endless rotate, so
        // the package's spinner never schedules frames.
        final reducedValue =
            value ?? (isMotionDisabled(context) ? 0.25 : null);
        return GlassProgressIndicator.circular(
          value: reducedValue,
          size: size,
          strokeWidth: strokeWidth,
          color: color ??
              glassVividAccent(Theme.of(context).colorScheme.primary),
          useOwnLayer: true,
          quality: GlassEffect.quality,
          settings: glassOverlaySettings(context),
          semanticLabel: semanticLabel,
        );
      },
    );
  }
}

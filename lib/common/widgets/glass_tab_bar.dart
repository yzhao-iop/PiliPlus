import 'dart:math' as math;

import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:material_ui/material_ui.dart' hide Springs;

/// The liquid-glass replacement for a Material [TabBar].
///
/// A glass capsule holds the labels; the selected one sits on a frosted thumb
/// that slides between the tabs and stretches slightly in flight, the way the
/// iOS 26 segmented control does. The thumb is a painted pill rather than a
/// second glass surface on purpose: its refraction would have to be recomputed
/// on every frame of the swipe, which is exactly where a moving control must
/// not spend its budget.
class GlassTabBar extends StatefulWidget {
  const GlassTabBar({
    super.key,
    required this.controller,
    required this.labels,
    this.onTap,
    this.height = 42,
  });

  final TabController controller;
  final List<String> labels;

  /// Called after the controller has moved to the tapped tab.
  final ValueChanged<int>? onTap;

  final double height;

  @override
  State<GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<GlassTabBar> {
  /// Glass thickness around the labels.
  static const _inset = 4.0;

  /// Horizontal padding inside one tab.
  static const _tabPadding = 16.0;

  /// How far the thumb stretches at the midpoint of a switch.
  static const _stretch = 7.0;

  final _scrollController = ScrollController();
  List<GlobalKey> _keys = const [];

  double get _thumbHeight => widget.height - _inset * 2;

  @override
  void initState() {
    super.initState();
    _keys = List.generate(widget.labels.length, (_) => GlobalKey());
    widget.controller.addListener(_onIndexChanged);
  }

  @override
  void didUpdateWidget(GlassTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onIndexChanged);
      widget.controller.addListener(_onIndexChanged);
    }
    if (oldWidget.labels.length != widget.labels.length) {
      _keys = List.generate(widget.labels.length, (_) => GlobalKey());
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onIndexChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _onIndexChanged() {
    final index = widget.controller.index;
    if (index < 0 || index >= _keys.length) return;
    final reduce = isMotionDisabled(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final context = _keys[index].currentContext;
      if (context == null) return;
      final finite = index < _keys.length;
      if (!finite) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: reduce
            ? Duration.zero
            : MotionClock.scale(Springs.snappy.duration),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _onTap(int index) {
    if (isMotionDisabled(context)) {
      widget.controller.index = index;
    } else {
      // Critically damped spring: the thumb stretches through the middle of
      // the travel (sin(pi * t)) and settles without overshooting the label
      // row. Keep the duration at or below the stock 300 ms tab switch so
      // moving between tab pages stays crisp.
      widget.controller.animateTo(
        index,
        duration: MotionClock.scale(Springs.snappy.duration),
        curve: MotionCurves.smooth,
      );
    }
    widget.onTap?.call(index);
  }

  static double _measure(
    String text,
    TextStyle style,
    TextScaler scaler,
    Locale? locale,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      locale: locale,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  BoxDecoration _thumbDecoration(bool isDark) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(_thumbHeight / 2),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? [
                Colors.white.withValues(alpha: 0.24),
                Colors.white.withValues(alpha: 0.10),
              ]
            : [
                Colors.white.withValues(alpha: 0.98),
                Colors.white.withValues(alpha: 0.82),
              ],
      ),
      border: Border.all(
        color: Colors.white.withValues(alpha: isDark ? 0.16 : 0.90),
        width: 0.8,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.10),
          blurRadius: 10,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Nothing enabled: take no room at all rather than leaving a gap.
    if (widget.labels.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final labelStyle =
        (theme.textTheme.titleSmall ?? const TextStyle(fontSize: 14)).copyWith(
          fontWeight: FontWeight.w600,
          height: 1.2,
        );
    final textScaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);
    final widths = [
      for (final label in widget.labels)
        _measure(label, labelStyle, textScaler, locale) + _tabPadding * 2,
    ];
    final thumbDecoration = _thumbDecoration(isDark);

    final track = LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        final total = widths.fold<double>(0, (sum, width) => sum + width);
        // The capsule hugs the tabs that are enabled; it only widens to the
        // available space once the labels no longer fit and have to scroll.
        final trackWidth = math.min(total, available);
        final lefts = <double>[];
        var cursor = 0.0;
        for (final tabWidth in widths) {
          lefts.add(cursor);
          cursor += tabWidth;
        }

        final animation = widget.controller.animation;
        // `TabController` is itself a `Listenable`, so either source can drive
        // the thumb: the animation while a switch runs, the controller when
        // the bar has no animation controller to read.
        final Listenable listenable = animation ?? widget.controller;
        return SizedBox(
          width: trackWidth,
          height: _thumbHeight,
          child: SingleChildScrollView(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            child: SizedBox(
              width: total,
              height: _thumbHeight,
              child: Material(
                type: MaterialType.transparency,
                child: AnimatedBuilder(
                  animation: listenable,
                  builder: (context, _) {
                    final value =
                        (animation?.value ?? widget.controller.index.toDouble())
                            .clamp(0.0, (widths.length - 1).toDouble());
                    final last = math.max(widths.length - 2, 0);
                    final from = math.min(value.floor(), last);
                    final t = value - from;
                    final stretch = widths.length > 1
                        ? _stretch * math.sin(math.pi * t)
                        : 0.0;
                    final to = math.min(from + 1, widths.length - 1);
                    final thumbLeft =
                        lefts[from] +
                        (lefts[to] - lefts[from]) * t -
                        stretch / 2;
                    final thumbWidth =
                        widths[from] +
                        (widths[to] - widths[from]) * t +
                        stretch;

                    return Stack(
                      children: [
                        Positioned(
                          left: thumbLeft,
                          top: 0,
                          width: thumbWidth,
                          height: _thumbHeight,
                          child: DecoratedBox(
                            decoration: thumbDecoration,
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          height: _thumbHeight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < widget.labels.length; i++)
                                SizedBox(
                                  width: widths[i],
                                  height: _thumbHeight,
                                  child: InkWell(
                                    key: _keys[i],
                                    borderRadius: BorderRadius.circular(
                                      _thumbHeight / 2,
                                    ),
                                    onTap: () => _onTap(i),
                                    child: Center(
                                      child: Text(
                                        widget.labels[i],
                                        maxLines: 1,
                                        softWrap: false,
                                        style: labelStyle.copyWith(
                                          color: Color.lerp(
                                            scheme.onSurface,
                                            scheme.onSurfaceVariant,
                                            (value - i).abs().clamp(0.0, 1.0),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );

    final content = SizedBox(height: _thumbHeight, child: track);

    return GlassSurface(
      borderRadius: widget.height / 2,
      padding: const EdgeInsets.all(_inset),
      fallback: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(widget.height / 2),
        ),
        child: Padding(padding: const EdgeInsets.all(_inset), child: content),
      ),
      // The thumb slides inside the glass on every tab change, so keep its
      // animation from re-recording the shader pass every frame.
      child: RepaintBoundary(child: content),
    );
  }
}

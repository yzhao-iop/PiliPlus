// Copyright 2014 The Flutter Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:material_ui/material_ui.dart' hide Springs;

const double _kMaxLabelTextScaleFactor = 1.3;

const _kNavigationHeight = 64.0;
const _kIndicatorHeight = _kNavigationHeight - 2 * _kIndicatorPaddingInt;
const _kIndicatorWidth = 86.0;
const _kIndicatorPaddingInt = 4.0;
const _kIndicatorPadding = EdgeInsets.all(_kIndicatorPaddingInt);
final _kBorderRadius = BorderRadius.all(
  Radius.circular(GlassRadii.capsule(_kNavigationHeight)),
);
final _kNavigationShape = RoundedSuperellipseBorder(
  borderRadius: _kBorderRadius,
);
final _kIndicatorBorderRadius = BorderRadius.all(
  Radius.circular(GlassRadii.capsule(_kIndicatorHeight)),
);
final _kIndicatorShape = RoundedSuperellipseBorder(
  borderRadius: _kIndicatorBorderRadius,
);
final _kLensShape = RoundedSuperellipseBorder(
  borderRadius: _kIndicatorBorderRadius,
  side: const BorderSide(color: Color(0x40FFFFFF), width: 0.8),
);
const _kLensGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0x33FFFFFF), Color(0x0AFFFFFF), Color(0x1AFFFFFF)],
  stops: [0.0, 0.45, 1.0],
);

/// WeChat-style focused tab pop (1.0 -> 1.1).
const double _kFocusScaleDelta = 0.1;

/// ref [NavigationBar]
class FloatingNavigationBar extends StatefulWidget {
  // ignore: prefer_const_constructors_in_immutables
  FloatingNavigationBar({
    super.key,
    this.animationDuration = const Duration(milliseconds: 420),
    this.selectedIndex = 0,
    required this.destinations,
    this.onDestinationSelected,
    this.backgroundColor,
    this.elevation,
    this.shadowColor,
    this.surfaceTintColor,
    this.indicatorColor,
    this.indicatorShape,
    this.labelBehavior,
    this.overlayColor,
    this.labelTextStyle,
    this.labelPadding,
    this.bottomPadding = 8.0,
  }) : assert(destinations.length >= 2),
       assert(0 <= selectedIndex && selectedIndex < destinations.length);

  final Duration animationDuration;
  final int selectedIndex;
  final List<Widget> destinations;
  final ValueChanged<int>? onDestinationSelected;
  final Color? backgroundColor;
  final double? elevation;
  final Color? shadowColor;
  final Color? surfaceTintColor;
  final Color? indicatorColor;
  final ShapeBorder? indicatorShape;
  final NavigationDestinationLabelBehavior? labelBehavior;
  final WidgetStateProperty<Color?>? overlayColor;
  final WidgetStateProperty<TextStyle?>? labelTextStyle;
  final EdgeInsetsGeometry? labelPadding;
  final double bottomPadding;

  @override
  State<FloatingNavigationBar> createState() => _FloatingNavigationBarState();
}

class _FloatingNavigationBarState extends State<FloatingNavigationBar>
    with TickerProviderStateMixin {
  late final SpringFollower _position = SpringFollower(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
    spring: Springs.dock,
  );

  /// Signed travel deformation in logical pixels. It follows the capsule's
  /// velocity through its own spring, so the droplet stretches while moving
  /// and wobbles a little after the capsule lands.
  late final SpringFollower _stretch = SpringFollower(
    vsync: this,
    value: 0.0,
    spring: Springs.dropletStretch,
  );

  /// Press swell factors (1.0 at rest); horizontal and vertical use separate
  /// underdamped springs so the droplet feels jelly when held and released.
  late final SpringFollower _pressX = SpringFollower(
    vsync: this,
    value: 1.0,
    spring: Springs.dropletPressX,
  );
  late final SpringFollower _pressY = SpringFollower(
    vsync: this,
    value: 1.0,
    spring: Springs.dropletPressY,
  );

  late final Listenable _indicatorMotion = Listenable.merge([
    _position,
    _stretch,
    _pressX,
    _pressY,
  ]);

  bool _motionDisabled = false;
  int? _activePointer;
  bool _pressed = false;
  bool _dragging = false;
  double _dragPosition = 0.0;
  double _stretchTarget = 0.0;
  Duration? _lastDragTime;
  double _slotWidth = _kIndicatorWidth;

  /// Extra width the capsule gains at full travel speed, in logical pixels.
  static const double _maxStretch = 22.0;

  /// Stretch in logical pixels per tab-per-second of travel.
  static const double _stretchPerSlotVelocity = 1.1;

  /// Swell factors while the droplet is pressed.
  static const double _pressScaleX = 1.07;
  static const double _pressScaleY = 1.06;

  /// How close (in tab slots) the droplet must be to its target before the
  /// press swells back down, matching WeChat's release-then-settle path.
  static const double _pressReleaseDistance = 0.12;

  bool get _noMotion => _motionDisabled || MotionClock.isInstant;

  @override
  void initState() {
    super.initState();
    _position.addListener(_handlePositionTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = isMotionDisabled(context);
    final wasDisabled = _motionDisabled;
    _motionDisabled = disabled;
    if (disabled && !wasDisabled) {
      _resetMotion();
    }
  }

  void _resetMotion() {
    _activePointer = null;
    _dragging = false;
    _pressed = false;
    _lastDragTime = null;
    _position.jumpTo(widget.selectedIndex.toDouble());
    _stretchTarget = 0.0;
    _stretch.jumpTo(0.0);
    _pressX.jumpTo(1.0);
    _pressY.jumpTo(1.0);
  }

  @override
  void didUpdateWidget(FloatingNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      final target = widget.selectedIndex.toDouble();
      if (_noMotion) {
        _position.jumpTo(target);
        _stretchTarget = 0.0;
        _stretch.jumpTo(0.0);
      } else if ((_position.value - target).abs() > 0.0005) {
        // Retargeting the follower keeps its velocity, so tapping another tab
        // mid-flight bends the path instead of restarting from rest.
        _position.animateTo(target, spring: Springs.dock);
      }
    }
  }

  @override
  void dispose() {
    _position.removeListener(_handlePositionTick);
    _position.dispose();
    _stretch.dispose();
    _pressX.dispose();
    _pressY.dispose();
    super.dispose();
  }

  void _handlePositionTick() {
    if (_motionDisabled) return;
    if (!_dragging && !MotionClock.isInstant) {
      _driveStretch(_position.velocity * _stretchPerSlotVelocity);
    }
    _maybeReleasePress();
  }

  void _driveStretch(double target) {
    var clamped = target.clamp(-_maxStretch, _maxStretch).toDouble();
    if (clamped.abs() < 0.05) clamped = 0.0;
    if ((clamped - _stretchTarget).abs() < 0.05) return;
    _stretchTarget = clamped;
    _stretch.animateTo(clamped, spring: Springs.dropletStretch);
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_noMotion || _activePointer != null) return;
    _activePointer = event.pointer;
    _pressed = true;
    _pressX.animateTo(_pressScaleX, spring: Springs.dropletPressX);
    _pressY.animateTo(_pressScaleY, spring: Springs.dropletPressY);
  }

  void _handlePointerUp(PointerEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    // The tap callback and the parent's new selectedIndex land with the next
    // frame; keep the droplet swollen until it travels near that target.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeReleasePress();
    });
  }

  void _maybeReleasePress() {
    if (!_pressed || _activePointer != null || _dragging) return;
    final target = widget.selectedIndex.toDouble();
    if ((_position.value - target).abs() <= _pressReleaseDistance) {
      _releasePress();
    }
  }

  void _releasePress({bool jump = false}) {
    if (!_pressed) return;
    _pressed = false;
    if (jump || _noMotion) {
      _pressX.jumpTo(1.0);
      _pressY.jumpTo(1.0);
    } else {
      _pressX.animateTo(1.0, spring: Springs.dropletPressX);
      _pressY.animateTo(1.0, spring: Springs.dropletPressY);
    }
  }

  void _handleDragStart(DragStartDetails details) {
    _dragging = true;
    _lastDragTime = null;
    _dragPosition = _position.value.clamp(
      0.0,
      (widget.destinations.length - 1).toDouble(),
    );
    _position.jumpTo(_dragPosition);
    if (!_noMotion) {
      _driveStretch(0.0);
    }
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    final dx = details.primaryDelta ?? details.delta.dx;
    if (dx == 0.0) return;
    final maxIndex = (widget.destinations.length - 1).toDouble();
    _dragPosition = (_dragPosition + dx / _slotWidth).clamp(0.0, maxIndex);
    _position.jumpTo(_dragPosition);
    if (_noMotion) return;
    final timestamp = details.sourceTimeStamp;
    double? velocityPx;
    final lastTime = _lastDragTime;
    if (timestamp != null && lastTime != null) {
      final elapsed = (timestamp - lastTime).inMicroseconds;
      if (elapsed > 0) {
        velocityPx = dx / (elapsed / Duration.microsecondsPerSecond);
      }
    }
    if (timestamp != null) _lastDragTime = timestamp;
    // Synthetic pointer streams without timestamps fall back to a nominal
    // frame interval so the stretch still responds.
    velocityPx ??= dx * 60.0;
    _driveStretch((velocityPx / _slotWidth) * _stretchPerSlotVelocity);
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    _lastDragTime = null;
    final current = widget.selectedIndex;
    final nearest = _dragPosition.round().clamp(
      0,
      widget.destinations.length - 1,
    );
    if (_noMotion) {
      final select = nearest != current && widget.onDestinationSelected != null;
      if (select) {
        widget.onDestinationSelected!(nearest);
      }
      _position.jumpTo(select ? nearest.toDouble() : current.toDouble());
      _stretchTarget = 0.0;
      _stretch.jumpTo(0.0);
      _releasePress(jump: true);
      return;
    }
    // Keep the finger's flick momentum in tab units so a quick swipe carries
    // the droplet across and lets the dock spring rebound it.
    final flingVelocity = (details.velocity.pixelsPerSecond.dx / _slotWidth)
        .clamp(-15.0, 15.0)
        .toDouble();
    if (nearest != current && widget.onDestinationSelected != null) {
      // Snap to the nearest tab; the parent rebuild confirms the same index
      // in didUpdateWidget.
      widget.onDestinationSelected!(nearest);
      _position.animateTo(
        nearest.toDouble(),
        spring: Springs.dock,
        velocity: flingVelocity,
      );
    } else {
      _position.animateTo(
        current.toDouble(),
        spring: Springs.dock,
        velocity: flingVelocity,
      );
    }
    _driveStretch(0.0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeReleasePress();
    });
  }

  void _handleDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _lastDragTime = null;
    if (_noMotion) {
      _position.jumpTo(widget.selectedIndex.toDouble());
      _stretchTarget = 0.0;
      _stretch.jumpTo(0.0);
      _releasePress(jump: true);
      return;
    }
    _position.animateTo(widget.selectedIndex.toDouble(), spring: Springs.dock);
    _driveStretch(0.0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeReleasePress();
    });
  }

  VoidCallback _handleTap(int index) {
    return widget.onDestinationSelected != null
        ? () => widget.onDestinationSelected!(index)
        : () {};
  }

  Widget _buildIndicator(
    BuildContext context, {
    required Color color,
    required double slotWidth,
    required double trackHeight,
    required double trackWidth,
  }) {
    final lens = DecoratedBox(
      decoration: ShapeDecoration(
        shape: _kLensShape,
        gradient: _kLensGradient,
      ),
    );
    return AnimatedBuilder(
      animation: _indicatorMotion,
      child: lens,
      builder: (context, lens) {
        final position = _position.value;
        // Stretch follows the droplet's velocity through its own spring, so
        // the capsule briefly overshoots into a liquid wobble as it settles.
        final double stretch = _stretch.value
            .abs()
            .clamp(0.0, _maxStretch)
            .toDouble();
        final double width = (_kIndicatorWidth + stretch) * _pressX.value;
        final double height =
            (trackHeight - stretch * 0.08).clamp(12.0, trackHeight).toDouble() *
            _pressY.value;
        final double centerX = (position + 0.5) * slotWidth;
        // Keep the pressed droplet inside the glass capsule at the edge
        // slots; the content is inset by the indicator padding.
        const double minLeft = -_kIndicatorPaddingInt;
        final double maxLeft = trackWidth + _kIndicatorPaddingInt - width;
        final double left = maxLeft < minLeft
            ? minLeft
            : (centerX - width / 2).clamp(minLeft, maxLeft).toDouble();
        final double lensOpacity =
            ((_pressX.value - 1.0) / (_pressScaleX - 1.0))
                .clamp(0.0, 1.0)
                .toDouble();
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: left,
              top: (trackHeight - height) / 2,
              width: width,
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: _kIndicatorShape,
                      color: color,
                    ),
                  ),
                  if (lensOpacity > 0.001)
                    Opacity(opacity: lensOpacity, child: lens),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final defaults = _NavigationBarDefaultsM3(context);

    final navigationBarTheme = NavigationBarTheme.of(context);
    final effectiveLabelBehavior =
        widget.labelBehavior ??
        navigationBarTheme.labelBehavior ??
        defaults.labelBehavior!;

    final padding = MediaQuery.viewPaddingOf(context);
    final count = widget.destinations.length;
    final indicatorColor =
        widget.indicatorColor ??
        navigationBarTheme.indicatorColor ??
        defaults.indicatorColor!;

    final content = Padding(
      padding: _kIndicatorPadding,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _handlePointerDown,
        onPointerUp: _handlePointerUp,
        onPointerCancel: _handlePointerUp,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: _handleDragStart,
          onHorizontalDragUpdate: _handleDragUpdate,
          onHorizontalDragEnd: _handleDragEnd,
          onHorizontalDragCancel: _handleDragCancel,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slotWidth = constraints.maxWidth / count;
              _slotWidth = slotWidth;
              return Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: <Widget>[
                  Positioned.fill(
                    child: IgnorePointer(
                      child: _buildIndicator(
                        context,
                        color: indicatorColor,
                        slotWidth: slotWidth,
                        trackHeight: constraints.maxHeight,
                        trackWidth: constraints.maxWidth,
                      ),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: .stretch,
                    children: <Widget>[
                      for (int i = 0; i < count; i++)
                        Expanded(
                          child: _SelectableAnimatedBuilder(
                            duration: widget.animationDuration,
                            isSelected: i == widget.selectedIndex,
                            builder: (context, animation) {
                              return _NavigationDestinationInfo(
                                index: i,
                                selectedIndex: widget.selectedIndex,
                                totalNumberOfDestinations: count,
                                selectedAnimation: animation,
                                labelBehavior: effectiveLabelBehavior,
                                indicatorColor: widget.indicatorColor,
                                indicatorShape: widget.indicatorShape,
                                overlayColor: widget.overlayColor,
                                onTap: _handleTap(i),
                                labelTextStyle: widget.labelTextStyle,
                                labelPadding: widget.labelPadding,
                                showIndicator: false,
                                child: widget.destinations[i],
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );

    return Padding(
      padding: .fromLTRB(
        padding.left,
        0,
        padding.right,
        widget.bottomPadding + padding.bottom,
      ),
      child: SizedBox(
        height: _kNavigationHeight,
        width: count * _kIndicatorWidth,
        child: GlassSurface(
          borderRadius: GlassRadii.capsule(_kNavigationHeight),
          borderSide: defaults.borderSide,
          fallback: DecoratedBox(
            decoration: ShapeDecoration(
              color: ElevationOverlay.applySurfaceTint(
                widget.backgroundColor ??
                    navigationBarTheme.backgroundColor ??
                    defaults.backgroundColor!,
                widget.surfaceTintColor ??
                    navigationBarTheme.surfaceTintColor ??
                    defaults.surfaceTintColor,
                widget.elevation ??
                    navigationBarTheme.elevation ??
                    defaults.elevation!,
              ),
              shape: RoundedSuperellipseBorder(
                side: defaults.borderSide,
                borderRadius: _kBorderRadius,
              ),
            ),
            child: content,
          ),
          // The indicator is the only thing that changes inside the glass, so
          // keep its animation from re-recording the shader pass every frame.
          child: RepaintBoundary(child: content),
        ),
      ),
    );
  }
}

class FloatingNavigationDestination extends StatelessWidget {
  const FloatingNavigationDestination({
    super.key,
    required this.icon,
    this.selectedIcon,
    required this.label,
    this.tooltip,
    this.enabled = true,
  });

  final Widget icon;

  final Widget? selectedIcon;

  final String label;

  final String? tooltip;

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final info = _NavigationDestinationInfo.of(context);
    const selectedState = <WidgetState>{WidgetState.selected};
    const unselectedState = <WidgetState>{};
    const disabledState = <WidgetState>{WidgetState.disabled};

    final navigationBarTheme = NavigationBarTheme.of(context);
    final defaults = _NavigationBarDefaultsM3(context);
    final animation = info.selectedAnimation;

    return Stack(
      alignment: .center,
      clipBehavior: .none,
      children: [
        if (info.showIndicator)
          NavigationIndicator(
            animation: animation,
            color:
                info.indicatorColor ??
                navigationBarTheme.indicatorColor ??
                defaults.indicatorColor!,
          ),
        _NavigationDestinationBuilder(
          label: label,
          tooltip: tooltip,
          enabled: enabled,
          buildIcon: (context) {
            final IconThemeData selectedIconTheme =
                navigationBarTheme.iconTheme?.resolve(selectedState) ??
                defaults.iconTheme!.resolve(selectedState)!;
            final IconThemeData unselectedIconTheme =
                navigationBarTheme.iconTheme?.resolve(unselectedState) ??
                defaults.iconTheme!.resolve(unselectedState)!;
            final IconThemeData disabledIconTheme =
                navigationBarTheme.iconTheme?.resolve(disabledState) ??
                defaults.iconTheme!.resolve(disabledState)!;

            final Widget selectedIconWidget = IconTheme.merge(
              data: enabled ? selectedIconTheme : disabledIconTheme,
              child: selectedIcon ?? icon,
            );
            final Widget unselectedIconWidget = IconTheme.merge(
              data: enabled ? unselectedIconTheme : disabledIconTheme,
              child: icon,
            );
            return _StatusTransitionWidgetBuilder(
              animation: animation,
              builder: (context, child) {
                return animation.isForwardOrCompleted
                    ? selectedIconWidget
                    : unselectedIconWidget;
              },
            );
          },
          buildLabel: (context) {
            final TextStyle? effectiveSelectedLabelTextStyle =
                info.labelTextStyle?.resolve(selectedState) ??
                navigationBarTheme.labelTextStyle?.resolve(selectedState) ??
                defaults.labelTextStyle!.resolve(selectedState);
            final TextStyle? effectiveUnselectedLabelTextStyle =
                info.labelTextStyle?.resolve(unselectedState) ??
                navigationBarTheme.labelTextStyle?.resolve(unselectedState) ??
                defaults.labelTextStyle!.resolve(unselectedState);
            final TextStyle? effectiveDisabledLabelTextStyle =
                info.labelTextStyle?.resolve(disabledState) ??
                navigationBarTheme.labelTextStyle?.resolve(disabledState) ??
                defaults.labelTextStyle!.resolve(disabledState);
            final EdgeInsetsGeometry labelPadding =
                info.labelPadding ??
                navigationBarTheme.labelPadding ??
                defaults.labelPadding!;

            final textStyle = enabled
                ? animation.isForwardOrCompleted
                      ? effectiveSelectedLabelTextStyle
                      : effectiveUnselectedLabelTextStyle
                : effectiveDisabledLabelTextStyle;

            return Padding(
              padding: labelPadding,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: _kMaxLabelTextScaleFactor,
                child: Text(label, style: textStyle),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _NavigationDestinationBuilder extends StatefulWidget {
  const _NavigationDestinationBuilder({
    required this.buildIcon,
    required this.buildLabel,
    required this.label,
    this.tooltip,
    this.enabled = true,
  });

  final WidgetBuilder buildIcon;

  final WidgetBuilder buildLabel;

  final String label;

  final String? tooltip;

  final bool enabled;

  @override
  State<_NavigationDestinationBuilder> createState() =>
      _NavigationDestinationBuilderState();
}

class _NavigationDestinationBuilderState
    extends State<_NavigationDestinationBuilder> {
  final GlobalKey iconKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final info = _NavigationDestinationInfo.of(context);

    final child = GestureDetector(
      behavior: .opaque,
      onTap: widget.enabled ? info.onTap : null,
      child: _DropletTabScale(
        animation: info.selectedAnimation,
        child: _NavigationBarDestinationLayout(
          icon: widget.buildIcon(context),
          iconKey: iconKey,
          label: widget.buildLabel(context),
        ),
      ),
    );
    if (info.labelBehavior == .alwaysShow) {
      return child;
    }
    return _NavigationBarDestinationTooltip(
      message: widget.tooltip ?? widget.label,
      child: child,
    );
  }
}

class _NavigationDestinationInfo extends InheritedWidget {
  const _NavigationDestinationInfo({
    required this.index,
    required this.selectedIndex,
    required this.totalNumberOfDestinations,
    required this.selectedAnimation,
    required this.labelBehavior,
    required this.indicatorColor,
    required this.indicatorShape,
    required this.overlayColor,
    required this.onTap,
    this.labelTextStyle,
    this.labelPadding,
    this.showIndicator = true,
    required super.child,
  });

  final int index;

  final int selectedIndex;

  final int totalNumberOfDestinations;

  final Animation<double> selectedAnimation;

  final NavigationDestinationLabelBehavior labelBehavior;

  final Color? indicatorColor;

  final ShapeBorder? indicatorShape;

  final WidgetStateProperty<Color?>? overlayColor;

  final VoidCallback onTap;

  final WidgetStateProperty<TextStyle?>? labelTextStyle;

  final EdgeInsetsGeometry? labelPadding;

  /// Whether this destination paints its own [NavigationIndicator]. The
  /// [FloatingNavigationBar] draws one shared travelling capsule behind all
  /// destinations and turns this off.
  final bool showIndicator;

  static _NavigationDestinationInfo of(BuildContext context) {
    final _NavigationDestinationInfo? result = context
        .dependOnInheritedWidgetOfExactType<_NavigationDestinationInfo>();
    assert(
      result != null,
      'Navigation destinations need a _NavigationDestinationInfo parent, '
      'which is usually provided by NavigationBar.',
    );
    return result!;
  }

  @override
  bool updateShouldNotify(_NavigationDestinationInfo oldWidget) {
    return index != oldWidget.index ||
        selectedIndex != oldWidget.selectedIndex ||
        totalNumberOfDestinations != oldWidget.totalNumberOfDestinations ||
        selectedAnimation != oldWidget.selectedAnimation ||
        labelBehavior != oldWidget.labelBehavior ||
        showIndicator != oldWidget.showIndicator ||
        onTap != oldWidget.onTap;
  }
}

class NavigationIndicator extends StatelessWidget {
  const NavigationIndicator({
    super.key,
    required this.animation,
    this.color,
    this.width = _kIndicatorWidth,
    this.height = _kIndicatorHeight,
  });

  final Animation<double> animation;

  final Color? color;

  final double width;

  final double height;

  static final _anim = Tween<double>(
    begin: .5,
    end: 1.0,
  ).chain(CurveTween(curve: Curves.easeInOutCubicEmphasized));

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final double scale = animation.isDismissed
            ? 0.0
            : _anim.evaluate(animation);

        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(scale, 1.0, 1.0),
          child: child,
        );
      },

      child: _StatusTransitionWidgetBuilder(
        animation: animation,
        builder: (context, child) {
          return _SelectableAnimatedBuilder(
            isSelected: animation.isForwardOrCompleted,
            duration: const Duration(milliseconds: 100),
            alwaysDoFullAnimation: true,
            builder: (context, fadeAnimation) {
              return FadeTransition(
                opacity: fadeAnimation,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: _kNavigationShape,
                    color: color ?? Theme.of(context).colorScheme.secondary,
                  ),
                  child: const SizedBox(
                    width: _kIndicatorWidth,
                    height: _kIndicatorHeight,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Springs the focused destination's icon and label to 1.1x, crossing the
/// selected threshold with the spring curve so it pops and settles like the
/// WeChat droplet dock. Reduced motion snaps via the underlying controller.
class _DropletTabScale extends StatelessWidget {
  const _DropletTabScale({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  static final SpringCurve _curve = SpringCurve(spring: Springs.dropletFocus);
  static final Curve _reverseCurve = _curve.flipped;

  @override
  Widget build(BuildContext context) {
    return _CurvedAnimationBuilder(
      animation: animation,
      curve: _curve,
      reverseCurve: _reverseCurve,
      builder: (context, curved) {
        return AnimatedBuilder(
          animation: curved,
          child: child,
          builder: (context, child) {
            return Transform.scale(
              scale: 1.0 + _kFocusScaleDelta * curved.value,
              alignment: Alignment.center,
              child: child,
            );
          },
        );
      },
    );
  }
}

class _NavigationBarDestinationLayout extends StatelessWidget {
  const _NavigationBarDestinationLayout({
    required this.icon,
    required this.iconKey,
    required this.label,
  });

  final Widget icon;

  final GlobalKey iconKey;

  final Widget label;

  @override
  Widget build(BuildContext context) {
    return _DestinationLayoutAnimationBuilder(
      builder: (context, animation) {
        return CustomMultiChildLayout(
          delegate: _NavigationDestinationLayoutDelegate(animation: animation),
          children: <Widget>[
            LayoutId(
              id: _NavigationDestinationLayoutDelegate.iconId,
              child: KeyedSubtree(key: iconKey, child: icon),
            ),
            LayoutId(
              id: _NavigationDestinationLayoutDelegate.labelId,
              child: FadeTransition(
                alwaysIncludeSemantics: true,
                opacity: animation,
                child: label,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DestinationLayoutAnimationBuilder extends StatelessWidget {
  const _DestinationLayoutAnimationBuilder({required this.builder});

  final Widget Function(BuildContext, Animation<double>) builder;

  @override
  Widget build(BuildContext context) {
    final info = _NavigationDestinationInfo.of(context);
    switch (info.labelBehavior) {
      case NavigationDestinationLabelBehavior.alwaysShow:
        return builder(context, kAlwaysCompleteAnimation);
      case NavigationDestinationLabelBehavior.alwaysHide:
        return builder(context, kAlwaysDismissedAnimation);
      case NavigationDestinationLabelBehavior.onlyShowSelected:
        return _CurvedAnimationBuilder(
          animation: info.selectedAnimation,
          curve: Curves.easeInOutCubicEmphasized,
          reverseCurve: Curves.easeInOutCubicEmphasized.flipped,
          builder: builder,
        );
    }
  }
}

class _NavigationBarDestinationTooltip extends StatelessWidget {
  const _NavigationBarDestinationTooltip({
    required this.message,
    required this.child,
  });

  final String message;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: message,
      verticalOffset: 34,
      excludeFromSemantics: true,
      preferBelow: false,
      child: child,
    );
  }
}

class _NavigationDestinationLayoutDelegate extends MultiChildLayoutDelegate {
  _NavigationDestinationLayoutDelegate({required this.animation})
    : super(relayout: animation);

  final Animation<double> animation;

  static const int iconId = 1;

  static const int labelId = 2;

  @override
  void performLayout(Size size) {
    double halfWidth(Size size) => size.width / 2;
    double halfHeight(Size size) => size.height / 2;

    final Size iconSize = layoutChild(iconId, BoxConstraints.loose(size));
    final Size labelSize = layoutChild(labelId, BoxConstraints.loose(size));

    final double yPositionOffset = Tween<double>(
      begin: halfHeight(iconSize),

      end: halfHeight(iconSize) + halfHeight(labelSize),
    ).transform(animation.value);
    final double iconYPosition = halfHeight(size) - yPositionOffset;

    positionChild(
      iconId,
      Offset(
        halfWidth(size) - halfWidth(iconSize),
        iconYPosition,
      ),
    );

    positionChild(
      labelId,
      Offset(
        halfWidth(size) - halfWidth(labelSize),

        iconYPosition + iconSize.height,
      ),
    );
  }

  @override
  bool shouldRelayout(_NavigationDestinationLayoutDelegate oldDelegate) {
    return oldDelegate.animation != animation;
  }
}

class _StatusTransitionWidgetBuilder extends StatusTransitionWidget {
  const _StatusTransitionWidgetBuilder({
    required super.animation,
    required this.builder,
    // ignore: unused_element_parameter
    this.child,
  });

  final TransitionBuilder builder;

  final Widget? child;

  @override
  Widget build(BuildContext context) => builder(context, child);
}

class _SelectableAnimatedBuilder extends StatefulWidget {
  const _SelectableAnimatedBuilder({
    required this.isSelected,
    this.duration = const Duration(milliseconds: 200),
    this.alwaysDoFullAnimation = false,
    required this.builder,
  });

  final bool isSelected;

  final Duration duration;

  final bool alwaysDoFullAnimation;

  final Widget Function(BuildContext, Animation<double>) builder;

  @override
  _SelectableAnimatedBuilderState createState() =>
      _SelectableAnimatedBuilderState();
}

class _SelectableAnimatedBuilderState extends State<_SelectableAnimatedBuilder>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _motionDisabled = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: MotionClock.scale(widget.duration),
      value: widget.isSelected ? 1.0 : 0.0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionDisabled = isMotionDisabled(context);
  }

  @override
  void didUpdateWidget(_SelectableAnimatedBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = MotionClock.scale(widget.duration);
    }
    if (oldWidget.isSelected != widget.isSelected) {
      if (_motionDisabled || MotionClock.isInstant) {
        _controller
          ..stop()
          ..value = widget.isSelected ? 1.0 : 0.0;
      } else if (widget.isSelected) {
        _controller.forward(from: widget.alwaysDoFullAnimation ? 0 : null);
      } else {
        _controller.reverse(from: widget.alwaysDoFullAnimation ? 1 : null);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(context, _controller);
  }
}

class _CurvedAnimationBuilder extends StatefulWidget {
  const _CurvedAnimationBuilder({
    required this.animation,
    required this.curve,
    required this.reverseCurve,
    required this.builder,
  });

  final Animation<double> animation;
  final Curve curve;
  final Curve reverseCurve;
  final Widget Function(BuildContext, Animation<double>) builder;

  @override
  _CurvedAnimationBuilderState createState() => _CurvedAnimationBuilderState();
}

class _CurvedAnimationBuilderState extends State<_CurvedAnimationBuilder> {
  late AnimationStatus _animationDirection;
  AnimationStatus? _preservedDirection;

  @override
  void initState() {
    super.initState();
    _animationDirection = widget.animation.status;
    _updateStatus(widget.animation.status);
    widget.animation.addStatusListener(_updateStatus);
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_updateStatus);
    super.dispose();
  }

  void _updateStatus(AnimationStatus status) {
    if (_animationDirection != status) {
      setState(() {
        _animationDirection = status;
      });
    }
    switch (status) {
      case AnimationStatus.forward || AnimationStatus.reverse
          when _preservedDirection != null:
        break;
      case AnimationStatus.forward || AnimationStatus.reverse:
        setState(() {
          _preservedDirection = status;
        });
      case AnimationStatus.completed || AnimationStatus.dismissed:
        setState(() {
          _preservedDirection = null;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final shouldUseForwardCurve =
        (_preservedDirection ?? _animationDirection) != AnimationStatus.reverse;

    final Animation<double> curvedAnimation = CurveTween(
      curve: shouldUseForwardCurve ? widget.curve : widget.reverseCurve,
    ).animate(widget.animation);

    return widget.builder(context, curvedAnimation);
  }
}

const _indicatorDark = Color(0x15FFFFFF);
const _indicatorLight = Color(0x10000000);

class _NavigationBarDefaultsM3 extends NavigationBarThemeData {
  _NavigationBarDefaultsM3(this.context)
    : super(
        height: _kNavigationHeight,
        elevation: 3.0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      );

  final BuildContext context;
  late final _colors = Theme.of(context).colorScheme;
  late final _textTheme = Theme.of(context).textTheme;

  BorderSide get borderSide => _colors.isDark
      ? const BorderSide(color: Color(0x08FFFFFF))
      : const BorderSide(color: Color(0x08000000));

  @override
  Color? get backgroundColor => _colors.surfaceContainer;

  @override
  Color? get shadowColor => Colors.transparent;

  @override
  Color? get surfaceTintColor => Colors.transparent;

  @override
  WidgetStateProperty<IconThemeData?>? get iconTheme {
    return WidgetStateProperty.resolveWith((Set<WidgetState> states) {
      return IconThemeData(
        size: 24.0,
        color: states.contains(WidgetState.disabled)
            ? _colors.onSurfaceVariant.withValues(alpha: 0.38)
            : states.contains(WidgetState.selected)
            ? _colors.onSecondaryContainer
            : _colors.onSurfaceVariant,
      );
    });
  }

  @override
  Color? get indicatorColor =>
      _colors.isDark ? _indicatorDark : _indicatorLight;

  @override
  ShapeBorder? get indicatorShape => const StadiumBorder();

  @override
  WidgetStateProperty<TextStyle?>? get labelTextStyle {
    return WidgetStateProperty.resolveWith((Set<WidgetState> states) {
      final TextStyle style = _textTheme.labelMedium!;
      return style.apply(
        color: states.contains(WidgetState.disabled)
            ? _colors.onSurfaceVariant.withValues(alpha: 0.38)
            : states.contains(WidgetState.selected)
            ? _colors.onSurface
            : _colors.onSurfaceVariant,
      );
    });
  }

  @override
  EdgeInsetsGeometry? get labelPadding => const EdgeInsets.only(top: 2);
}

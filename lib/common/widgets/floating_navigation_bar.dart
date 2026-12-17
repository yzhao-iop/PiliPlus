// Copyright 2014 The Flutter Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:PiliPlus/common/motion/damped_spring.dart';
import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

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
final _kIndicatorShape = RoundedRectangleBorder(
  borderRadius: _kIndicatorBorderRadius,
);

// Exact constants from liuran001/WeChat-LiquidGlass
// (DropletDragController, DropletPanel, LiquidGlassPanel).
const double _kPressedScale = 78.0 / 56.0;
const double _kStretchLimit = 0.2;
const double _kReleaseFraction = 0.025;
const double _kPillGrowthDp = 8.0;
const double _kTabZoom = 0.1;
// Press-in keeps the reference springs. Retraction runs on softer springs so
// the droplet settles gently instead of snapping shut the moment release
// starts; the crisp press-in still carries the reference's tactile swell.
const double _kPressStiffness = 1000.0;
const double _kPressDamping = 1.0;
const double _kScaleStiffness = 250.0;
const double _kScaleDampingX = 0.6;
const double _kScaleDampingY = 0.7;
const double _kReleasePressStiffness = 260.0;
const double _kReleasePressDamping = 1.0;
const double _kReleaseScaleStiffnessX = 140.0;
const double _kReleaseScaleDampingX = 0.72;
const double _kReleaseScaleStiffnessY = 160.0;
const double _kReleaseScaleDampingY = 0.76;
const double _kDropletRefractionBand = 10.0;
const double _kDropletRefractionRatio = 14.0 / 10.0;
const double _kDropletAberration = 0.5;
const double _kDropletCapsulePad = 4.0;
const String _kDropletLensAsset = 'shaders/droplet_lens.frag';

/// Five-spring droplet physics, ported from WeChat-LiquidGlass
/// `DropletDragController` / `Spring`.
class _DropletMotion extends ChangeNotifier {
  _DropletMotion({
    required TickerProvider vsync,
    required int index,
    required int count,
  }) : _count = math.max(1, count),
       _value = DampedSpring(
         dampingRatio: 1.0,
         stiffness: 1000.0,
         visibilityThreshold: 0.001,
         initial: index.toDouble(),
       ),
       _velocity = DampedSpring(
         dampingRatio: 0.5,
         stiffness: 300.0,
         visibilityThreshold: 0.01,
       ),
       _press = DampedSpring(
         dampingRatio: _kPressDamping,
         stiffness: _kPressStiffness,
         visibilityThreshold: 0.001,
       ),
       _scaleX = DampedSpring(
         dampingRatio: _kScaleDampingX,
         stiffness: _kScaleStiffness,
         visibilityThreshold: 0.001,
         initial: 1.0,
       ),
       _scaleY = DampedSpring(
         dampingRatio: _kScaleDampingY,
         stiffness: _kScaleStiffness,
         visibilityThreshold: 0.001,
         initial: 1.0,
       ) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  final DampedSpring _value;
  final DampedSpring _velocity;
  final DampedSpring _press;
  final DampedSpring _scaleX;
  final DampedSpring _scaleY;

  int _count;
  bool _dragging = false;
  bool _releasePending = false;
  bool _disposed = false;
  Duration? _lastElapsed;
  double _sampleClockMs = 0.0;
  double? _lastSampleMs;
  double _lastSampleValue = 0.0;

  double get position => _value.value;
  double get valueTarget => _value.target;
  double get pressProgress => _press.value;
  bool get isDragging => _dragging;

  /// Droplet X scale: press spring composed with velocity stretch.
  double get scaleX {
    final v = _velocity.value / 10.0;
    final along = (v * 0.75).clamp(-_kStretchLimit, _kStretchLimit).toDouble();
    return _scaleX.value / (1.0 - along);
  }

  /// Droplet Y scale: press spring composed with velocity stretch.
  double get scaleY {
    final v = _velocity.value / 10.0;
    final across = (v * 0.25).clamp(-_kStretchLimit, _kStretchLimit).toDouble();
    return _scaleY.value * (1.0 - across);
  }

  void setCount(int count) {
    final next = math.max(1, count);
    if (next == _count) return;
    _count = next;
    final maxIndex = (_count - 1).toDouble();
    if (_value.value > maxIndex) _value.snapTo(maxIndex);
    if (_value.target > maxIndex) _value.animateTo(maxIndex);
    if (_value.target < 0.0) _value.animateTo(0.0);
  }

  void _applyPressOptics() {
    _press.retune(dampingRatio: _kPressDamping, stiffness: _kPressStiffness);
    _scaleX.retune(
      dampingRatio: _kScaleDampingX,
      stiffness: _kScaleStiffness,
    );
    _scaleY.retune(
      dampingRatio: _kScaleDampingY,
      stiffness: _kScaleStiffness,
    );
  }

  void _applyReleaseOptics() {
    _press.retune(
      dampingRatio: _kReleasePressDamping,
      stiffness: _kReleasePressStiffness,
    );
    _scaleX.retune(
      dampingRatio: _kReleaseScaleDampingX,
      stiffness: _kReleaseScaleStiffnessX,
    );
    _scaleY.retune(
      dampingRatio: _kReleaseScaleDampingY,
      stiffness: _kReleaseScaleStiffnessY,
    );
  }

  void press() {
    _lastSampleMs = null;
    _applyPressOptics();
    _press.animateTo(1.0);
    _scaleX.animateTo(_kPressedScale);
    _scaleY.animateTo(_kPressedScale);
    _schedule();
  }

  void release() {
    _releasePending = true;
    _schedule();
  }

  void beginDrag() {
    _dragging = true;
    _schedule();
  }

  void dragTo(double value) {
    if (!_dragging) return;
    _value.animateTo(value.clamp(0.0, (_count - 1).toDouble()).toDouble());
    _schedule();
  }

  void endDrag(int index) {
    if (!_dragging) return;
    _value.animateTo(index.clamp(0, _count - 1).toDouble());
    _velocity.animateTo(0.0);
    _dragging = false;
    _releasePending = true;
    _schedule();
  }

  void animateToIndex(int index, {bool immediate = false}) {
    final target = index.clamp(0, _count - 1).toDouble();
    if (immediate) {
      _stopTicker();
      _value.snapTo(target);
      _velocity.snapTo(0.0);
      _press.snapTo(0.0);
      _scaleX.snapTo(1.0);
      _scaleY.snapTo(1.0);
      _dragging = false;
      _releasePending = false;
      notifyListeners();
      return;
    }
    if (_dragging) return;
    if ((_value.target - target).abs() < 0.01) return;
    press();
    _value.animateTo(target);
    _velocity.animateTo(0.0);
    _releasePending = true;
    _schedule();
  }

  /// Reduced-motion jump: no springs, no ticker, no lens.
  void jumpTo(double value) {
    _stopTicker();
    _value.snapTo(value.clamp(0.0, (_count - 1).toDouble()).toDouble());
    _velocity.snapTo(0.0);
    _press.snapTo(0.0);
    _scaleX.snapTo(1.0);
    _scaleY.snapTo(1.0);
    _dragging = false;
    _releasePending = false;
    notifyListeners();
  }

  void _schedule() {
    if (_disposed) return;
    if (!_ticker.isActive) {
      _lastElapsed = null;
      _lastSampleMs = null;
      _ticker.start();
    }
  }

  void _stopTicker() {
    if (_ticker.isActive) _ticker.stop();
    _lastElapsed = null;
  }

  void _tick(Duration elapsed) {
    final rawDt = _lastElapsed == null
        ? 1.0 / 60.0
        : (elapsed - _lastElapsed!).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    final clockScale = MotionClock.durationScale;
    if (clockScale <= 0.0) {
      _stopTicker();
      _value.snapTo(_value.target);
      _velocity.snapTo(0.0);
      _press.snapTo(0.0);
      _scaleX.snapTo(1.0);
      _scaleY.snapTo(1.0);
      _dragging = false;
      _releasePending = false;
      notifyListeners();
      return;
    }
    final dt = (rawDt.clamp(0.0, 0.064) * clockScale).toDouble();
    var running = _value.step(dt);
    _sampleVelocity(dt);
    running = _velocity.step(dt) || running;
    running = _press.step(dt) || running;
    running = _scaleX.step(dt) || running;
    running = _scaleY.step(dt) || running;
    notifyListeners();
    _maybeFinishRelease();
    running =
        running ||
        _press.isRunning ||
        _scaleX.isRunning ||
        _scaleY.isRunning ||
        _value.isRunning ||
        _velocity.isRunning;
    if (!(running || _releasePending || _dragging)) {
      _stopTicker();
    }
  }

  void _sampleVelocity(double dt) {
    _sampleClockMs += dt * 1000.0;
    final last = _lastSampleMs;
    if (last == null) {
      _lastSampleMs = _sampleClockMs;
      _lastSampleValue = _value.value;
      return;
    }
    final dtMs = _sampleClockMs - last;
    if (dtMs < 8.0) return;
    final perSecond = (_value.value - _lastSampleValue) * 1000.0 / dtMs;
    _velocity.animateTo(perSecond / math.max(1, _count - 1));
    _lastSampleMs = _sampleClockMs;
    _lastSampleValue = _value.value;
  }

  void _maybeFinishRelease() {
    if (!_releasePending || _dragging) return;
    final threshold = math.max((_count - 1) * _kReleaseFraction, 0.001);
    if ((_value.value - _value.target).abs() > threshold) return;
    _releasePending = false;
    _applyReleaseOptics();
    _press.animateTo(0.0);
    _scaleX.animateTo(1.0);
    _scaleY.animateTo(1.0);
  }

  @override
  void dispose() {
    _disposed = true;
    if (_ticker.isActive) _ticker.stop();
    _ticker.dispose();
    super.dispose();
  }
}

class _DropletGeometry {
  const _DropletGeometry({
    required this.centerX,
    required this.centerY,
    required this.baseHalfW,
    required this.baseHalfH,
    required this.scaleX,
    required this.scaleY,
  });

  final double centerX;
  final double centerY;
  final double baseHalfW;
  final double baseHalfH;
  final double scaleX;
  final double scaleY;

  double get visualWidth => baseHalfW * 2 * scaleX;
  double get visualHeight => baseHalfH * 2 * scaleY;

  Rect get visualRect => Rect.fromCenter(
    center: Offset(centerX, centerY),
    width: visualWidth,
    height: visualHeight,
  );

  RRect capsuleRRect({Offset offset = Offset.zero}) {
    final radius = math.min(baseHalfW, baseHalfH);
    final rx = radius * scaleX.abs();
    final ry = radius * scaleY.abs();
    return RRect.fromRectAndCorners(
      visualRect.shift(offset),
      topLeft: Radius.elliptical(rx, ry),
      topRight: Radius.elliptical(rx, ry),
      bottomLeft: Radius.elliptical(rx, ry),
      bottomRight: Radius.elliptical(rx, ry),
    );
  }

  Path capsulePath({Offset offset = Offset.zero}) =>
      Path()..addRRect(capsuleRRect(offset: offset));
}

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

  @visibleForTesting
  static const Key hostKey = ValueKey<String>('floatingNavHost');

  @visibleForTesting
  static const Key restingDropletKey = ValueKey<String>(
    'floatingNavRestingDroplet',
  );

  @visibleForTesting
  static const Key dropletBoundsKey = ValueKey<String>(
    'floatingNavDropletBounds',
  );

  @visibleForTesting
  static const Key lensKey = ValueKey<String>('floatingNavDropletLens');

  @override
  State<FloatingNavigationBar> createState() => _FloatingNavigationBarState();
}

class _FloatingNavigationBarState extends State<FloatingNavigationBar>
    with TickerProviderStateMixin {
  late final _DropletMotion _motion;
  final GlobalKey _barKey = GlobalKey();

  bool _motionDisabled = false;
  int? _activePointer;
  Offset? _downGlobalPosition;
  double _dragStartValue = 0.0;
  bool _draggingReduced = false;
  double _slotWidth = _kIndicatorWidth - 2 * _kIndicatorPaddingInt;

  ui.FragmentShader? _lensShader;
  bool _lensLoading = false;
  bool _lensFailed = false;

  bool get _noMotion => _motionDisabled || MotionClock.isInstant;

  @override
  void initState() {
    super.initState();
    _motion = _DropletMotion(
      vsync: this,
      index: widget.selectedIndex,
      count: widget.destinations.length,
    );
    if (ui.ImageFilter.isShaderFilterSupported) {
      _loadLensShader();
    }
  }

  Future<void> _loadLensShader() async {
    if (_lensShader != null || _lensLoading || _lensFailed) return;
    _lensLoading = true;
    try {
      final program = await ui.FragmentProgram.fromAsset(_kDropletLensAsset);
      if (!mounted) return;
      _lensShader = program.fragmentShader();
      setState(() {});
    } catch (error) {
      _lensFailed = true;
      debugPrint(
        '[FloatingNavigationBar] droplet lens shader unavailable: $error',
      );
    } finally {
      _lensLoading = false;
    }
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
    _downGlobalPosition = null;
    _draggingReduced = false;
    _motion.animateToIndex(widget.selectedIndex, immediate: true);
  }

  @override
  void didUpdateWidget(FloatingNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.destinations.length != widget.destinations.length) {
      _motion.setCount(widget.destinations.length);
    }
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _motion.animateToIndex(
        widget.selectedIndex,
        immediate: _noMotion,
      );
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    _lensShader?.dispose();
    super.dispose();
  }

  _DropletGeometry _geometryFor(
    double slotWidth, {
    double hostScale = 1.0,
    double barWidth = 0.0,
  }) {
    final barCenterX = barWidth / 2;
    final baseCenterX =
        _kIndicatorPaddingInt + (_motion.position + 0.5) * slotWidth;
    return _DropletGeometry(
      centerX: barCenterX + (baseCenterX - barCenterX) * hostScale,
      centerY: _kNavigationHeight / 2,
      baseHalfW: slotWidth / 2,
      baseHalfH: _kIndicatorHeight / 2,
      scaleX: _motion.scaleX * hostScale,
      scaleY: _motion.scaleY * hostScale,
    );
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_activePointer != null) return;
    _activePointer = event.pointer;
    _downGlobalPosition = event.position;
    if (_noMotion) return;
    final geometry = _geometryFor(_slotWidth);
    final halfWidth = geometry.baseHalfW * geometry.scaleX.abs();
    if ((event.localPosition.dx - geometry.centerX).abs() <= halfWidth) {
      _motion.press();
    }
  }

  void _handlePointerEnd(PointerEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    _downGlobalPosition = null;
    if (!_noMotion) {
      _motion.release();
    }
  }

  void _handleDragStart(DragStartDetails details) {
    final maxIndex = (widget.destinations.length - 1).toDouble();
    _dragStartValue = _motion.valueTarget.clamp(0.0, maxIndex).toDouble();
    if (_noMotion) {
      _draggingReduced = true;
      return;
    }
    _motion
      ..press()
      ..beginDrag();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    final maxIndex = (widget.destinations.length - 1).toDouble();
    final down = _downGlobalPosition;
    final delta = down == null ? 0.0 : details.globalPosition.dx - down.dx;
    final value = (_dragStartValue + delta / _slotWidth)
        .clamp(0.0, maxIndex)
        .toDouble();
    if (_noMotion) {
      if (_draggingReduced) _motion.jumpTo(value);
      return;
    }
    _motion.dragTo(value);
  }

  void _handleDragEnd(DragEndDetails details) {
    final maxIndex = widget.destinations.length - 1;
    if (_noMotion) {
      if (!_draggingReduced) return;
      _draggingReduced = false;
      final nearest = _motion.valueTarget.round().clamp(0, maxIndex);
      if (nearest != widget.selectedIndex &&
          widget.onDestinationSelected != null) {
        _motion.jumpTo(nearest.toDouble());
        widget.onDestinationSelected!(nearest);
      } else {
        _motion.jumpTo(widget.selectedIndex.toDouble());
      }
      return;
    }
    if (!_motion.isDragging) return;
    final index = _motion.valueTarget.round().clamp(0, maxIndex);
    _motion.endDrag(index);
    if (index != widget.selectedIndex && widget.onDestinationSelected != null) {
      widget.onDestinationSelected!(index);
    }
  }

  void _handleDragCancel() {
    if (_noMotion) {
      if (!_draggingReduced) return;
      _draggingReduced = false;
      _motion.jumpTo(widget.selectedIndex.toDouble());
      return;
    }
    if (!_motion.isDragging) return;
    _motion.endDrag(widget.selectedIndex);
  }

  VoidCallback _handleTap(int index) {
    return widget.onDestinationSelected != null
        ? () => widget.onDestinationSelected!(index)
        : () {};
  }

  Widget _buildDropletTabsCopy(
    BuildContext context, {
    required NavigationDestinationLabelBehavior labelBehavior,
  }) {
    final navigationBarTheme = NavigationBarTheme.of(context);
    final defaults = _NavigationBarDefaultsM3(context);
    const selectedState = <WidgetState>{WidgetState.selected};
    const unselectedState = <WidgetState>{};
    const disabledState = <WidgetState>{WidgetState.disabled};
    final selectedIconTheme =
        navigationBarTheme.iconTheme?.resolve(selectedState) ??
        defaults.iconTheme!.resolve(selectedState)!;
    final unselectedIconTheme =
        navigationBarTheme.iconTheme?.resolve(unselectedState) ??
        defaults.iconTheme!.resolve(unselectedState)!;
    final disabledIconTheme =
        navigationBarTheme.iconTheme?.resolve(disabledState) ??
        defaults.iconTheme!.resolve(disabledState)!;
    TextStyle? resolveLabelStyle(Set<WidgetState> states) =>
        widget.labelTextStyle?.resolve(states) ??
        navigationBarTheme.labelTextStyle?.resolve(states) ??
        defaults.labelTextStyle!.resolve(states);
    final selectedLabelStyle = resolveLabelStyle(selectedState);
    final unselectedLabelStyle = resolveLabelStyle(unselectedState);
    final disabledLabelStyle = resolveLabelStyle(disabledState);
    final labelPadding =
        widget.labelPadding ??
        navigationBarTheme.labelPadding ??
        defaults.labelPadding!;
    final children = <Widget>[];
    for (var i = 0; i < widget.destinations.length; i++) {
      final destination = widget.destinations[i];
      Widget content;
      if (destination is FloatingNavigationDestination) {
        final selected = i == widget.selectedIndex;
        final enabled = destination.enabled;
        final showLabel = switch (labelBehavior) {
          NavigationDestinationLabelBehavior.alwaysShow => true,
          NavigationDestinationLabelBehavior.alwaysHide => false,
          NavigationDestinationLabelBehavior.onlyShowSelected => selected,
        };
        final iconTheme = enabled
            ? (selected ? selectedIconTheme : unselectedIconTheme)
            : disabledIconTheme;
        final labelStyle = enabled
            ? (selected ? selectedLabelStyle : unselectedLabelStyle)
            : disabledLabelStyle;
        final icon = selected
            ? (destination.selectedIcon ?? destination.icon)
            : destination.icon;
        content = Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconTheme.merge(data: iconTheme, child: icon),
              Opacity(
                opacity: showLabel ? 1.0 : 0.0,
                child: Padding(
                  padding: labelPadding,
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: _kMaxLabelTextScaleFactor,
                    child: Text(destination.label, style: labelStyle),
                  ),
                ),
              ),
            ],
          ),
        );
      } else {
        content = destination;
      }
      children.add(
        Expanded(
          // Each tab zooms about its own centre. The tab content is built once
          // and reused as the AnimatedBuilder child, so a droplet frame only
          // swaps the transform instead of rebuilding icon and label widgets.
          child: AnimatedBuilder(
            animation: _motion,
            child: content,
            builder: (context, child) {
              final zoom =
                  1.0 +
                  _kTabZoom * _motion.pressProgress.clamp(0.0, 1.0).toDouble();
              return Transform.scale(
                scale: zoom,
                alignment: Alignment.center,
                child: child,
              );
            },
          ),
        ),
      );
    }
    return Padding(
      padding: _kIndicatorPadding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  ui.ImageFilter _buildLensFilter({
    required _DropletGeometry geometry,
    required double press,
    required double hostScale,
    required Size barSize,
    required Color surfaceTint,
  }) {
    final shader = _lensShader!;
    final band = math.min(
      _kDropletRefractionBand,
      geometry.baseHalfH * 2 * 0.18,
    );
    final box = _barKey.currentContext?.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero)
        : Offset.zero;
    final view = View.of(context);
    final viewLogical = view.physicalSize / view.devicePixelRatio;
    final barHalfW = barSize.width * hostScale / 2;
    final barHalfH = barSize.height * hostScale / 2;
    final barRadius = GlassRadii.capsule(_kNavigationHeight) * hostScale;
    shader
      ..setFloat(2, viewLogical.width)
      ..setFloat(3, viewLogical.height)
      ..setFloat(4, origin.dx + geometry.centerX)
      ..setFloat(5, origin.dy + geometry.centerY)
      ..setFloat(6, geometry.baseHalfW)
      ..setFloat(7, geometry.baseHalfH)
      ..setFloat(8, geometry.scaleX)
      ..setFloat(9, geometry.scaleY)
      ..setFloat(10, band * press)
      ..setFloat(11, -band * _kDropletRefractionRatio * press)
      ..setFloat(12, surfaceTint.r)
      ..setFloat(13, surfaceTint.g)
      ..setFloat(14, surfaceTint.b)
      ..setFloat(15, surfaceTint.a)
      ..setFloat(16, barSize.width / 2 - geometry.centerX)
      ..setFloat(17, barHalfW)
      ..setFloat(18, barHalfH)
      ..setFloat(19, barRadius)
      ..setFloat(20, _kDropletAberration)
      ..setFloat(21, press);
    return ui.ImageFilter.shader(shader);
  }

  Widget _buildLensLayers(
    BuildContext context, {
    required _DropletGeometry geometry,
    required RRect capsuleRRect,
    required double press,
    required double hostScale,
    required Size barSize,
    required Color surfaceTint,
    required bool useShader,
    required Widget copy,
  }) {
    final overlayRect = geometry.visualRect.inflate(_kDropletCapsulePad);
    final offset = -overlayRect.topLeft;
    final localCapsule = Path()..addRRect(capsuleRRect.shift(offset));
    final children = <Widget>[];
    if (!useShader) {
      final barCenter = Offset(barSize.width / 2, _kNavigationHeight / 2);
      final scaledBarRect = Rect.fromCenter(
        center: barCenter,
        width: barSize.width * hostScale,
        height: barSize.height * hostScale,
      );
      final barPath = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            scaledBarRect,
            Radius.circular(
              GlassRadii.capsule(_kNavigationHeight) * hostScale,
            ),
          ),
        );
      final overflowLocal = ui.Path.combine(
        ui.PathOperation.difference,
        Path()..addRRect(capsuleRRect),
        barPath,
      ).shift(offset);
      children.add(
        Positioned(
          left: overlayRect.left,
          top: overlayRect.top,
          width: overlayRect.width,
          height: overlayRect.height,
          child: ClipPath(
            clipper: _PathClipper(overflowLocal),
            child: ColoredBox(
              color: surfaceTint,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
    }
    children.addAll(<Widget>[
      Positioned(
        left: overlayRect.left,
        top: overlayRect.top,
        width: overlayRect.width,
        height: overlayRect.height,
        child: ClipPath(
          clipper: _PathClipper(localCapsule),
          child: ColoredBox(
            color: Colors.black.withValues(alpha: 0.031 * press),
            child: const SizedBox.expand(),
          ),
        ),
      ),
      Positioned.fill(
        child: ExcludeSemantics(
          child: ClipPath(
            clipper: _PathClipper(Path()..addRRect(capsuleRRect)),
            child: Transform.scale(
              scale: hostScale,
              alignment: Alignment.center,
              child: copy,
            ),
          ),
        ),
      ),
      if (useShader)
        Positioned(
          left: overlayRect.left,
          top: overlayRect.top,
          width: overlayRect.width,
          height: overlayRect.height,
          child: ClipPath(
            clipper: _PathClipper(localCapsule),
            child: BackdropFilter(
              filter: _buildLensFilter(
                geometry: geometry,
                press: press,
                hostScale: hostScale,
                barSize: barSize,
                surfaceTint: surfaceTint,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
    ]);
    return Positioned.fill(
      child: IgnorePointer(
        child: KeyedSubtree(
          key: FloatingNavigationBar.lensKey,
          child: Stack(
            clipBehavior: Clip.none,
            children: children,
          ),
        ),
      ),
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
    final barWidth = count * _kIndicatorWidth;
    final barSize = Size(barWidth, _kNavigationHeight);
    final slotWidth = (barWidth - 2 * _kIndicatorPaddingInt) / count;
    _slotWidth = slotWidth;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final indicatorColor =
        widget.indicatorColor ??
        navigationBarTheme.indicatorColor ??
        defaults.indicatorColor!;
    final surfaceTint = dark
        ? const Color(0x662C2C2E)
        : const Color(0x66F2F2F7);
    final highlightPainter = _BarHighlightPainter(
      motion: _motion,
      slotWidth: slotWidth,
      dark: dark,
    );

    final baseStack = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Positioned.fill(
          child: GlassSurface(
            borderRadius: GlassRadii.capsule(_kNavigationHeight),
            borderSide: defaults.borderSide,
            // The press spring grows the bar by _kPillGrowthDp (8dp) inside
            // a Transform.scale; keep the premium own layer's paint bounds a
            // little wider than the layout box so the swelled edge is not
            // hard-clipped (4dp horizontally, 1dp vertically at full press).
            clipExpansion: const EdgeInsets.symmetric(
              horizontal: 5,
              vertical: 2,
            ),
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
              child: const SizedBox.expand(),
            ),
            child: const SizedBox.expand(),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: ClipPath(
              clipper: _PathClipper(
                _kNavigationShape.getOuterPath(Offset.zero & barSize),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  CustomPaint(painter: highlightPainter),
                  AnimatedBuilder(
                    animation: _motion,
                    builder: (context, _) {
                      final p = _motion.pressProgress
                          .clamp(0.0, 1.0)
                          .toDouble();
                      final centerX =
                          _kIndicatorPaddingInt +
                          (_motion.position + 0.5) * slotWidth;
                      return Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          Positioned(
                            left: centerX - slotWidth / 2,
                            top: (_kNavigationHeight - _kIndicatorHeight) / 2,
                            width: slotWidth,
                            height: _kIndicatorHeight,
                            child: Opacity(
                              opacity: (1.0 - p).clamp(0.0, 1.0),
                              child: DecoratedBox(
                                key: FloatingNavigationBar.restingDropletKey,
                                decoration: ShapeDecoration(
                                  shape: _kIndicatorShape,
                                  color: indicatorColor,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    final tabsRow = Padding(
      padding: _kIndicatorPadding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
    );

    final tabsCopy = _buildDropletTabsCopy(
      context,
      labelBehavior: effectiveLabelBehavior,
    );

    final content = SizedBox(
      key: _barKey,
      height: _kNavigationHeight,
      width: barWidth,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _handlePointerDown,
        onPointerUp: _handlePointerEnd,
        onPointerCancel: _handlePointerEnd,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: _handleDragStart,
          onHorizontalDragUpdate: _handleDragUpdate,
          onHorizontalDragEnd: _handleDragEnd,
          onHorizontalDragCancel: _handleDragCancel,
          child: AnimatedBuilder(
            animation: _motion,
            child: baseStack,
            builder: (context, baseChild) {
              final press = _motion.pressProgress.clamp(0.0, 1.0).toDouble();
              final hostScale = 1.0 + (_kPillGrowthDp / barWidth) * press;
              final geometry = _geometryFor(
                slotWidth,
                hostScale: hostScale,
                barWidth: barWidth,
              );
              final lensActive = press > 0.01;
              final useShader =
                  _lensShader != null && ui.ImageFilter.isShaderFilterSupported;
              final capsuleRRect = geometry.capsuleRRect();
              final children = <Widget>[
                Positioned.fill(
                  child: Transform.scale(
                    key: FloatingNavigationBar.hostKey,
                    scale: hostScale,
                    alignment: Alignment.center,
                    child: baseChild!,
                  ),
                ),
              ];
              if (lensActive) {
                children.add(
                  _buildLensLayers(
                    context,
                    geometry: geometry,
                    capsuleRRect: capsuleRRect,
                    press: press,
                    hostScale: hostScale,
                    barSize: barSize,
                    surfaceTint: surfaceTint,
                    useShader: useShader,
                    copy: tabsCopy,
                  ),
                );
              }
              children.add(
                Positioned.fill(
                  child: ClipPath(
                    clipper: _OutsideCapsuleClipper(
                      lensActive ? capsuleRRect : null,
                    ),
                    child: Transform.scale(
                      scale: hostScale,
                      alignment: Alignment.center,
                      child: tabsRow,
                    ),
                  ),
                ),
              );
              if (lensActive) {
                final bounds = geometry.visualRect;
                children.add(
                  Positioned(
                    left: bounds.left,
                    top: bounds.top,
                    width: bounds.width,
                    height: bounds.height,
                    child: const IgnorePointer(
                      child: SizedBox.expand(
                        key: FloatingNavigationBar.dropletBoundsKey,
                      ),
                    ),
                  ),
                );
              }
              return Stack(
                clipBehavior: Clip.none,
                children: children,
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
      child: content,
    );
  }
}

class _PathClipper extends CustomClipper<Path> {
  const _PathClipper(this.path);

  final Path path;

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(covariant _PathClipper oldClipper) =>
      oldClipper.path != path;
}

class _OutsideCapsuleClipper extends CustomClipper<Path> {
  const _OutsideCapsuleClipper(this.capsule);

  final RRect? capsule;

  @override
  Path getClip(Size size) {
    final path = Path()..addRect(Offset.zero & size);
    final capsule = this.capsule;
    if (capsule == null) return path;
    // Even-odd with the capsule inside the bar rect cuts the capsule out
    // without a Path.combine boolean pass on every frame of the motion.
    return path
      ..fillType = PathFillType.evenOdd
      ..addRRect(capsule);
  }

  @override
  bool shouldReclip(covariant _OutsideCapsuleClipper oldClipper) =>
      oldClipper.capsule != capsule;
}

/// Press rim highlight: the only whole-bar marker of the press besides the
/// droplet and host growth. It deliberately adds no additive white wash or
/// radial bloom over the bar; that plus-blended highlight brightened the whole
/// bar the instant a tab was pressed (a visible flash in dark mode).
class _BarHighlightPainter extends CustomPainter {
  _BarHighlightPainter({
    required this.motion,
    required this.slotWidth,
    required this.dark,
  }) : super(repaint: motion);

  final _DropletMotion motion;
  final double slotWidth;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final p = motion.pressProgress.clamp(0.0, 1.0).toDouble();
    if (p <= 0.001) return;
    final rimRect = (Offset.zero & size).deflate(1.0);
    final rimPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          rimRect,
          Radius.circular(math.max(0.0, _kNavigationHeight / 2 - 1.0)),
        ),
      );
    canvas.drawPath(
      rimPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(
          alpha: (dark ? 0.12 : 0.18) * p,
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _BarHighlightPainter oldDelegate) =>
      oldDelegate.motion != motion ||
      oldDelegate.slotWidth != slotWidth ||
      oldDelegate.dark != dark;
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
      child: _NavigationBarDestinationLayout(
        icon: widget.buildIcon(context),
        iconKey: iconKey,
        label: widget.buildLabel(context),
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

const _indicatorDark = Color(0x1AFFFFFF);
const _indicatorLight = Color(0x0D000000);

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

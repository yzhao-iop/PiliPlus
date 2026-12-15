/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:math' as math;

import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/widgets/loading_widget/morphs.dart';
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:flutter/semantics.dart';
import 'package:material_new_shapes/material_new_shapes.dart';
import 'package:material_ui/material_ui.dart';

/// reimplement of https://github.com/EmilyMoonstone/material_3_expressive/tree/main/packages/loading_indicator_m3e

class M3ELoadingIndicator extends StatefulWidget {
  const M3ELoadingIndicator({
    super.key,
    // this.childKey,
    this.morphs,
    this.color,
    this.size = const Size.square(40),
  });
  final List<Morph>? morphs;

  final Color? color;
  final Size size;
  // final Key? childKey;

  @override
  State<M3ELoadingIndicator> createState() => _M3ELoadingIndicatorState();
}

class _M3ELoadingIndicatorState extends State<M3ELoadingIndicator>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const int _morphIntervalMs = 650;
  static const double _fullRotation = 2 * math.pi;
  static const int _globalRotationDurationMs = 4666;
  static const double _quarterRotation = _fullRotation / 4;

  late final List<Morph> _morphs;
  AnimationController? _controller;

  int _morphIndex = 1;

  double _morphRotationTarget = _quarterRotation;

  bool _animationsDisabled = false;
  bool _appActive = true;

  static SpringSimulation _makeSimulation(double from) => SpringSimulation(
    SpringDescription.withDampingRatio(ratio: 0.6, stiffness: 200.0, mass: 1.0),
    from,
    1.0,
    5.0,
    snapToEnd: true,
  );

  void _statusListener(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _startAnimation();
    }
  }

  void _startAnimation() {
    final controller = _controller;
    if (controller == null) return;
    _morphIndex++;
    _morphRotationTarget =
        (_morphRotationTarget + _quarterRotation) % _fullRotation;
    controller.animateWith(_makeSimulation(0.0));
  }

  @override
  void initState() {
    super.initState();
    _morphs = widget.morphs ?? Morphs.loadingMorphs;
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _appActive = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animationsDisabled = isMotionDisabled(context);
    _syncController();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    _syncController();
  }

  void _syncController() {
    final shouldRun = !_animationsDisabled && _appActive;
    if (shouldRun) {
      if (_controller == null) {
        _morphIndex = 1;
        _morphRotationTarget = _quarterRotation;
        final controller = AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: _morphIntervalMs),
        )..addStatusListener(_statusListener);
        _controller = controller;
        controller.animateWith(_makeSimulation(0.0));
      } else if (!_controller!.isAnimating) {
        // Resume the current morph from wherever it paused instead of
        // restarting from zero.
        _controller!.animateWith(_makeSimulation(_controller!.value));
      }
      return;
    }
    final controller = _controller;
    if (controller == null) return;
    controller.stop(canceled: false);
    if (_animationsDisabled) {
      _controller = null;
      controller.removeStatusListener(_statusListener);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!controller.isAnimating) controller.dispose();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller
      ?..removeStatusListener(_statusListener)
      ..dispose();
    super.dispose();
  }

  double _calcAngle(double progress) {
    final elapsedInMs =
        _morphIntervalMs * (_morphIndex - 1) +
        (_controller?.lastElapsedDuration?.inMilliseconds ?? 0);
    final globalRotation =
        (elapsedInMs % _globalRotationDurationMs) /
        _globalRotationDurationMs *
        _fullRotation;

    return progress * _quarterRotation + _morphRotationTarget + globalRotation;
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? ColorScheme.of(context).secondaryFixedDim;
    final controller = _controller;
    if (_animationsDisabled || controller == null) {
      return RawM3ELoadingIndicator(
        morph: _morphs[_morphIndex % _morphs.length],
        progress: 1.0,
        angle: _morphRotationTarget,
        color: color,
        size: widget.size,
      );
    }
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final progress = controller.value;
        return RawM3ELoadingIndicator(
          // key: widget.childKey,
          morph: _morphs[_morphIndex % _morphs.length],
          progress: progress,
          angle: _calcAngle(progress),
          color: color,
          size: widget.size,
        );
      },
    );
  }
}

class RawM3ELoadingIndicator extends LeafRenderObjectWidget {
  const RawM3ELoadingIndicator({
    super.key,
    required this.morph,
    required this.progress,
    required this.angle,
    required this.color,
    required this.size,
  });

  final Morph morph;
  final double progress;
  final double angle;
  final Color color;
  final Size size;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderM3ELoadingIndicator(
      morph: morph,
      progress: progress,
      angle: angle,
      color: color,
      size: size,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderM3ELoadingIndicator renderObject,
  ) {
    renderObject
      ..morph = morph
      ..progress = progress
      ..angle = angle
      ..color = color
      ..preferredSize = size;
  }
}

class RenderM3ELoadingIndicator extends RenderBox {
  RenderM3ELoadingIndicator({
    required this._morph,
    required this._progress,
    required this._angle,
    required Color color,
    required Size size,
  }) : _preferredSize = size,
       _color = color,
       _paint = Paint()
         ..style = PaintingStyle.fill
         ..color = color;

  Morph _morph;
  Morph get morph => _morph;
  set morph(Morph value) {
    if (_morph == value) return;
    _morph = value;
    markNeedsPaint();
  }

  double _progress;
  double get progress => _progress;
  set progress(double value) {
    if (_progress == value) return;
    _progress = value;
    markNeedsPaint();
  }

  double _angle;
  double get angle => _angle;
  set angle(double value) {
    if (_angle == value) return;
    _angle = value;
    markNeedsPaint();
  }

  Color _color;
  final Paint _paint;
  set color(Color value) {
    if (_color == value) return;
    _paint.color = _color = value;
    markNeedsPaint();
  }

  Size _preferredSize;
  set preferredSize(Size value) {
    if (_preferredSize == value) return;
    _preferredSize = size;
    markNeedsLayout();
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    return constraints.constrain(_preferredSize);
  }

  @override
  void performLayout() {
    size = computeDryLayout(constraints);
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.role = .loadingSpinner;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final width = size.width;
    final value = size.width / 2;
    final matrix =
        Matrix4.translationValues(offset.dx + value, offset.dy + value, 0.0)
          ..rotateZ(angle)
          ..translateByDouble(-value, -value, 0.0, 1.0)
          ..scaleByDouble(width, width, width, 1.0);
    final path = morph.toPath(progress: progress).transform(matrix.storage);

    context.canvas.drawPath(path, _paint);
  }
}

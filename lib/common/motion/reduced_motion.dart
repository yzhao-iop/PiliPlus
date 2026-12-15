import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:flutter/widgets.dart';

/// Carries the iOS-style Reduce Motion flag, which Flutter 3.47 does not map
/// onto [MediaQueryData.disableAnimations].
///
/// Android's "Remove animations" arrives as
/// [MediaQueryData.disableAnimations]; iOS's "Reduce Motion" arrives as
/// [AccessibilityFeatures.reduceMotion] and, per Flutter's documentation, is
/// a separate signal. The motion layer checks both so either setting disables
/// its custom animations.
class MotionAccessibility extends InheritedWidget {
  const MotionAccessibility({
    super.key,
    required this.reduceMotion,
    required super.child,
  });

  final bool reduceMotion;

  static bool? maybeReduceMotionOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<MotionAccessibility>()
        ?.reduceMotion;
  }

  @override
  bool updateShouldNotify(MotionAccessibility oldWidget) {
    return reduceMotion != oldWidget.reduceMotion;
  }
}

/// Watches platform accessibility changes and publishes the reduce-motion
/// flag through [MotionAccessibility].
///
/// Mount once near the root of the widget tree (inside the app builder, below
/// [MediaQuery]). Widgets that read [shouldReduceMotion] then rebuild when
/// the system flag flips, including the iOS-only Reduce Motion signal.
class MotionAccessibilityHost extends StatefulWidget {
  const MotionAccessibilityHost({super.key, required this.child});

  final Widget child;

  @override
  State<MotionAccessibilityHost> createState() =>
      _MotionAccessibilityHostState();
}

class _MotionAccessibilityHostState extends State<MotionAccessibilityHost>
    with WidgetsBindingObserver {
  bool _reduceMotion = false;

  bool _readFlag() {
    final features =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
    return features.reduceMotion || features.disableAnimations;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reduceMotion = _readFlag();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAccessibilityFeatures() {
    final next = _readFlag();
    if (next != _reduceMotion && mounted) {
      setState(() => _reduceMotion = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget child = MotionAccessibility(
      reduceMotion: _reduceMotion,
      child: widget.child,
    );
    // Map the platform Reduce Motion flag onto MediaQuery.disableAnimations so
    // framework and glass-package animations honour it as well.
    final data = MediaQuery.maybeOf(context);
    if (_reduceMotion && data != null && !data.disableAnimations) {
      child = MediaQuery(
        data: data.copyWith(disableAnimations: true),
        child: child,
      );
    }
    return child;
  }
}

/// Platform-level "Remove animations" / "Reduce Motion" signals, readable
/// without a [BuildContext] (render objects and controllers).
bool get platformReduceMotion {
  final features =
      WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
  return features.disableAnimations || features.reduceMotion;
}

/// Whether custom motion should be skipped in this subtree.
///
/// Checks both system signals: [MediaQueryData.disableAnimations] and the
/// [MotionAccessibility] scope / [AccessibilityFeatures.reduceMotion] pair.
bool shouldReduceMotion(BuildContext context) {
  if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return true;
  final scoped = MotionAccessibility.maybeReduceMotionOf(context);
  if (scoped != null) return scoped;
  final features = View.maybeOf(context)?.platformDispatcher.accessibilityFeatures;
  return (features?.reduceMotion ?? false) ||
      (features?.disableAnimations ?? false);
}

/// Whether motion is disabled either by accessibility or by the motion
/// clock's "关闭" speed setting.
bool isMotionDisabled(BuildContext context) {
  return shouldReduceMotion(context) || MotionClock.isInstant;
}

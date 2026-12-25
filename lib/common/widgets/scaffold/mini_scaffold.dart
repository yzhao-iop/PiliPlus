import 'dart:async' show Completer;

import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_bottom_sheet.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/scaffold/bottom_sheet.dart';
import 'package:PiliPlus/common/widgets/scaffold/bottom_sheet_layout.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassMaterializeTransition;
import 'package:material_ui/material_ui.dart' hide Springs;

class MiniScaffold extends StatefulWidget {
  const MiniScaffold({
    super.key,
    required this.body,
  });

  final Widget body;

  static MiniScaffoldState of(BuildContext context) {
    return context.findAncestorStateOfType<MiniScaffoldState>()!;
  }

  static MiniScaffoldState? maybeOf(BuildContext context) {
    return context.findAncestorStateOfType<MiniScaffoldState>();
  }

  @override
  State<MiniScaffold> createState() => MiniScaffoldState();
}

class MiniScaffoldState extends State<MiniScaffold>
    with TickerProviderStateMixin {
  PersistentBottomSheetController? _currentBottomSheet;

  void _closeCurrentBottomSheet() {
    if (_currentBottomSheet != null) {
      if (!_currentBottomSheet!.isLocalHistoryEntry) {
        _currentBottomSheet!.close();
      }
      assert(() {
        _currentBottomSheet?.completer.future.whenComplete(() {
          assert(_currentBottomSheet == null);
        });
        return true;
      }());
    }
  }

  PersistentBottomSheetController _buildBottomSheet(
    WidgetBuilder builder, {
    required AnimationController animationController,
    BoxConstraints? constraints,
    bool? enableDrag,
    AnimationStyle? animationStyle,
    bool shouldDisposeAnimationController = true,
    double dragHeight = kBottomSheetDragHeight,
  }) {
    final completer = Completer<void>();
    final bottomSheetKey = GlobalKey<StandardBottomSheetState>();
    late StandardBottomSheet bottomSheet;

    var removedEntry = false;
    var doingDispose = false;

    void removeCurrentBottomSheet() {
      removedEntry = true;
      if (_currentBottomSheet == null) {
        return;
      }
      assert(_currentBottomSheet!.widget == bottomSheet);
      assert(bottomSheetKey.currentState != null);

      bottomSheetKey.currentState!.close();

      completer.complete();
    }

    final LocalHistoryEntry entry = LocalHistoryEntry(
      onRemove: () {
        if (!removedEntry &&
            _currentBottomSheet?.widget == bottomSheet &&
            !doingDispose) {
          removeCurrentBottomSheet();
        }
      },
    );

    void removeEntryIfNeeded() {
      if (!removedEntry) {
        entry.remove();
        removedEntry = true;
      }
    }

    bottomSheet = _StandardBottomSheet(
      key: bottomSheetKey,
      animationController: animationController,
      animationStyle: animationStyle,
      enableDrag: enableDrag ?? true,
      dragHeight: dragHeight,
      onClosing: () {
        if (_currentBottomSheet == null) {
          return;
        }
        assert(_currentBottomSheet!.widget == bottomSheet);
        removeEntryIfNeeded();
      },
      onDismissed: () {
        if (bottomSheet == _currentBottomSheet?.widget) {
          _currentBottomSheet = null;
          if (mounted) {
            setState(() {});
          }
        }
      },
      onDispose: () {
        doingDispose = true;
        removeEntryIfNeeded();
        if (shouldDisposeAnimationController) {
          animationController.dispose();
        }
      },
      builder: builder,
      isPersistent: false,
      constraints: constraints,
    );

    (Get.routing.route! as ModalRoute).addLocalHistoryEntry(entry);

    return PersistentBottomSheetController(
      bottomSheet,
      completer,
      entry.remove,
      (VoidCallback fn) {
        bottomSheetKey.currentState?.setState(fn);
      },
      true,
    );
  }

  PersistentBottomSheetController showBottomSheet(
    WidgetBuilder builder, {
    BoxConstraints? constraints,
    bool? enableDrag,
    AnimationController? transitionAnimationController,
    AnimationStyle? sheetAnimationStyle,
    double dragHeight = kBottomSheetDragHeight,
  }) {
    _closeCurrentBottomSheet();
    // Follow the shared large-window tempo while glass is on; a caller that
    // brought its own style keeps it.
    final effectiveStyle =
        sheetAnimationStyle ??
        (GlassEffect.isActive ? glassSheetAnimationStyle(context) : null);
    final AnimationController controller =
        (transitionAnimationController ??
              BottomSheet.createAnimationController(
                this,
                sheetAnimationStyle: effectiveStyle,
              ))
          ..forward();
    setState(() {
      _currentBottomSheet = _buildBottomSheet(
        builder,
        animationController: controller,
        animationStyle: effectiveStyle,
        constraints: constraints,
        enableDrag: enableDrag,
        dragHeight: dragHeight,
        shouldDisposeAnimationController: transitionAnimationController == null,
      );
    });
    return _currentBottomSheet!;
  }

  @override
  Widget build(BuildContext context) {
    return BottomSheetLayout(
      body: widget.body,
      bottomSheet: _currentBottomSheet?.widget,
    );
  }
}

class _StandardBottomSheet extends StandardBottomSheet {
  const _StandardBottomSheet({
    super.key,
    required super.animationController,
    super.enableDrag,
    required super.onClosing,
    required super.onDismissed,
    required super.builder,
    super.isPersistent,
    super.constraints,
    super.onDispose,
    this.animationStyle,
    this.dragHeight = kBottomSheetDragHeight,
  });

  final double dragHeight;
  final AnimationStyle? animationStyle;

  @override
  StandardBottomSheetState<_StandardBottomSheet> createState() =>
      _StandardBottomSheetState();
}

class _StandardBottomSheetState
    extends StandardBottomSheetState<_StandardBottomSheet> {
  bool _dragging = false;
  double? _dragOrigin;
  double _dragTarget = 1.0;

  late final Animation<double> _motionProgress = _SheetMotionProgress(
    widget.animationController,
    () => _progress(widget.animationController),
  );

  @override
  void initState() {
    super.initState();
    widget.animationController.addStatusListener(_handleMotionStatus);
  }

  @override
  void dispose() {
    widget.animationController.removeStatusListener(_handleMotionStatus);
    super.dispose();
  }

  void _handleMotionStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _dragOrigin = null;
      _dragging = false;
    }
  }

  @override
  void handleDragStart(DragStartDetails details) {
    super.handleDragStart(details);
    if (widget.animationStyle == null) return;
    _dragging = true;
    _dragOrigin = null;
  }

  @override
  void handleDragEnd(DragEndDetails details, {bool? isClosing}) {
    super.handleDragEnd(details, isClosing: isClosing);
    if (widget.animationStyle == null) return;
    final controller = widget.animationController;
    final closing = isClosing ?? controller.status == AnimationStatus.reverse;
    _dragging = false;
    _dragOrigin = controller.value.clamp(0.0, 1.0);
    _dragTarget = closing ? 0.0 : 1.0;
    // Stock continues with a linear interpolation whose remaining duration is
    // shrunk to the released fraction, so a half-dragged sheet covers the
    // rest in half the time and an underdamped curve would then race to its
    // target. Continue on the shared physical popup spring instead: the
    // released position is the spring's start, and it gets the full nominal
    // settle window like every other popup.
    final simulation = (closing ? Springs.popupClose : Springs.popupOpen)
        .simulation(
          start: _dragOrigin!,
          end: _dragTarget,
          tolerance: const Tolerance(distance: 0.002, velocity: 0.02),
        );
    // A closing spring must report [AnimationStatus.reverse] so the scaffold's
    // dismissed callback removes the sheet; [animateWith] always reports its
    // status as forward, even when the target is zero.
    closing
        ? controller.animateBackWith(simulation)
        : controller.animateWith(simulation);
  }

  @override
  void close() {
    final controller = widget.animationController;
    if (_dragOrigin != null &&
        _dragTarget == 0.0 &&
        !_dragging &&
        controller.isAnimating) {
      // A drag-to-dismiss already chose the shared retraction spring. The
      // scaffold removes its history entry through [onClosing] while that
      // spring is running; restarting the bound controller's linear reverse
      // here would replace the spring and drop its curve.
      return;
    }
    _dragOrigin = null;
    super.close();
  }

  /// Applies the supplied [AnimationStyle]'s direction-aware curves to the
  /// controller, preserving the finger position while dragging and handing a
  /// released sheet to the physical spring without re-curving it.
  double _progress(AnimationController controller) {
    final style = widget.animationStyle!;
    final raw = controller.value;
    if (_dragging) return raw;
    final enter = style.curve ?? Curves.linear;
    final exit = style.reverseCurve ?? enter;
    // After release the controller itself is the shared physical spring, so
    // its position is already the visual progress (no second curve on top).
    if (_dragOrigin != null && controller.isAnimating) return raw;
    return controller.status == AnimationStatus.reverse
        ? exit.transform(raw.clamp(0.0, 1.0))
        : enter.transform(raw.clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.animationStyle == null) return super.build(context);
    final child = BottomSheet_(
      animationController: widget.animationController,
      enableDrag: widget.enableDrag,
      onDragStart: handleDragStart,
      onDragEnd: handleDragEnd,
      onClosing: widget.onClosing!,
      builder: widget.builder,
      constraints: widget.constraints,
      dragHeight: widget.dragHeight,
    );
    return AnimatedBuilder(
      animation: widget.animationController,
      builder: (context, child) {
        // Disabled drag does not mean a different transition: every in-place
        // sheet rides the same rise/retract curve. Only the stock path (no
        // style supplied) keeps Material's raw opacity fallback.
        // Keep the open spring's small overshoot: every other popup family
        // lets the shared 24 % underdamped spring settle past its target by a
        // couple of percent before coming back. Only the close spring's tiny
        // past-zero tail is floored, since a negative heightFactor is invalid.
        final progress = _progress(widget.animationController);
        final heightFactor = progress < 0.0 ? 0.0 : progress;
        final content = GlassEffect.isActive
            ? GlassMaterializeTransition(
                animation: _motionProgress,
                scaleFrom: 1.0,
                contentSigma: 6.0,
                child: child!,
              )
            : child!;
        return Align(
          alignment: AlignmentDirectional.topStart,
          heightFactor: heightFactor,
          child: content,
        );
      },
      child: child,
    );
  }
}

/// Lets [GlassMaterializeTransition] listen to the sheet controller while
/// reading the same drag-aware progress as its slide.
class _SheetMotionProgress extends Animation<double>
    with AnimationWithParentMixin<double> {
  _SheetMotionProgress(this.parent, this._read);

  @override
  final AnimationController parent;
  final double Function() _read;

  @override
  double get value => _read();
}

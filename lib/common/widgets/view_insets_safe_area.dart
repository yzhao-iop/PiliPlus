import 'package:material_ui/material_ui.dart';

/// Pads [child] by the live keyboard inset, except while the enclosing route
/// is running a push or pop transition.
///
/// Text fields that autofocus on a pushed page make the keyboard rise while
/// the page transition is still sliding in, and dismissing the page hides the
/// keyboard while it slides out. Applying those frame-by-frame inset changes
/// resizes the page's scroll view on every transition frame, which relayouts
/// and re-records all of its content (the search page's history chip wall, for
/// one) and forces extra glass passes during the very frames the transition
/// already budgets for compositing. The inset is held at its transition-start
/// value instead and caught up once the route settles; content stays clipped
/// or covered by the keyboard the same way, without the per-frame relayout.
class ViewInsetsSafeArea extends StatefulWidget {
  const ViewInsetsSafeArea({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  State<ViewInsetsSafeArea> createState() => _ViewInsetsSafeAreaState();
}

class _ViewInsetsSafeAreaState extends State<ViewInsetsSafeArea> {
  ModalRoute<dynamic>? _route;
  Animation<double>? _primaryAnimation;
  Animation<double>? _secondaryAnimation;
  double _inset = 0.0;
  bool _hasInset = false;

  bool get _isTransitioning =>
      (_primaryAnimation?.isAnimating ?? false) ||
      (_secondaryAnimation?.isAnimating ?? false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      _primaryAnimation?.removeStatusListener(_onAnimationStatus);
      _secondaryAnimation?.removeStatusListener(_onAnimationStatus);
      _route = route;
      _primaryAnimation = route?.animation;
      _secondaryAnimation = route?.secondaryAnimation;
      _primaryAnimation?.addStatusListener(_onAnimationStatus);
      _secondaryAnimation?.addStatusListener(_onAnimationStatus);
    }
    final live = MediaQuery.viewInsetsOf(context).bottom;
    if (!_hasInset) {
      _inset = live;
      _hasInset = true;
    } else if (!_isTransitioning && live != _inset) {
      _inset = live;
    }
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (!mounted) return;
    if (_isTransitioning) return;
    final live = MediaQuery.viewInsetsOf(context).bottom;
    if (live != _inset) {
      setState(() => _inset = live);
    }
  }

  @override
  void dispose() {
    _primaryAnimation?.removeStatusListener(_onAnimationStatus);
    _secondaryAnimation?.removeStatusListener(_onAnimationStatus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: .only(bottom: _inset),
      child: widget.child,
    );
  }
}

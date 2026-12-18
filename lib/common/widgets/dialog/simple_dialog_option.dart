import 'package:PiliPlus/common/widgets/glass_option_row.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

final EdgeInsets _padding = PlatformUtils.isMobile
    ? const .symmetric(horizontal: 16, vertical: 14)
    : const .symmetric(horizontal: 16, vertical: 10);

/// A choice of a `SimpleDialog`.
///
/// While the glass effect is on, every option draws the shared glass row
/// instead of the Material ink row, so the choices of a `GlassSimpleDialog`
/// keep one set of metrics no matter which page opened them. The label is
/// re-rendered at the row's 14sp; a style that carries a colour or weight
/// (e.g. a destructive red) is preserved. Turning the effect off restores the
/// untouched Material row.
class DialogOption extends StatelessWidget {
  const DialogOption({
    super.key,
    this.onPressed,
    this.child,
  });

  final VoidCallback? onPressed;

  final Widget? child;

  /// Rewrites a plain-text label to the glass row's 14sp.
  Widget _glassChild(Widget? child) {
    if (child is Text && child.textSpan == null) {
      return Text(
        child.data ?? '',
        textAlign: child.textAlign,
        maxLines: child.maxLines,
        overflow: child.overflow,
        style: (child.style ?? const TextStyle()).copyWith(
          fontSize: GlassOverlayMetrics.titleSize,
        ),
      );
    }
    return DefaultTextStyle.merge(
      style: const TextStyle(fontSize: GlassOverlayMetrics.titleSize),
      child: child ?? const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.activeRevision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          return InkWell(
            onTap: onPressed,
            child: Padding(
              padding: _padding,
              child: child,
            ),
          );
        }
        return GlassOptionRow(
          onPressed: onPressed,
          child: _glassChild(child),
        );
      },
    );
  }
}

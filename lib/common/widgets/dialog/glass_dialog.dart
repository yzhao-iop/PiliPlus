import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:material_ui/material_ui.dart';

/// A [Dialog] whose surface is liquid glass when the effect is on, and a
/// regular Material dialog otherwise.
class GlassDialog extends StatelessWidget {
  const GlassDialog({
    super.key,
    required this.child,
    this.borderRadius = 28,
    this.insetPadding = const EdgeInsets.symmetric(
      horizontal: 40,
      vertical: 24,
    ),
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry insetPadding;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        final content = ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 280),
          child: child,
        );
        if (!GlassEffect.isActive) {
          return Dialog(
            insetPadding: insetPadding,
            child: content,
          );
        }
        return Dialog(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          insetPadding: insetPadding,
          child: GlassSurface(
            borderRadius: borderRadius,
            child: Material(
              type: MaterialType.transparency,
              child: content,
            ),
          ),
        );
      },
    );
  }
}

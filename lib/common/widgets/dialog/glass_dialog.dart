import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:material_ui/material_ui.dart';

/// 带玻璃背景的对话框容器.
///
/// [child] 需为背景透明、`insetPadding` 为零的 [AlertDialog] / [SimpleDialog],
/// 玻璃层会按内容自适应大小.
class GlassDialog extends StatelessWidget {
  const GlassDialog({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(28)),
  });

  final Widget child;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      child: GlassSurface(
        borderRadius: borderRadius,
        tint: ColorScheme.of(context).surface.withValues(alpha: 0.6),
        // 内层对话框会撑满可用高度, 需按内在尺寸收缩到内容大小.
        child: IntrinsicWidth(child: IntrinsicHeight(child: child)),
      ),
    );
  }
}

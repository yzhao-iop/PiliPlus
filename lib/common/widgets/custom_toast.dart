import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

class CustomToast extends StatelessWidget {
  const CustomToast(this.msg, {super.key});

  final String msg;

  static double toastOpacity = Pref.defaultToastOp;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    const padding = EdgeInsets.symmetric(horizontal: 17, vertical: 10);
    return Container(
      margin: .only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 30,
      ),
      child: GlassSurface(
        borderRadius: 20,
        settings: glassOverlaySettings(context),
        padding: padding,
        fallback: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer.withValues(
              alpha: toastOpacity,
            ),
            borderRadius: const .all(.circular(20)),
          ),
          child: Text(
            msg,
            style: TextStyle(
              fontSize: 13,
              color: colorScheme.onPrimaryContainer,
            ),
          ),
        ),
        child: Text(
          msg,
          style: TextStyle(
            fontSize: 13,
            color: colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class LoadingWidget extends StatelessWidget {
  const LoadingWidget(this.msg, {super.key});

  ///loading msg
  final String msg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurfaceVariant = theme.colorScheme.onSurfaceVariant;
    final content = Column(
      spacing: 20,
      mainAxisSize: .min,
      children: [
        //loading animation
        CircularProgressIndicator(
          strokeWidth: 3,
          valueColor: AlwaysStoppedAnimation(onSurfaceVariant),
        ),
        //msg
        Text(msg, style: TextStyle(color: onSurfaceVariant)),
      ],
    );
    const padding = EdgeInsets.symmetric(horizontal: 30, vertical: 20);
    return GlassSurface(
      borderRadius: GlassRadii.card,
      settings: glassOverlaySettings(context),
      padding: padding,
      fallback: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: theme.dialogTheme.backgroundColor,
          borderRadius: const .all(.circular(GlassRadii.card)),
        ),
        child: content,
      ),
      child: content,
    );
  }
}

class NotifyWarning extends StatelessWidget {
  const NotifyWarning(this.msg, {super.key});

  final String msg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurfaceVariant = theme.colorScheme.onSurfaceVariant;
    final content = Column(
      spacing: 5,
      mainAxisSize: .min,
      children: [
        Icon(
          Icons.warning_amber_rounded,
          size: 22,
          color: onSurfaceVariant,
        ),
        Text(msg, style: TextStyle(color: onSurfaceVariant)),
      ],
    );
    const padding = EdgeInsets.symmetric(horizontal: 20, vertical: 10);
    return GlassSurface(
      borderRadius: GlassRadii.chip,
      settings: glassOverlaySettings(context),
      padding: padding,
      fallback: Container(
        decoration: BoxDecoration(
          borderRadius: const .all(.circular(GlassRadii.chip)),
          color: theme.dialogTheme.backgroundColor,
        ),
        padding: padding,
        child: content,
      ),
      child: content,
    );
  }
}

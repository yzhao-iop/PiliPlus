import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The app's single switch control.
///
/// With the glass effect on this renders the reference package's lifted
/// [GlassSwitch] lens (iOS 26/27 proportions, spring jump, haptics); with it
/// off it falls back to the Material [Switch]. Every switch in the app goes
/// through this class so the whole app follows the setting at once.
///
/// The glass track is 63x28 (the native iOS 26/27 `UISwitch` size), so callers
/// should not scale it: wrapping it in a [Transform] would sample the lifted
/// lens at the wrong scale.
class GlassToggleSwitch extends StatelessWidget {
  const GlassToggleSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    this.activeColor,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  /// Track colour when on; defaults to the theme's primary colour so the
  /// switch follows the app's accent instead of iOS green.
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          return Switch(value: value, onChanged: onChanged);
        }
        return GlassSwitch(
          value: value,
          onChanged: onChanged,
          activeColor: activeColor ?? Theme.of(context).colorScheme.primary,
          semanticLabel: semanticLabel,
          useOwnLayer: true,
          quality: GlassQuality.standard,
        );
      },
    );
  }
}

import 'package:PiliPlus/common/widgets/glass_popover_trigger.dart';
import 'package:PiliPlus/grpc/bilibili/app/im/v1.pbenum.dart'
    show IMSettingType;
import 'package:PiliPlus/pages/whisper_settings/dialog.dart';
import 'package:material_ui/material_ui.dart';

/// The settings action in a message feed's app bar, with the IM settings card
/// anchored to it.
///
/// 回复我的, @我的 and 收到的赞 each host a slice of the IM settings, so their
/// gear grows the card out of itself instead of fading a dialog in over the
/// feed; with the glass effect off the gear opens the same settings as a
/// dialog.
class MsgFeedSettingsButton extends StatelessWidget {
  const MsgFeedSettingsButton({super.key, required this.imSettingType});

  /// The settings group the card opens on, such as 回复我的's own.
  final IMSettingType imSettingType;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(
      context,
    ).colorScheme.onSurfaceVariant.withValues(alpha: 0.8);
    return GlassPopoverTrigger(
      onPressed: () =>
          showWhisperSettingsDialog(context, imSettingType: imSettingType),
      builder: (context, toggle) => IconButton(
        onPressed: toggle,
        icon: Icon(size: 20, Icons.settings, color: color),
      ),
      contentBuilder: (context, close) => WhisperSettingsPopover(
        close: close,
        imSettingType: imSettingType,
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/glass_popup_menu.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/grpc/bilibili/app/im/v1.pb.dart'
    show IMSettingType, ThreeDotItem;
import 'package:PiliPlus/pages/common/common_whisper_controller.dart';
import 'package:PiliPlus/pages/whisper_settings/dialog.dart';
import 'package:PiliPlus/utils/extension/three_dot_ext.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The three-dot menu of a message list, with the IM settings card anchored
/// to it.
///
/// The card is hosted here rather than opened from the menu item so it morphs
/// out of the button itself: the menu closes and 设置 unfolds from the same
/// spot instead of fading in over the middle of the list. Both message lists
/// use this, so 设置 behaves the same wherever it appears.
class WhisperThreeDotMenu extends StatefulWidget {
  const WhisperThreeDotMenu({
    super.key,
    required this.controller,
    required this.items,
  });

  /// The page's controller, which the 设置 item asks for the card.
  final CommonWhisperController controller;

  final List<ThreeDotItem> items;

  @override
  State<WhisperThreeDotMenu> createState() => _WhisperThreeDotMenuState();
}

class _WhisperThreeDotMenuState extends State<WhisperThreeDotMenu>
    implements PopEntry<Object> {
  final _popover = GlassPopoverController();
  ModalRoute<dynamic>? _route;

  @override
  late final ValueNotifier<bool> canPopNotifier = ValueNotifier<bool>(true);

  @override
  void initState() {
    super.initState();
    // 设置 in the menu hands off to the card hosted here, so it grows out of
    // the button the menu was opened from instead of fading in.
    widget.controller.onOpenSettings = _openSettings;
    // Turning the effect off drops the card without a close callback, so the
    // guard is released here or it would keep swallowing back taps.
    GlassEffect.activeRevision.addListener(_onGlassChanged);
  }

  @override
  void didUpdateWidget(WhisperThreeDotMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.controller, oldWidget.controller)) {
      oldWidget.controller.onOpenSettings = null;
      widget.controller.onOpenSettings = _openSettings;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      _route?.unregisterPopEntry(this);
      _route = route?..registerPopEntry(this);
    }
  }

  void _onGlassChanged() {
    if (!GlassEffect.isActive && !canPopNotifier.value) {
      canPopNotifier.value = true;
    }
  }

  @override
  void onPopInvoked(bool didPop) {
    if (!didPop) _popover.close();
  }

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (!didPop) _popover.close();
  }

  @override
  void dispose() {
    GlassEffect.activeRevision.removeListener(_onGlassChanged);
    _route?.unregisterPopEntry(this);
    canPopNotifier.dispose();
    widget.controller.onOpenSettings = null;
    super.dispose();
  }

  void _openSettings() {
    if (GlassEffect.isActive) {
      _popover.open();
    } else {
      showWhisperSettingsDialog(
        context,
        imSettingType: IMSettingType.SETTING_TYPE_NEED_ALL,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final menu = GlassPopupMenuButton(
      itemBuilder: (context) {
        return widget.items
            .map(
              (e) => PopupMenuItem(
                onTap: () => e.type.action(
                  context: context,
                  controller: widget.controller,
                  item: e,
                ),
                child: Row(
                  children: [
                    e.type.icon,
                    Text('  ${e.title}'),
                  ],
                ),
              ),
            )
            .toList();
      },
    );
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.activeRevision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          return menu;
        }
        return GlassOpticsBuilder(
          builder: (context) => GlassPopover(
            controller: _popover,
            triggerBuilder: (context, _) => menu,
            contentBuilder: (context, close) =>
                WhisperSettingsPopover(close: close),
            popoverWidth: math.min(
              GlassOverlayMetrics.popoverWidth,
              MediaQuery.sizeOf(context).width - 24,
            ),
            popoverBorderRadius: GlassRadii.platter,
            settings: glassOverlaySettings(context),
            quality: GlassEffect.quality,
            morphSpeed: MorphSpeed.fast,
            blurRampDuration: Duration.zero,
            onOpen: () {
              if (mounted) canPopNotifier.value = false;
            },
            onClose: () {
              if (mounted) canPopNotifier.value = true;
            },
          ),
        );
      },
    );
  }
}

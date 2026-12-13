import 'dart:math';

import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_switch.dart';
import 'package:PiliPlus/grpc/bilibili/app/im/v1.pb.dart'
    show SelectItem, Setting, SettingSwitch;
import 'package:material_ui/material_ui.dart';

class ImSettingsItem extends StatelessWidget {
  const ImSettingsItem({
    super.key,
    required this.item,
    required this.onSet,
    required this.onRedirect,
    this.glass = false,
  });

  final Setting item;
  final Future<bool> Function() onSet;
  final ValueChanged<BuildContext> onRedirect;

  /// Draws the rows with [SettingOverlayRow] metrics for the glass dialog,
  /// instead of the dense [ListTile] the Material dialog uses.
  final bool glass;

  @override
  Widget build(BuildContext context) {
    void rebuild() {
      if (context.mounted) {
        (context as Element).markNeedsBuild();
      }
    }

    const titleStyle = TextStyle(fontSize: 14);
    final colorScheme = ColorScheme.of(context);
    final outline = colorScheme.outline;
    final subtitleStyle = TextStyle(fontSize: 13, color: outline);

    Widget row({
      required String title,
      String? subtitle,
      Widget? trailing,
      bool selected = false,
      required VoidCallback onTap,
    }) {
      if (glass) {
        return SettingOverlayRow(
          title: title,
          // Wrapped rather than ellipsised: the IM server's descriptions run
          // past one line of the popover and the Material row wraps them too.
          subtitleWidget: subtitle == null ? null : Text(subtitle),
          trailing: trailing,
          selected: selected,
          onTap: onTap,
        );
      }
      return ListTile(
        dense: true,
        onTap: onTap,
        title: Text(title, style: titleStyle),
        subtitle: subtitle == null
            ? null
            : Text(subtitle, style: subtitleStyle),
        trailing: trailing,
      );
    }

    Widget valueText(String text) => Text(
      text,
      style: glass
          ? TextStyle(fontSize: 12, color: outline)
          : TextStyle(fontSize: 13, color: outline),
    );

    if (item.hasSwitch_1()) {
      Future<void> onChanged() async {
        item.switch_1.switchOn = !item.switch_1.switchOn;
        rebuild();
        if (!await onSet()) {
          item.switch_1.switchOn = !item.switch_1.switchOn;
          rebuild();
        }
      }

      return row(
        title: item.switch_1.title,
        subtitle: item.switch_1.hasSubtitle() ? item.switch_1.subtitle : null,
        trailing: GlassToggleSwitch(
          value: item.switch_1.switchOn,
          onChanged: (value) => onChanged(),
        ),
        onTap: onChanged,
      );
    }

    if (item.hasRedirect()) {
      SelectItem? selected;
      SettingSwitch? sw1tch;
      if (item.redirect.settingPage.subSettings.isNotEmpty) {
        for (final subItem in item.redirect.settingPage.subSettings.values) {
          if (subItem.hasSelect()) {
            for (final i in subItem.select.item) {
              if (i.selected) {
                selected = i;
                break;
              }
            }
          } else if (subItem.hasSwitch_1()) {
            if (subItem.switch_1.switchOn) {
              sw1tch = subItem.switch_1;
              break;
            }
          }
        }
      }
      return row(
        title: item.redirect.title,
        subtitle: item.redirect.hasSubtitle()
            ? item.redirect.subtitle
            : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected != null)
              valueText(selected.text)
            else if (sw1tch != null)
              valueText(sw1tch.title)
            else if (item.redirect.hasSelectedSummary())
              valueText(item.redirect.selectedSummary),
            Icon(
              color: outline,
              size: glass ? 18 : null,
              Icons.keyboard_arrow_right,
            ),
          ],
        ),
        onTap: () => onRedirect(context),
      );
    }

    if (item.hasSelect()) {
      String? selected;
      late final divider = Divider(
        height: 1,
        indent: 16,
        color: outline.withValues(alpha: 0.1),
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: List.generate(
          glass
              ? item.select.item.length
              : max(0, item.select.item.length * 2 - 1),
          (index) {
            if (!glass && index.isOdd) {
              return divider;
            }
            final e = item.select.item[glass ? index : index ~/ 2];
            if (e.selected) {
              selected ??= e.text;
            }
            return row(
              title: e.text,
              selected: e.selected,
              trailing: glass
                  ? null
                  : e.selected
                  ? Icon(size: 20, Icons.check, color: colorScheme.primary)
                  : null,
              onTap: () async {
                if (!e.selected) {
                  for (final i in item.select.item) {
                    i.selected = false;
                  }
                  e.selected = true;
                  rebuild();

                  if (await onSet()) {
                    selected = e.text;
                  } else {
                    for (final i in item.select.item) {
                      i.selected = i.text == selected;
                    }
                    rebuild();
                  }
                }
              },
            );
          },
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

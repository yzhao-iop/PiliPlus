import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/models/common/enum_with_label.dart';
import 'package:PiliPlus/pages/setting/widgets/normal_item.dart';
import 'package:PiliPlus/pages/setting/widgets/popup_item.dart';
import 'package:PiliPlus/pages/setting/widgets/switch_item.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide PopupMenuItemSelected;

@immutable
sealed class SettingsModel {
  final String? subtitle;
  final Widget? leading;
  final EdgeInsetsGeometry? contentPadding;
  final TextStyle? titleStyle;

  String? get title;
  Widget get widget;
  String get effectiveTitle;
  String? get effectiveSubtitle;

  const SettingsModel({
    this.subtitle,
    this.leading,
    this.contentPadding,
    this.titleStyle,
  });
}

class SplitModel extends SettingsModel {
  const SplitModel({
    super.contentPadding,
    super.titleStyle,
    required this.normalModel,
    required this.switchModel,
  });

  @override
  String? get effectiveSubtitle => normalModel.effectiveSubtitle;

  @override
  String get effectiveTitle => normalModel.effectiveTitle;

  @override
  String? get title => normalModel.title;

  final NormalModel normalModel;

  final SwitchModel switchModel;

  @override
  Widget get widget => SetSwitchItem(
    title: effectiveTitle,
    subtitle: effectiveSubtitle,
    setKey: switchModel.setKey,
    defaultVal: switchModel.defaultVal,
    onChanged: switchModel.onChanged,
    needReboot: switchModel.needReboot,
    leading: normalModel.leading,
    onTap: switchModel.onTap,
    contentPadding: contentPadding,
    titleStyle: titleStyle,
    isSplit: true,
  );
}

class PopupModel<T extends EnumWithLabel> extends SettingsModel {
  const PopupModel({
    required this.title,
    super.leading,
    super.contentPadding,
    super.titleStyle,
    required this.value,
    required this.items,
    required this.onSelected,
  });

  @override
  String? get effectiveSubtitle => null;

  @override
  String get effectiveTitle => title;

  @override
  final String title;

  final ValueGetter<T> value;
  final Iterable<T> items;
  final PopupMenuItemSelected<T> onSelected;

  @override
  Widget get widget => PopupListTile<T>(
    safeArea: false,
    leading: leading,
    title: Text(title),
    value: () {
      final v = value();
      return (v, v.label);
    },
    itemBuilder: (_) => enumItemBuilder(items),
    onSelected: onSelected,
  );
}

/// A row that picks one value out of a plain list.
///
/// [PopupModel] only takes [EnumWithLabel] values, so a setting whose values
/// are raw ints, strings or enums without a label is described here instead.
/// It goes through the same [PopupListTile] the 动态展示 row uses, so every
/// single-choice setting morphs out of its row with one widget, one speed and
/// one size.
class SelectModel<T> extends SettingsModel {
  const SelectModel({
    required this.title,
    super.subtitle,
    super.leading,
    super.contentPadding,
    super.titleStyle,
    this.getSubtitle,
    this.descOf,
    required this.value,
    required this.values,
    required this.onSelected,
  });

  @override
  String? get effectiveSubtitle => subtitle ?? getSubtitle?.call();

  @override
  String get effectiveTitle => title;

  @override
  final String title;

  final ValueGetter<String>? getSubtitle;

  /// Replaces the text under the title. Defaults to the label of the current
  /// value, which is what a row that stores the label itself shows.
  final String Function(T value)? descOf;

  final ValueGetter<T> value;
  final List<(T, String)> values;

  /// Runs with the row's own context, so an entry that needs a follow-up
  /// dialog (a "自定义" value) can open one.
  final void Function(BuildContext context, T value, VoidCallback setState)
  onSelected;

  String _labelOf(T value) {
    for (final entry in values) {
      if (entry.$1 == value) {
        return entry.$2;
      }
    }
    return '';
  }

  @override
  Widget get widget => Builder(
    builder: (context) => PopupListTile<T>(
      safeArea: false,
      leading: leading,
      title: Text(title),
      value: () {
        final v = value();
        return (v, descOf?.call(v) ?? _labelOf(v));
      },
      itemBuilder: (_) => [
        for (final entry in values)
          PopupMenuItem<T>(value: entry.$1, child: Text(entry.$2)),
      ],
      onSelected: (selected, setState) =>
          onSelected(context, selected, setState),
    ),
  );
}

class NormalModel extends SettingsModel {
  @override
  final String? title;
  final ValueGetter<String>? getTitle;
  final ValueGetter<String>? getSubtitle;
  final Widget Function(ThemeData theme)? getTrailing;
  final void Function(BuildContext context, VoidCallback setState)? onTap;

  /// With the glass effect on, the row expands this into a glass popover
  /// instead of opening a dialog through [onTap]; [close] dismisses it and
  /// [setState] refreshes the row.
  final Widget Function(
    BuildContext context,
    VoidCallback close,
    VoidCallback setState,
  )?
  popoverBuilder;

  /// Runs whenever the popover closes, however it was dismissed, so a control
  /// that previews live can undo the preview when the user walks away.
  final VoidCallback? popoverOnClose;

  const NormalModel({
    super.subtitle,
    super.leading,
    super.contentPadding,
    super.titleStyle,
    this.title,
    this.getTitle,
    this.getSubtitle,
    this.getTrailing,
    this.onTap,
    this.popoverBuilder,
    this.popoverOnClose,
  }) : assert(title != null || getTitle != null);

  const NormalModel.split({
    super.subtitle,
    super.leading,
    super.contentPadding,
    super.titleStyle,
    this.title,
    this.getTitle,
    this.getSubtitle,
    this.getTrailing,
  }) : onTap = null,
       popoverBuilder = null,
       popoverOnClose = null,
       assert(title != null || getTitle != null);

  @override
  String get effectiveTitle => title ?? getTitle!();
  @override
  String? get effectiveSubtitle => subtitle ?? getSubtitle?.call();

  @override
  Widget get widget => NormalItem(
    title: title,
    getTitle: getTitle,
    subtitle: subtitle,
    getSubtitle: getSubtitle,
    leading: leading,
    getTrailing: getTrailing,
    onTap: onTap,
    popoverBuilder: popoverBuilder,
    popoverOnClose: popoverOnClose,
    contentPadding: contentPadding,
    titleStyle: titleStyle,
  );
}

class SwitchModel extends SettingsModel {
  @override
  final String? title;
  final String setKey;
  final bool defaultVal;
  final ValueChanged<bool>? onChanged;
  final bool needReboot;
  final void Function(BuildContext context)? onTap;

  const SwitchModel({
    super.subtitle,
    super.leading,
    super.contentPadding,
    super.titleStyle,
    required String this.title,
    required this.setKey,
    this.defaultVal = false,
    this.onChanged,
    this.needReboot = false,
    this.onTap,
  });

  const SwitchModel.split({
    required this.setKey,
    this.defaultVal = false,
    this.needReboot = false,
    this.onChanged,
    this.onTap,
  }) : title = null;

  @override
  String get effectiveTitle => title!;
  @override
  String? get effectiveSubtitle => subtitle;

  @override
  Widget get widget => SetSwitchItem(
    title: title!,
    subtitle: subtitle,
    setKey: setKey,
    defaultVal: defaultVal,
    onChanged: onChanged,
    needReboot: needReboot,
    leading: leading,
    onTap: onTap,
    contentPadding: contentPadding,
    titleStyle: titleStyle,
  );
}

SettingsModel getBanWordModel({
  required String title,
  required String key,
  required ValueChanged<RegExp> onChanged,
  String? banScope,
}) {
  String banWord = GStorage.setting.get(key, defaultValue: '');
  return NormalModel(
    leading: const Icon(Icons.filter_alt_outlined),
    title: title,
    getSubtitle: () {
      final subtitle = banWord.isEmpty ? "点击添加" : banWord;
      if (banScope != null) {
        return '作用域: $banScope\n$subtitle';
      }
      return subtitle;
    },
    onTap: (context, setState) {
      String editValue = banWord;
      showDialog(
        context: context,
        builder: (context) => GlassAlertDialog(
          constraints: Style.dialogFixedConstraints,
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('使用|隔开，如：尝试|测试'),
              TextFormField(
                autofocus: true,
                initialValue: editValue,
                textInputAction: TextInputAction.newline,
                minLines: 1,
                maxLines: 4,
                onChanged: (value) => editValue = value,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                '取消',
                style: TextStyle(color: ColorScheme.of(context).outline),
              ),
            ),
            TextButton(
              child: const Text('保存'),
              onPressed: () {
                Get.back();
                banWord = editValue;
                setState();
                onChanged(RegExp(banWord, caseSensitive: false));
                SmartDialog.showToast('已保存');
                GStorage.setting.put(key, banWord);
              },
            ),
          ],
        ),
      );
    },
  );
}

SettingsModel getVideoFilterSelectModel({
  required String title,
  String? subtitle,
  String? suffix,
  required String key,
  required List<int> values,
  int defaultValue = 0,
  bool isFilter = true,
  String? filterScope,
  ValueChanged<int>? onChanged,
}) {
  assert(!isFilter || onChanged != null);
  int current() => GStorage.setting.get(key, defaultValue: defaultValue);

  String descOf(int value) {
    if (isFilter) {
      final line = '过滤掉$title小于「$value${suffix ?? ""}」的视频';
      return filterScope == null ? line : '作用域: $filterScope\n$line';
    }
    return '当前$title:「$value${suffix ?? ""}」';
  }

  return SelectModel<int>(
    title: '$title${isFilter ? '过滤' : ''}',
    leading: const Icon(Icons.timelapse_outlined),
    subtitle: subtitle,
    getSubtitle: subtitle == null ? () => descOf(current()) : null,
    descOf: descOf,
    value: current,
    values: [
      for (final value in {...values, current()}.toList()..sort())
        (value, suffix == null ? value.toString() : '$value $suffix'),
      (-1, '自定义'),
    ],
    onSelected: (context, result, setState) async {
      if (result == -1) {
        if (!context.mounted) {
          return;
        }
        var valueStr = '';
        await showDialog(
          context: context,
          builder: (context) => GlassAlertDialog(
            title: Text('自定义$title'),
            content: TextField(
              autofocus: true,
              onChanged: (value) => valueStr = value,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(suffixText: suffix),
            ),
            actions: [
              TextButton(
                onPressed: Get.back,
                child: Text(
                  '取消',
                  style: TextStyle(color: ColorScheme.of(context).outline),
                ),
              ),
              TextButton(
                onPressed: () {
                  try {
                    result = int.parse(valueStr);
                    Get.back();
                  } catch (e) {
                    SmartDialog.showToast(e.toString());
                  }
                },
                child: const Text('确定'),
              ),
            ],
          ),
        );
        if (result == -1) {
          return;
        }
      }
      setState();
      onChanged?.call(result);
      GStorage.setting.put(key, result);
    },
  );
}

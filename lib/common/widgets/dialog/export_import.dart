import 'dart:async' show FutureOr;
import 'dart:convert' show utf8, jsonDecode;
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliPlus/common/widgets/glass_context_menu.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/config_archive.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show Clipboard;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/base16/github.dart';
import 'package:re_highlight/styles/github-dark.dart';

void exportToClipBoard({
  required ValueGetter<String> onExport,
}) {
  Utils.copyText(onExport());
}

void exportToLocalFile({
  required ValueGetter<String> onExport,
  required ValueGetter<String> localFileName,
}) {
  final res = utf8.encode(onExport());
  StorageUtils.saveBytes2File(
    name:
        'piliplus_${localFileName()}_'
        '${DateFormatUtils.only0_9.format(DateTime.now())}.json',
    bytes: res,
  );
}

Future<void> importFromClipBoard<T>(
  BuildContext context, {
  required String title,
  required ValueGetter<String> onExport,
  required FutureOr<void> Function(T json) onImport,
  bool showConfirmDialog = true,
}) async {
  final data = await Clipboard.getData('text/plain');
  if (data?.text case final text? when (text.isNotEmpty)) {
    if (!context.mounted) return;
    final T json;
    final String formatText;
    try {
      json = jsonDecode(text);
      formatText = Utils.jsonEncoder.convert(json);
    } catch (e) {
      SmartDialog.showToast('解析json失败：$e');
      return;
    }
    bool? executeImport;
    if (showConfirmDialog) {
      final highlight = Highlight()..registerLanguage('json', langJson);
      final result = highlight.highlight(
        code: formatText,
        language: 'json',
      );
      late TextSpanRenderer renderer;
      bool? isDarkMode;
      executeImport = await showGlassDialog<bool>(
        context: context,
        builder: (context) {
          final colorScheme = ColorScheme.of(context);
          final isDark = colorScheme.isDark;
          if (isDark != isDarkMode) {
            isDarkMode = isDark;
            renderer = TextSpanRenderer(
              null,
              isDark ? githubDarkTheme : githubTheme,
            );
            result.render(renderer);
          }
          return GlassAlertDialog(
            title: Text('是否导入如下$title？'),
            content: SingleChildScrollView(
              child: Text.rich(renderer.span!),
            ),
            actions: [
              TextButton(
                onPressed: Get.back,
                child: Text('取消', style: TextStyle(color: colorScheme.outline)),
              ),
              TextButton(
                onPressed: () => Get.back(result: true),
                child: const Text('确定'),
              ),
            ],
          );
        },
      );
    } else {
      executeImport = true;
    }
    if (executeImport ?? false) {
      try {
        await onImport(json);
        SmartDialog.showToast('导入成功');
      } catch (e) {
        SmartDialog.showToast('导入失败：$e');
      }
    }
  } else {
    SmartDialog.showToast('剪贴板无数据');
    return;
  }
}

Future<void> importFromLocalFile<T>({
  required FutureOr<void> Function(T json) onImport,
}) async {
  final result = await FilePicker.pickFile(
    type: .custom,
    allowedExtensions: const ['json', 'txt'],
  );
  if (result != null) {
    final data = await result.xFile.readAsString();
    final T json;
    try {
      json = jsonDecode(data);
    } catch (e) {
      SmartDialog.showToast('解析json失败：$e');
      return;
    }
    try {
      await onImport(json);
      SmartDialog.showToast('导入成功');
    } catch (e) {
      SmartDialog.showToast('导入失败：$e');
    }
  }
}

void importFromInput<T>(
  BuildContext context, {
  required String title,
  required FutureOr<void> Function(T json) onImport,
}) {
  final key = GlobalKey<FormFieldState<String>>();
  late T json;
  String? forceErrorText;

  showGlassDialog(
    context: context,
    builder: (context) => GlassAdaptive(
      material: (context) => GlassAlertDialog(
        title: Text('输入$title'),
        constraints: Style.dialogFixedConstraints,
        content: TextFormField(
          key: key,
          minLines: 4,
          maxLines: 12,
          autofocus: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            errorMaxLines: 3,
          ),
          validator: (value) {
            if (forceErrorText != null) return forceErrorText;
            try {
              json = jsonDecode(value!) as T;
              return null;
            } catch (e) {
              return '解析json失败：$e';
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              '取消',
              style: TextStyle(
                color: ColorScheme.of(context).outline,
              ),
            ),
          ),
          TextButton(
            onPressed: () async {
              if (key.currentState?.validate() == true) {
                try {
                  await onImport(json);
                  Get.back();
                  SmartDialog.showToast('导入成功');
                  return;
                } catch (e) {
                  forceErrorText = '导入失败：$e';
                }
                key.currentState?.validate();
                forceErrorText = null;
              }
            },
            child: const Text('确定'),
          ),
        ],
      ),
      glass: (context) {
        String? glassError;
        var glassValue = '';
        return StatefulBuilder(
          builder: (context, setState) {
            void submit() async {
              final T parsed;
              try {
                parsed = jsonDecode(glassValue) as T;
              } catch (e) {
                setState(() => glassError = '解析json失败：$e');
                return;
              }
              try {
                await onImport(parsed);
              } catch (e) {
                setState(() => glassError = '导入失败：$e');
                return;
              }
              if (context.mounted) {
                Navigator.of(context).pop();
                SmartDialog.showToast('导入成功');
              }
            }

            return GlassAlertDialog(
              constraints: const BoxConstraints.tightFor(
                width: GlassOverlayMetrics.popoverWidth,
              ),
              contentPadding: EdgeInsets.zero,
              content: GlassDialogBody(
                title: '输入$title',
                onCancel: () => Navigator.of(context).pop(),
                onConfirm: submit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GlassTextField(
                        hintText: '粘贴 JSON',
                        minLines: 4,
                        maxLines: 12,
                        autofocus: true,
                        onChanged: (value) => glassValue = value,
                      ),
                      if (glassError case final error?) ...[
                        const SizedBox(height: 6),
                        Text(
                          error,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

Future<void> _exportAllDataToArchive() async {
  final name =
      'piliplus_data_'
      '${DateFormatUtils.only0_9.format(DateTime.now())}.zip';
  if (PlatformUtils.isDesktop) {
    final path = await FilePicker.saveFile(
      fileName: name,
      bytes: Uint8List(0),
    );
    if (path == null) {
      SmartDialog.showToast("取消保存");
      return;
    }
    try {
      final out = OutputFileStream(path.toFilePath());
      ConfigArchive.export(out);
      await out.close();
    } catch (e) {
      SmartDialog.showToast('导出失败：$e');
      File.fromUri(path).tryDel();
      return;
    }
  } else {
    final out = OutputMemoryStream();
    try {
      ConfigArchive.export(out);
    } catch (e) {
      out.closeSync();
      SmartDialog.showToast('导出失败：$e');
      return;
    }
    final path = await FilePicker.saveFile(
      fileName: name,
      bytes: out.getBytes(),
    );
    out.closeSync();
    if (path == null) {
      SmartDialog.showToast("取消保存");
    }
  }
}

Future<void> _importAllDataFromArchive(BuildContext context) async {
  final result = await FilePicker.pickFile(
    type: .custom,
    allowedExtensions: const ['zip'],
  );
  if (result == null) return;

  final Uint8List bytes;
  try {
    bytes = await result.readAsBytes();
  } catch (e) {
    SmartDialog.showToast('导入失败：$e');
    return;
  }

  if (!context.mounted) return;

  final actions = [
    TextButton(
      onPressed: Get.back,
      child: Text(
        '取消',
        style: TextStyle(color: ColorScheme.of(context).outline),
      ),
    ),
    TextButton(
      onPressed: () => Get.back(result: true),
      child: const Text('继续'),
    ),
  ];

  final res = await showGlassDialog<bool>(
    context: context,
    builder: (context) => GlassAlertDialog(
      title: const Text('导入所有数据？'),
      content: const Text('将用压缩包内的设置、账号信息、历史评论、搜索记录、黑名单、自定义字体覆盖当前数据，此操作不可撤销。'),
      actions: actions,
    ),
  );

  if (res != true) return;

  try {
    final res = await ConfigArchive.import(
      bytes,
      onWarning: (warning) async {
        if (!context.mounted) return false;
        return await showGlassDialog<bool>(
              context: context,
              builder: (context) => GlassAlertDialog(
                title: const Text('注意'),
                content: Text(warning),
                actions: actions,
              ),
            ) ??
            false;
      },
    );
    if (res != null) {
      SmartDialog.showToast(res.isEmpty ? '导入成功' : '导入成功，但$res');
    }
  } catch (e) {
    SmartDialog.showToast('导入失败：$e');
  }
}

void showDataImportExportDialog(BuildContext context) {
  final items = <AppContextMenuItem>[
    AppContextMenuItem('导出到压缩包', onPressed: _exportAllDataToArchive),
    AppContextMenuItem(
      '从压缩包导入',
      onPressed: () => _importAllDataFromArchive(context),
    ),
  ];
  showAnchoredMenuOr(
    context: context,
    targetRect: contextMenuRectOf(context),
    items: items,
    fallback: () => showGlassDialog(
      context: context,
      builder: (context) => GlassSimpleDialog(
        clipBehavior: .hardEdge,
        title: const Text('导入/导出所有数据'),
        children: [
          for (final item in items)
            DialogOption(
              child: Text(item.label),
              onPressed: () {
                Get.back();
                item.onPressed?.call();
              },
            ),
        ],
      ),
    ),
  );
}

void showImportExportDialog<T>(
  BuildContext context, {
  required String title,
  required ValueGetter<String> onExport,
  required FutureOr<void> Function(T json) onImport,
  required ValueGetter<String> localFileName,
}) {
  final items = <AppContextMenuItem>[
    AppContextMenuItem(
      '导出至剪贴板',
      onPressed: () => exportToClipBoard(onExport: onExport),
    ),
    AppContextMenuItem(
      '导出文件至本地',
      onPressed: () =>
          exportToLocalFile(onExport: onExport, localFileName: localFileName),
    ),
    AppContextMenuItem(
      '输入',
      onPressed: () =>
          importFromInput<T>(context, title: title, onImport: onImport),
    ),
    AppContextMenuItem(
      '从剪贴板导入',
      onPressed: () => importFromClipBoard<T>(
        context,
        title: title,
        onExport: onExport,
        onImport: onImport,
      ),
    ),
    AppContextMenuItem(
      '从本地文件导入',
      onPressed: () => importFromLocalFile<T>(onImport: onImport),
    ),
  ];
  showAnchoredMenuOr(
    context: context,
    targetRect: contextMenuRectOf(context),
    items: items,
    fallback: () => showGlassDialog(
      context: context,
      builder: (context) => GlassSimpleDialog(
        clipBehavior: .hardEdge,
        title: Text('导入/导出$title'),
        children: [
          for (final item in items.take(2))
            DialogOption(
              child: Text(item.label),
              onPressed: () {
                Get.back();
                item.onPressed?.call();
              },
            ),
          GlassAdaptive(
            material: (context) => Divider(
              height: 1,
              color: ColorScheme.of(context).outline.withValues(alpha: 0.1),
            ),
            glass: (context) => const SizedBox(height: 4),
          ),
          for (final item in items.skip(2))
            DialogOption(
              child: Text(item.label),
              onPressed: () {
                Get.back();
                item.onPressed?.call();
              },
            ),
        ],
      ),
    ),
  );
}

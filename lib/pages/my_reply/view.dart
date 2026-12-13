import 'dart:typed_data';

import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/dialog/export_import.dart';
import 'package:PiliPlus/common/widgets/glass_context_menu.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/pages/article/view.dart';
import 'package:PiliPlus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:PiliPlus/pages/video/reply_reply/view.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/reply_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/waterfall.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MyReply extends StatefulWidget {
  const MyReply({super.key});

  @override
  State<MyReply> createState() => _MyReplyState();

  static Map<String, Uint8List> json2ReplyProto(List<dynamic> list) => {
    for (var e in list)
      e['id'].toString(): (ReplyInfo.create()..mergeFromProto3Json(e))
          .writeToBuffer(),
  };
}

class _MyReplyState extends State<MyReply> with DynMixin {
  final List<ReplyInfo> _replies = <ReplyInfo>[];

  @override
  void initState() {
    super.initState();
    _initReply();
  }

  void _initReply() {
    _replies
      ..assignAll(GStorage.reply!.values.map(ReplyInfo.fromBuffer))
      ..sort((a, b) => b.ctime.compareTo(a.ctime)); // rpid not aligned;
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(
        title: const Text('我的评论'),
        actions: [
          if (kDebugMode) ...[
            IconButton(
              tooltip: 'Clear',
              onPressed: () => showConfirmDialog(
                context: context,
                title: const Text('Clear Local Storage?'),
                onConfirm: () {
                  GStorage.reply!.clear();
                  _replies.clear();
                  setState(() {});
                },
              ),
              icon: const Icon(Icons.clear_all),
            ),
            IconButton(
              tooltip: 'Refresh',
              onPressed: () => setState(_initReply),
              icon: const Icon(Icons.refresh),
            ),
          ],
          Builder(
            builder: (buttonContext) => IconButton(
              tooltip: '导出',
              onPressed: () => showAnchoredMenuOr(
                context: buttonContext,
                targetRect: contextMenuRectOf(buttonContext),
                items: [
                  AppContextMenuItem(
                    '导出至剪贴板',
                    onPressed: () => exportToClipBoard(onExport: _onExport),
                  ),
                  AppContextMenuItem(
                    '导出文件至本地',
                    onPressed: () => exportToLocalFile(
                      onExport: _onExport,
                      localFileName: () => 'reply',
                    ),
                  ),
                ],
                fallback: _showExportDialog,
              ),
              icon: const Icon(Icons.file_upload_outlined),
            ),
          ),
          Builder(
            builder: (buttonContext) => IconButton(
              tooltip: '导入',
              onPressed: () => showAnchoredMenuOr(
                context: buttonContext,
                targetRect: contextMenuRectOf(buttonContext),
                items: [
                  AppContextMenuItem(
                    '从剪贴板导入',
                    onPressed: () => importFromClipBoard<List<dynamic>>(
                      buttonContext,
                      title: '评论',
                      onExport: _onExport,
                      onImport: _onImport,
                      showConfirmDialog: false,
                    ),
                  ),
                  AppContextMenuItem(
                    '从本地文件导入',
                    onPressed: () =>
                        importFromLocalFile<List<dynamic>>(onImport: _onImport),
                  ),
                ],
                fallback: _showImportDialog,
              ),
              icon: const Icon(Icons.file_download_outlined),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          _replies.isNotEmpty
              ? ViewSliverSafeArea(
                  sliver: SliverMasonryGrid(
                    crossAxisSpacing: 4,
                    gridDelegate: dynGridDelegate,
                    delegate: SliverChildBuilderDelegate(
                      childCount: _replies.length,
                      (context, index) => ReplyItemGrpc(
                        replyLevel: 0,
                        needDivider: false,
                        replyItem: _replies[index],
                        replyReply: _replyReply,
                        onDelete: (_, _) => _onDelete(index),
                        onCheckReply: _onCheckReply,
                      ),
                    ),
                  ),
                )
              : const HttpError(),
        ],
      ),
    );
  }

  void _replyReply(ReplyInfo replyInfo, int? rpid) {
    int? rootRpId, secondRpId;
    final id = replyInfo.id.toInt();
    if (replyInfo.hasRoot()) {
      rootRpId = replyInfo.root.toInt();
      secondRpId = id;
    } else {
      rootRpId = id;
    }
    final type = replyInfo.type.toInt();
    switch (type) {
      case 1:
        PiliScheme.videoPush(
          replyInfo.oid.toInt(),
          null,
          rootRpId: rootRpId,
          secondRpId: secondRpId,
        );
      case 12:
        ArticlePage.toArticlePage(
          id: replyInfo.oid.toString(),
          type: .read,
          rootRpId: rootRpId,
          secondRpId: secondRpId,
        );
      case _:
        if (BiliUtils.isDynOrArticle(type)) {
          PageUtils.pushDynFromId(
            rid: replyInfo.oid.toString(),
            type: type,
            rootRpId: rootRpId,
            secondRpId: secondRpId,
          );
        } else {
          // TODO:
          VideoReplyReplyPanel.toReply(
            oid: replyInfo.oid.toInt(),
            rootId: rootRpId,
            rpId: secondRpId,
            type: type,
          );
        }
    }
  }

  void _onDelete(int index) {
    _replies.removeAt(index);
    setState(() {});
  }

  void _onCheckReply(ReplyInfo replyInfo) {
    final oid = replyInfo.oid.toInt();
    ReplyUtils.onCheckReply(
      replyInfo: replyInfo,
      biliSendCommAntifraud: Pref.biliSendCommAntifraud,
      sourceId: switch (replyInfo.type.toInt()) {
        1 => IdUtils.av2bv(oid),
        12 => 'cv$oid',
        _ => oid.toString(),
      },
      isManual: true,
    );
  }

  String _onExport() {
    return Utils.jsonEncoder.convert(
      _replies.map((e) => e.toProto3Json()).toList(),
    );
  }

  void _showExportDialog() {
    const style = TextStyle(fontSize: 14);
    void exportClipBoard() {
      Get.back();
      exportToClipBoard(onExport: _onExport);
    }

    void exportLocalFile() {
      Get.back();
      exportToLocalFile(onExport: _onExport, localFileName: () => 'reply');
    }

    showGlassDialog(
      context: context,
      builder: (context) => GlassAdaptive(
        material: (context) => GlassSimpleDialog(
          clipBehavior: .hardEdge,
          contentPadding: const .symmetric(vertical: 12),
          children: [
            ListTile(
              dense: true,
              title: const Text('导出至剪贴板', style: style),
              onTap: exportClipBoard,
            ),
            ListTile(
              dense: true,
              title: const Text('导出文件至本地', style: style),
              onTap: exportLocalFile,
            ),
          ],
        ),
        glass: (context) => GlassSimpleDialog(
          clipBehavior: .hardEdge,
          contentPadding: const .symmetric(vertical: 8),
          children: [
            SettingOverlayRow(title: '导出至剪贴板', onTap: exportClipBoard),
            SettingOverlayRow(title: '导出文件至本地', onTap: exportLocalFile),
          ],
        ),
      ),
    );
  }

  Future<void> _onImport(List<dynamic> list) async {
    await GStorage.reply!.putAll(MyReply.json2ReplyProto(list));
    if (mounted) {
      _initReply();
      setState(() {});
    }
  }

  void _showImportDialog() {
    const style = TextStyle(fontSize: 14);
    final pageContext = context;
    void importClipBoard() {
      Get.back();
      importFromClipBoard<List<dynamic>>(
        pageContext,
        title: '评论',
        onExport: _onExport,
        onImport: _onImport,
        showConfirmDialog: false,
      );
    }

    void importLocalFile() {
      Get.back();
      importFromLocalFile<List<dynamic>>(onImport: _onImport);
    }

    showGlassDialog(
      context: context,
      builder: (context) => GlassAdaptive(
        material: (context) => GlassSimpleDialog(
          clipBehavior: .hardEdge,
          contentPadding: const .symmetric(vertical: 12),
          children: [
            ListTile(
              dense: true,
              title: const Text('从剪贴板导入', style: style),
              onTap: importClipBoard,
            ),
            ListTile(
              dense: true,
              title: const Text('从本地文件导入', style: style),
              onTap: importLocalFile,
            ),
          ],
        ),
        glass: (context) => GlassSimpleDialog(
          clipBehavior: .hardEdge,
          contentPadding: const .symmetric(vertical: 8),
          children: [
            SettingOverlayRow(title: '从剪贴板导入', onTap: importClipBoard),
            SettingOverlayRow(title: '从本地文件导入', onTap: importLocalFile),
          ],
        ),
      ),
    );
  }
}

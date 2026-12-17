import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/live/live_info_by_user/shield_user_list.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LiveDmBlockController extends GetxController
    with GetSingleTickerProviderStateMixin {
  final roomId = Get.parameters['roomId']!;
  LiveRoomController? _controller;

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    if (args is LiveRoomController) {
      _controller = args;
    }
    tabController = TabController(length: 2, vsync: this);
    queryData();
  }

  late final TabController tabController;

  final RxList<String> _localKeywordList = <String>[].obs;
  final RxList<ShieldUserList> _localShieldUserList = <ShieldUserList>[].obs;

  /// Shared live-room rule lists when opened from a live room; the room
  /// controller updates them immediately so blocking takes effect without
  /// closing this page.
  RxList<String> get keywordList =>
      _controller?.blockKeywords ?? _localKeywordList;
  RxList<ShieldUserList> get shieldUserList =>
      _controller?.shieldUsers ?? _localShieldUserList;

  Future<void> queryData() async {
    final res = await LiveHttp.getLiveInfoByUser(roomId);
    if (res case Success(:final response)) {
      final shieldInfo = response.shieldInfo;
      final keywords = shieldInfo?.keywordList ?? const <String>[];
      final users = shieldInfo?.shieldUserList ?? const <ShieldUserList>[];
      final room = _controller;
      if (room != null) {
        room
          ..updateBlockRules(keywords, users)
          ..pruneBlockedMessages();
      } else {
        _localKeywordList.assignAll(keywords);
        _localShieldUserList.assignAll(users);
      }
    } else {
      res.toast();
    }
  }

  Future<void> addShieldKeyword(bool isKeyword, String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      SmartDialog.showToast(isKeyword ? '请输入屏蔽关键词' : '请输入 UID');
      return;
    }
    final room = _controller;
    if (room != null) {
      if (isKeyword) {
        await room.addBlockKeyword(trimmed);
      } else {
        final uid = int.tryParse(trimmed);
        if (uid == null || uid <= 0) {
          SmartDialog.showToast('请输入正确的 UID');
          return;
        }
        await room.blockUser(uid: uid, uname: '');
      }
      return;
    }
    if (isKeyword) {
      if (keywordList.contains(trimmed)) {
        SmartDialog.showToast('该关键词已在屏蔽列表中');
        return;
      }
      final res = await LiveHttp.addShieldKeyword(keyword: trimmed);
      if (res.isSuccess) {
        keywordList.insert(0, trimmed);
      } else {
        res.toast();
      }
    } else {
      final uid = int.tryParse(trimmed);
      if (uid == null || uid <= 0) {
        SmartDialog.showToast('请输入正确的 UID');
        return;
      }
      final res = await LiveHttp.liveShieldUser(
        uid: uid,
        roomid: roomId,
        type: 1,
      );
      if (res case Success(:final response)) {
        shieldUserList.insert(0, response);
      } else {
        res.toast();
      }
    }
  }

  Future<void> onRemove(int index, Object item) async {
    assert(item is ShieldUserList || item is String);
    final room = _controller;
    if (item is ShieldUserList) {
      if (room != null) {
        await room.unshieldUser(item);
      } else {
        final res = await LiveHttp.liveShieldUser(
          uid: item.uid,
          roomid: roomId,
          type: 0,
        );
        if (res.isSuccess) {
          shieldUserList.removeAt(index);
        } else {
          res.toast();
        }
      }
    } else {
      final keyword = item as String;
      if (room != null) {
        await room.removeBlockKeyword(keyword);
      } else {
        final res = await LiveHttp.delShieldKeyword(keyword: keyword);
        if (res.isSuccess) {
          keywordList.removeAt(index);
        } else {
          res.toast();
        }
      }
    }
  }

  @override
  void onClose() {
    tabController.dispose();
    super.onClose();
  }
}

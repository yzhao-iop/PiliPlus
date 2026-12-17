part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveBlockMixin on _LiveMedalMixin {
  final RxList<String> blockKeywords = <String>[].obs;
  final RxList<ShieldUserList> shieldUsers = <ShieldUserList>[].obs;
  final Set<int> _shieldUids = {};

  Future<void> _fetchBlockRules() async {
    medalController = Get.putOrFind(FansMedalController.new);

    final res = await LiveHttp.getLiveInfoByUser(roomId);
    if (res case Success(:final response)) {
      final medal = response.medal;
      if (medal != null) {
        _handleMedalInfo(medal, isInit: true);
      }

      final shieldInfo = response.shieldInfo;
      if (shieldInfo == null) return;
      updateBlockRules(
        shieldInfo.keywordList ?? const [],
        shieldInfo.shieldUserList ?? const [],
      );
    }
  }

  void updateBlockRules(
    Iterable<String> keywords,
    Iterable<ShieldUserList> users,
  ) {
    blockKeywords.assignAll(keywords);
    shieldUsers.assignAll(users);
    _shieldUids
      ..clear()
      ..addAll(users.map((e) => e.uid));
  }

  void addShieldUser(ShieldUserList user) {
    if (_shieldUids.contains(user.uid)) {
      final index = shieldUsers.indexWhere((e) => e.uid == user.uid);
      if (index >= 0 &&
          shieldUsers[index].uname.isEmpty &&
          user.uname.isNotEmpty) {
        shieldUsers[index] = user;
      }
      return;
    }
    _shieldUids.add(user.uid);
    shieldUsers.insert(0, user);
  }

  void removeShieldUserByUid(int uid) {
    _shieldUids.remove(uid);
    shieldUsers.removeWhere((e) => e.uid == uid);
  }

  void addBlockKeywordLocal(String keyword) {
    if (!blockKeywords.contains(keyword)) {
      blockKeywords.insert(0, keyword);
    }
  }

  void removeBlockKeywordLocal(String keyword) {
    blockKeywords.remove(keyword);
  }

  bool isUserShielded(int uid) => _shieldUids.contains(uid);

  bool isBlocked(String text, Object uid) {
    if (uid is int && GlobalData().blackMids.contains(uid)) return true;
    if (_shieldUids.contains(uid)) return true;
    for (final keyword in blockKeywords) {
      if (keyword.isNotEmpty && text.contains(keyword)) return true;
    }
    return false;
  }
}

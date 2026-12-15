import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestListController extends CommonListController<String, int> {
  List<int> items = [];

  @override
  Future<LoadingState<String>> customGetData() async => const Success('ok');

  @override
  List<int>? getDataList(String response) => List<int>.of(items);

  @override
  void checkIsEnd(int length) {}
}

void main() {
  test('refresh bumps listSession while pagination does not', () async {
    final controller = _TestListController()..items = [1, 2];
    var notifications = 0;
    controller.listSession.addListener(() => notifications++);

    await controller.queryData();
    expect(controller.listSession.value, 1);
    expect(notifications, 1);
    expect(controller.loadingState.value.dataOrNull, [1, 2]);

    await controller.queryData(false);
    expect(controller.listSession.value, 1);
    expect(notifications, 1);
    expect(controller.loadingState.value.dataOrNull, [1, 2, 1, 2]);

    await controller.onRefresh();
    expect(controller.listSession.value, 2);
    expect(notifications, 2);

    controller.onClose();
  });

  test('empty refresh still starts a new entrance session', () async {
    final controller = _TestListController();
    await controller.queryData();
    expect(controller.listSession.value, 1);
    expect(controller.isEnd, isTrue);
    expect(controller.loadingState.value.dataOrNull, isEmpty);

    await controller.queryData(false);
    expect(controller.listSession.value, 1);
    controller.onClose();
  });

  test('onClose disposes listSession', () {
    final controller = _TestListController();
    controller.listSession.addListener(() {});
    controller.onClose();
    expect(
      () => controller.listSession.addListener(() {}),
      throwsFlutterError,
    );
  });
}

import 'package:PiliPlus/common/motion/page_transition.dart';
import 'package:PiliPlus/router/app_pages.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    MotionRouter.resetForTest();
    MotionRouter.install(Routes.getPages);
  });
  tearDown(MotionRouter.resetForTest);

  test('resolves real app routes including query parameters', () {
    for (final name in [
      '/',
      '/videoV',
      '/webview?url=https%3A%2F%2Fexample.com',
      '/member?mid=123',
      '/searchResult?tag=&keyword=abc',
      '/favDetail?mediaId=1&heroTag=x',
      '/dynamicDetail',
      '/articlePage?type=read&id=123',
    ]) {
      final route = MotionRouter.generateRoute(RouteSettings(name: name));
      expect(route, isA<MotionPageRoute<dynamic>>(), reason: name);
      expect(route.settings.name, name, reason: name);
    }
  });
}

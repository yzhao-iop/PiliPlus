import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:material_ui/material_ui.dart';

class AppBarAni extends StatelessWidget {
  const AppBarAni({
    super.key,
    required this.child,
    required this.controller,
    required this.isTop,
    required this.isFullScreen,
    required this.removeSafeArea,
  });

  final Widget child;
  final AnimationController controller;
  final bool isTop;
  final bool isFullScreen;
  final bool removeSafeArea;

  static final _topPos = Tween<Offset>(
    begin: const Offset(0.0, -1.0),
    end: Offset.zero,
  );

  static const _topDecoration = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: <Color>[
      Colors.transparent,
      Color(0xBF000000),
    ],
    tileMode: TileMode.mirror,
  );

  static final _bottomPos = Tween<Offset>(
    begin: const Offset(0, 1.2),
    end: Offset.zero,
  );

  static const _bottomDecoration = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      Colors.transparent,
      Color(0xBF000000),
    ],
    tileMode: TileMode.mirror,
  );

  @override
  Widget build(BuildContext context) {
    final content = removeSafeArea
        ? child
        : ViewSafeArea(
            left: isFullScreen,
            right: isFullScreen,
            child: child,
          );
    Widget bar;
    if (!isTop && !isFullScreen && GlassEffect.isActive) {
      // 玻璃仅用于非全屏的底部控制栏, 顶部与全屏保留渐变.
      // 控制栏覆盖在视频画面上, 用深色玻璃保证白字可读, 不随
      // 亮色主题变成白纱.
      bar = GlassSurface(
        tint: const Color(0x4D000000),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                Color(0x00000000),
                Color(0x66000000),
              ],
            ),
          ),
          child: content,
        ),
      );
    } else {
      bar = DecoratedBox(
        decoration: BoxDecoration(
          gradient: isTop ? _topDecoration : _bottomDecoration,
        ),
        child: content,
      );
    }
    return SlideTransition(
      position: controller.drive(isTop ? _topPos : _bottomPos),
      child: bar,
    );
  }
}

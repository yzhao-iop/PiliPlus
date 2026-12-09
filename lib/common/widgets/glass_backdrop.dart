import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:material_ui/material_ui.dart';

/// 全 App 的环境渐变背景.
///
/// 液态玻璃需要背后有色彩层次才能呈现透光与折射, 这里在页面内容之后
/// 绘制一层低饱和的彩色渐变: 色相取自当前主题色板, 并混合固定的
/// 蓝, 紫, 青三色, 保证灰色系主题下也有明显的色彩.
/// 纯黑主题下保持纯黑, 不绘制渐变.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key});

  /// 把主题色与固定色相混合, 既跟随主题又保证有颜色.
  static Color _blob(
    Color base,
    Color accent,
    double amount,
    double alpha,
  ) => Color.lerp(base, accent, amount)!.withValues(alpha: alpha);

  @override
  Widget build(BuildContext context) {
    // 此处位于 MaterialApp.builder 中, 在 Theme 之上, 只能用静态主题.
    final theme = ThemeUtils.theme;
    final isDark = theme.brightness == .dark;
    if (isDark && Pref.isPureBlackTheme) {
      // 页面背景透明后仍需一个纯黑底色, 避免露出窗口底色.
      return const ColoredBox(color: Colors.black);
    }
    final scheme = theme.colorScheme;
    return IgnorePointer(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: isDark ? const Color(0xFF0B0D12) : const Color(0xFFF1F3FA),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.9, -1),
                  radius: 1.5,
                  colors: [
                    _blob(
                      scheme.primary,
                      const Color(0xFF6EA8FF),
                      0.55,
                      isDark ? 0.52 : 0.62,
                    ),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(1, 0.15),
                  radius: 1.3,
                  colors: [
                    _blob(
                      scheme.tertiary,
                      const Color(0xFFB79CFF),
                      0.55,
                      isDark ? 0.44 : 0.55,
                    ),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.3, 1.15),
                  radius: 1.2,
                  colors: [
                    _blob(
                      scheme.secondary,
                      const Color(0xFF5FD9C7),
                      0.55,
                      isDark ? 0.36 : 0.47,
                    ),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 玻璃模式下以底部弹层呈现的页面底色.
///
/// 弹层由 `BottomSheetLayout` 直接画在下层页面之上, 没有 Scaffold
/// 托底, 画布又是透明的. 这里用磨砂玻璃面板代替不透明底色: 弹层后面
/// 的页面被真实模糊并微微透出, 呈现液态玻璃质感, 也不会让下层页面的
/// 文字直接透上来.
class GlassSheetSurface extends StatelessWidget {
  const GlassSheetSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(child: child);
  }
}

/// 玻璃模式下的页面级底色: 不透明环境渐变加一层半透明磨砂面.
///
/// 普通页面由 SimpleScaffold 铺这层底色, 让整页内容透出环境渐变的
/// 色彩; 同时这层底色不透明, 遮住下层路由 (GetX 路由不透明标志为
/// false, 透明页面会透出上一页).
class GlassPageSurface extends StatelessWidget {
  const GlassPageSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const GlassBackdrop(),
        ColoredBox(
          color: Theme.of(
            context,
          ).colorScheme.surfaceContainerLow.withValues(alpha: 0.35),
          child: child,
        ),
      ],
    );
  }
}

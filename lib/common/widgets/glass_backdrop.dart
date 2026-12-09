import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:material_ui/material_ui.dart';

/// 全 App 的环境渐变背景.
///
/// 液态玻璃需要背后有色彩层次才能呈现透光与折射, 这里在页面内容之后
/// 绘制一层低饱和的环境渐变, 颜色取自当前主题色板.
/// 纯黑主题下保持纯黑, 不绘制渐变.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key});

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
              color: isDark ? const Color(0xFF0E0E12) : const Color(0xFFF5F5F9),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.9, -1),
                  radius: 1.6,
                  colors: [
                    scheme.primary.withValues(alpha: isDark ? 0.28 : 0.18),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(1, 0.2),
                  radius: 1.3,
                  colors: [
                    scheme.tertiary.withValues(alpha: isDark ? 0.18 : 0.12),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.4, 1.1),
                  radius: 1.2,
                  colors: [
                    scheme.secondary.withValues(alpha: isDark ? 0.14 : 0.10),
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

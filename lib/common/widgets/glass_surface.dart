import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:PiliPlus/models/common/glass_effect_type.dart';
import 'package:PiliPlus/models/common/glass_preset_type.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show StandardMessageCodec;
import 'package:material_ui/material_ui.dart';

/// Liquid Glass 的全局状态.
abstract final class GlassEffect {
  /// 设置变更后递增, 让已构建的玻璃表面即时刷新.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// 当前设置.
  static GlassEffectType get mode => Pref.glassEffect;

  /// 当前平台是否支持原生 UIGlassEffect (iOS 26+).
  static final bool nativeSupported = _detectNativeSupport();

  /// 是否启用玻璃效果.
  static bool get isActive => switch (mode) {
    .followSystem => nativeSupported,
    .enabled => true,
    .disabled => false,
  };

  /// 是否使用原生玻璃, 否则为 BackdropFilter 回退.
  static bool get isNative => nativeSupported && isActive;

  /// 通知所有玻璃表面按新设置重建.
  static void notifyChanged() => revision.value++;

  static bool _detectNativeSupport() {
    if (!Platform.isIOS) {
      return false;
    }
    final match = RegExp(
      r'Version (\d+)',
    ).firstMatch(Platform.operatingSystemVersion);
    return match != null && (int.tryParse(match.group(1)!) ?? 0) >= 26;
  }
}

/// 在 [child] 背后绘制一层透明玻璃.
///
/// iOS 26+ 使用原生 UIGlassEffect 平台视图; 其他平台与旧系统在
/// [allowFallback] 为 true 时按 [GlassPresetType] 回退为
/// BackdropFilter 模糊 + 半透明着色 + 高光内描边.
/// 关闭玻璃效果时直接返回 [child].
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.blurSigma,
    this.tint,
    this.highlightColor,
    this.allowFallback = true,
  });

  static const String _viewType = 'piliplus/glass_effect';

  final Widget child;

  /// 表面圆角, 同时用于裁剪与高光描边.
  final BorderRadius borderRadius;

  /// 模糊半径, 为空时按 [GlassPresetType] 预设.
  final double? blurSigma;

  /// 着色, 为空时按 [GlassPresetType] 预设.
  final Color? tint;

  /// 高光内描边颜色, 为空时按 [GlassPresetType] 预设.
  final Color? highlightColor;

  /// 原生不可用时是否允许回退为模糊玻璃.
  final bool allowFallback;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, child) {
        if (!GlassEffect.isActive) {
          return child!;
        }
        if (GlassEffect.isNative) {
          return _buildSurface(
            child!,
            IgnorePointer(
              child: UiKitView(
                viewType: _viewType,
                creationParams: {'cornerRadius': _uniformRadius},
                creationParamsCodec: const StandardMessageCodec(),
              ),
            ),
          );
        }
        if (!allowFallback) {
          return child!;
        }
        final style = _resolveStyle(context);
        final highlight = style.highlightColor;
        return _buildSurface(
          child!,
          IgnorePointer(
            child: ClipRRect(
              borderRadius: borderRadius,
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: style.blurSigma,
                  sigmaY: style.blurSigma,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: style.tint),
                    if (highlight != null)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: borderRadius,
                          border: Border.all(
                            color: highlight,
                            width: style.highlightWidth,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      child: child,
    );
  }

  /// 回退路径的样式参数: 模糊半径, 着色与高光内描边.
  ({double blurSigma, Color tint, Color? highlightColor, double highlightWidth})
  _resolveStyle(BuildContext context) {
    final isDark = Theme.of(context).brightness == .dark;
    return switch (Pref.glassPreset) {
      // ColorOS 17 磨砂亚克力: 模糊 14, 浅色 10% 白, 深色 40% 黑 + 2.5% 白,
      // 0.9 逻辑像素的 6% 白高光内描边.
      .colorOS17 => (
        blurSigma: blurSigma ?? 14,
        tint:
            tint ??
            (isDark ? const Color(0x6A0F0F0F) : const Color(0x1AFFFFFF)),
        highlightColor: highlightColor ?? const Color(0x0FFFFFFF),
        highlightWidth: 0.9,
      ),
      // 简洁: 模糊 20, 仅半透明着色.
      .neutral => (
        blurSigma: blurSigma ?? 20,
        tint:
            tint ??
            (isDark ? const Color(0x66000000) : const Color(0x66FFFFFF)),
        highlightColor: highlightColor,
        highlightWidth: 1,
      ),
    };
  }

  Widget _buildSurface(Widget child, Widget background) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(child: background),
        if (borderRadius == BorderRadius.zero)
          child
        else
          ClipRRect(borderRadius: borderRadius, child: child),
      ],
    );
  }

  /// 原生玻璃只支持统一圆角, 非统一时按直角处理.
  double get _uniformRadius {
    final radius = borderRadius.topLeft;
    if (borderRadius.topRight == radius &&
        borderRadius.bottomLeft == radius &&
        borderRadius.bottomRight == radius) {
      return radius.x;
    }
    return 0;
  }
}

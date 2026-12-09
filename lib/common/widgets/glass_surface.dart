import 'dart:io';

import 'package:PiliPlus/models/common/glass_effect_type.dart';
import 'package:PiliPlus/models/common/glass_preset_type.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show StandardMessageCodec;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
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

  /// 是否使用原生玻璃, 否则为液态玻璃回退.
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

/// 在 [child] 背后绘制一层液态玻璃.
///
/// iOS 26+ 使用原生 UIGlassEffect 平台视图; 其他平台与旧系统在
/// [allowFallback] 为 true 时回退为 `liquid_glass_widgets` 的
/// [GlassContainer] 渲染: 液态玻璃预设采用 iOS 26 校准参数
/// (折射, 高光, 色散), 简洁预设采用经典磨砂参数.
/// 关闭玻璃效果时直接返回 [child].
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.blurSigma,
    this.tint,
    this.allowFallback = true,
    this.quality,
    this.platformViewBackdrop = false,
  });

  static const String _viewType = 'piliplus/glass_effect';

  final Widget child;

  /// 表面圆角, 同时用于裁剪与形状.
  final BorderRadius borderRadius;

  /// 模糊半径, 为空时按 [GlassPresetType] 预设.
  final double? blurSigma;

  /// 玻璃体着色, 为空时按 [GlassPresetType] 预设.
  final Color? tint;

  /// 原生不可用时是否允许回退为液态玻璃.
  final bool allowFallback;

  /// 渲染质量, 为空时液态玻璃预设使用 premium, 简洁预设使用 standard.
  final GlassQuality? quality;

  /// 是否覆盖在平台视图 (如视频播放器) 之上.
  ///
  /// 为 true 时强制使用实时 BackdropFilter 路径, 保证能采样到平台视图.
  final bool platformViewBackdrop;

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
        return _buildFallback(context, child!);
      },
      child: child,
    );
  }

  /// 液态玻璃回退路径.
  ///
  /// premium 在 Impeller 上启用完整着色器管线 (实时采样背景并折射),
  /// 其余情况由库自动降级为 lightweight 着色器.
  Widget _buildFallback(BuildContext context, Widget child) {
    final isDark = Theme.of(context).brightness == .dark;
    final radius = _uniformRadius;
    final surface = GlassContainer(
      useOwnLayer: true,
      quality:
          quality ??
          (Pref.glassPreset == .liquidGlass
              ? GlassQuality.premium
              : GlassQuality.standard),
      settings: _resolveSettings(isDark),
      platformViewBackdrop: platformViewBackdrop,
      shape: radius > 0
          ? LiquidRoundedSuperellipse(borderRadius: radius)
          : const LiquidRoundedRectangle(borderRadius: 0),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
    if (!_isUniformRadius) {
      // 非统一圆角时额外按原始圆角裁剪, 形状本身按最大圆角近似.
      return ClipRRect(borderRadius: borderRadius, child: surface);
    }
    return surface;
  }

  /// 回退路径的玻璃参数.
  LiquidGlassSettings _resolveSettings(bool isDark) {
    final preset = Pref.glassPreset;
    var settings = switch (preset) {
      // 液态玻璃: 库内以 iOS 26 模拟器校准的 regular 玻璃预设.
      .liquidGlass => isDark
          ? LiquidGlassSettings.ios26Dark
          : LiquidGlassSettings.ios26Light,
      // 简洁: 低折射, 弱高光的经典磨砂玻璃.
      .neutral => isDark
          ? LiquidGlassSettings.classicDark
          : LiquidGlassSettings.classicLight,
    };
    if (preset == .liquidGlass) {
      // 降低白色磨砂的覆盖度, 让背景颜色更明显地透出.
      settings = isDark
          ? settings.copyWith(frostOpacity: 0.60)
          : settings.copyWith(
              glassColor: const Color(0x59FFFFFF),
              frostOpacity: 0.50,
            );
    }
    if (blurSigma != null) {
      settings = settings.copyWith(blur: blurSigma);
    }
    if (tint != null) {
      settings = settings.copyWith(glassColor: tint);
    }
    return settings;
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

  bool get _isUniformRadius {
    final radius = borderRadius.topLeft;
    return borderRadius.topRight == radius &&
        borderRadius.bottomLeft == radius &&
        borderRadius.bottomRight == radius;
  }

  /// 玻璃形状只支持统一圆角, 非统一时按直角处理.
  double get _uniformRadius => _isUniformRadius ? borderRadius.topLeft.x : 0;
}

import 'package:PiliPlus/models/common/enum_with_label.dart';

/// 液态玻璃效果开关.
///
/// 跟随系统: 仅在系统原生支持 Liquid Glass (iOS 26+) 时启用;
/// 开启: 所有平台启用, 原生可用时使用原生玻璃, 否则使用内置液态玻璃;
/// 关闭: 不启用, 恢复普通不透明界面.
enum GlassEffectType with EnumWithLabel {
  followSystem('跟随系统'),
  enabled('开启'),
  disabled('关闭');

  @override
  final String label;

  const GlassEffectType(this.label);
}

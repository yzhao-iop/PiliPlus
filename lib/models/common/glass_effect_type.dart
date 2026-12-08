import 'package:PiliPlus/models/common/enum_with_label.dart';

/// 透明玻璃效果开关.
///
/// 跟随系统: 仅在系统原生支持 Liquid Glass (iOS 26+) 时启用;
/// 开启: 原生不可用时回退为模糊玻璃;
/// 关闭: 不启用.
enum GlassEffectType with EnumWithLabel {
  followSystem('跟随系统'),
  enabled('开启'),
  disabled('关闭');

  @override
  final String label;

  const GlassEffectType(this.label);
}

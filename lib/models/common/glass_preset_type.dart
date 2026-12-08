import 'package:PiliPlus/models/common/enum_with_label.dart';

/// 玻璃回退样式预设.
///
/// 仅影响 BackdropFilter 回退路径; iOS 26+ 原生 UIGlassEffect 不区分样式.
enum GlassPresetType with EnumWithLabel {
  /// ColorOS 17 磨砂亚克力: 较轻的模糊, 中性着色与高光内描边.
  colorOS17('ColorOS 17'),

  /// 简洁: 仅模糊与半透明着色.
  neutral('简洁');

  @override
  final String label;

  const GlassPresetType(this.label);
}

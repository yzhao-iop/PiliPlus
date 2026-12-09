import 'package:PiliPlus/models/common/enum_with_label.dart';

/// 玻璃回退样式预设.
///
/// 仅影响 BackdropFilter 回退路径; iOS 26+ 原生 UIGlassEffect 不区分样式.
enum GlassPresetType with EnumWithLabel {
  /// 液态玻璃: 强模糊, 低不透明度着色与高光描边.
  liquidGlass('液态玻璃'),

  /// 简洁: 仅模糊与半透明着色.
  neutral('简洁');

  @override
  final String label;

  const GlassPresetType(this.label);
}

import 'package:PiliPlus/models/common/enum_with_label.dart';

/// 液态玻璃渲染预设.
///
/// 液态玻璃: 采用 iOS 26 校准参数 (折射, 高光, 色散), 观感更通透;
/// 简洁: 经典磨砂玻璃, 低折射弱高光, 开销更低.
/// 原生 UIGlassEffect (iOS 26+) 不区分预设.
enum GlassPresetType with EnumWithLabel {
  /// 液态玻璃: 强折射, 高光描边与色散.
  liquidGlass('液态玻璃'),

  /// 简洁: 低折射与弱高光的经典磨砂玻璃.
  neutral('简洁');

  @override
  final String label;

  const GlassPresetType(this.label);
}

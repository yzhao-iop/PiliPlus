import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/pages/setting/widgets/normal_item.dart';
import 'package:PiliPlus/pages/setting/widgets/popup_item.dart';
import 'package:PiliPlus/pages/setting/widgets/settings_group.dart';
import 'package:PiliPlus/pages/setting/widgets/slider_dialog.dart';
import 'package:PiliPlus/pages/setting/widgets/switch_item.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/glass_perf_probe.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The liquid glass controls: the master switch, the frost opacity and the
/// morph speed, all in one page under 外观设置.
class GlassSettingPage extends StatefulWidget {
  const GlassSettingPage({super.key});

  @override
  State<GlassSettingPage> createState() => _GlassSettingPageState();
}

class _GlassSettingPageState extends State<GlassSettingPage> {
  /// Multipliers offered for the morph duration relative to the 1.5x
  /// reference tempo. 1.5 is the shipped default; 0 collapses every morph
  /// into a single frame.
  static const _motionScales = <double>[0, .5, .75, 1.25, 1.5, 2];
  static const _defaultMotionScale = 1.5;

  late double _motionScale = Pref.glassMotionScale;

  // True once 确定 has persisted the value, so the close that follows keeps
  // the preview on the new value until the stored setting catches up instead
  // of flashing back to the old one.
  bool _opacityConfirmed = false;
  bool _refractionConfirmed = false;

  static String _formatScale(double scale) => scale == scale.roundToDouble()
      ? scale.round().toString()
      : scale.toString();

  String _motionLabel(double scale) {
    if (scale == 0) {
      return '关闭';
    }
    final label = '${_formatScale(scale)}×';
    return scale == _defaultMotionScale ? '$label (默认)' : label;
  }

  void _previewOpacity(double value) {
    GlassEffect.previewOpacity = value;
    GlassEffect.notifyChanged();
  }

  void _previewRefraction(double value) {
    GlassEffect.previewRefraction = value;
    GlassEffect.notifyChanged();
  }

  void _onOpacityPopoverClosed() {
    if (_opacityConfirmed) {
      _opacityConfirmed = false;
      return;
    }
    if (GlassEffect.previewOpacity != null) {
      GlassEffect.previewOpacity = null;
      GlassEffect.notifyChanged();
    }
  }

  void _onRefractionPopoverClosed() {
    if (_refractionConfirmed) {
      _refractionConfirmed = false;
      return;
    }
    if (GlassEffect.previewRefraction != null) {
      GlassEffect.previewRefraction = null;
      GlassEffect.notifyChanged();
    }
  }

  Future<void> _showOpacityDialog(
    BuildContext context,
    VoidCallback setState,
  ) async {
    final res = await showGlassDialog<double>(
      context: context,
      builder: (context) => SliderDialog(
        title: const Text('玻璃透明度'),
        value: Pref.glassOpacity,
        min: 0.3,
        max: 1.0,
        divisions: 14,
        precise: 2,
        formatter: (value) => '${(value * 100).round()}%',
        // Preview while dragging: every glass surface rebuilds from the
        // override, so the dialog and the page behind it change together.
        onChanged: _previewOpacity,
      ),
    );
    // The preview must not outlive the dialog, confirmed or not.
    GlassEffect.previewOpacity = null;
    if (res != null) {
      await GStorage.setting.put(SettingBoxKey.glassOpacity, res);
      setState();
    }
    GlassEffect.notifyChanged();
  }

  NormalItem _opacityItem() {
    return NormalItem(
      leading: const Icon(Icons.gradient_outlined),
      title: '玻璃透明度',
      getSubtitle: () => '当前 ${(Pref.glassOpacity * 100).round()}%, 越低越透',
      onTap: _showOpacityDialog,
      popoverBuilder: (context, close, setState) => GlassSliderPopover(
        title: '玻璃透明度',
        value: Pref.glassOpacity,
        min: .3,
        max: 1,
        divisions: 14,
        precise: 2,
        formatter: (value) => '${(value * 100).round()}%',
        close: close,
        // Preview while dragging: every glass surface rebuilds from the
        // override, so the popover and the page behind it change together.
        onChanged: _previewOpacity,
        onDone: (res) async {
          _opacityConfirmed = true;
          GlassEffect.previewOpacity = res;
          await GStorage.setting.put(SettingBoxKey.glassOpacity, res);
          GlassEffect.previewOpacity = null;
          setState();
          GlassEffect.notifyChanged();
        },
      ),
      // The preview must not outlive the popover, whether it was cancelled,
      // confirmed or dismissed by tapping outside.
      popoverOnClose: _onOpacityPopoverClosed,
    );
  }

  Future<void> _showRefractionDialog(
    BuildContext context,
    VoidCallback setState,
  ) async {
    final res = await showGlassDialog<double>(
      context: context,
      builder: (context) => SliderDialog(
        title: const Text('折射强度'),
        value: Pref.glassRefraction,
        min: 0.0,
        max: 1.0,
        divisions: 20,
        precise: 2,
        formatter: (value) => '${(value * 100).round()}%',
        // Preview while dragging, like the opacity slider: every glass
        // surface rebuilds from the override, so the dialog and the page
        // behind it bend together.
        onChanged: _previewRefraction,
      ),
    );
    GlassEffect.previewRefraction = null;
    if (res != null) {
      await GStorage.setting.put(SettingBoxKey.glassRefraction, res);
      setState();
    }
    GlassEffect.notifyChanged();
  }

  NormalItem _refractionItem() {
    return NormalItem(
      leading: const Icon(Icons.blur_circular),
      title: '折射强度',
      getSubtitle: () =>
          '当前 ${(Pref.glassRefraction * 100).round()}%, '
          '100% 为预设, 随透明度按比例变化',
      onTap: _showRefractionDialog,
      popoverBuilder: (context, close, setState) => GlassSliderPopover(
        title: '折射强度',
        value: Pref.glassRefraction,
        min: 0,
        max: 1,
        divisions: 20,
        precise: 2,
        formatter: (value) => '${(value * 100).round()}%',
        close: close,
        onChanged: _previewRefraction,
        onDone: (res) async {
          _refractionConfirmed = true;
          GlassEffect.previewRefraction = res;
          await GStorage.setting.put(SettingBoxKey.glassRefraction, res);
          GlassEffect.previewRefraction = null;
          setState();
          GlassEffect.notifyChanged();
        },
      ),
      popoverOnClose: _onRefractionPopoverClosed,
    );
  }

  PopupListTile<double> _motionItem() {
    return PopupListTile<double>(
      leading: const Icon(Icons.speed),
      title: const Text('动画速度'),
      enabled: Pref.enableGlassEffect,
      value: () => (_motionScale, _motionLabel(_motionScale)),
      itemBuilder: (context) => [
        for (final scale in _motionScales)
          PopupMenuItem(value: scale, child: Text(_motionLabel(scale))),
      ],
      onSelected: (value, setState) async {
        _motionScale = value;
        GlassMotion.durationScale = MotionClock.packageScaleFor(value);
        await GStorage.setting.put(SettingBoxKey.glassMotionScale, value);
        setState();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SimpleScaffold(
      appBar: AppBar(title: const Text('液态玻璃')),
      body: ViewSafeArea(
        child: ListView(
          padding: EdgeInsets.only(
            top: 8,
            bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SettingsGroup(
                children: [
                  SetSwitchItem(
                    title: '液态玻璃效果',
                    subtitle: 'iOS 26/27 风格的玻璃质感, 作用于页面背景, 导航栏, 开关与对话框',
                    setKey: SettingBoxKey.enableGlassEffect,
                    defaultVal: true,
                    onChanged: (_) {
                      GlassEffect.notifyChanged();
                      Get.updateMyAppTheme();
                      setState(() {});
                    },
                  ),
                  _opacityItem(),
                  _refractionItem(),
                  _motionItem(),
                  if (GlassPerfProbe.isAvailable)
                    NormalItem(
                      title: '性能诊断',
                      subtitle: '记录帧时间与玻璃面数量, 仅调试构建可见',
                      leading: const Icon(Icons.speed_outlined),
                      onTap: (context, _) => Get.toNamed('/glassPerf'),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(
                left: 26,
                right: 26,
                top: 10,
              ),
              child: Text(
                '透明度同时作用于霜层, 染色与折射: 越低越透, 折射也越弱. '
                '折射强度以 100% 为预设, 可单独调低至关闭. '
                '动画速度作用于菜单, 弹窗与面板的展开和收起, 关闭后它们直接出现, 不再有过渡.',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

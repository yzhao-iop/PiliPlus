import 'dart:io';

import 'package:flutter/services.dart';

/// Launcher icon variants on Android, backed by the `activity-alias` entries
/// in `AndroidManifest.xml`. Exactly one alias is enabled at a time, so the
/// launcher always shows a single entry.
///
/// The alias behind the running task cannot be hidden in place, so a switch
/// starts the app again on the chosen alias and hides the old one; the app
/// therefore restarts once when the picker is confirmed. That is also what
/// repairs an older build's leftover second entry.
///
/// The glass variants are baked at several opacity stops ([levels]). A launcher
/// icon is a static resource, so this is the only way to let the user tune how
/// much of the wallpaper shows through: the slider picks the stop, and the
/// picker switches to the alias that carries it.
class AppIcon {
  static const _channel = MethodChannel('com.example.piliplus/app_icon');

  /// Variant ids in the order the picker shows them; the first is the default.
  static const variants = <String>[
    'smoked',
    'emerald',
    'classic',
    'clear',
    'glyph',
  ];

  /// Opacity stops, in percent, that the picker's slider snaps to.
  static const levels = <int>[60, 75, 90, 100];

  static const defaultLevel = 90;

  static const _glass = {'smoked', 'emerald'};

  static bool isGlass(String variant) => _glass.contains(variant);

  static const _labels = {
    'smoked': '烟熏玻璃',
    'emerald': '翡翠玻璃',
    'classic': '经典',
    'clear': '透明',
    'glyph': '纯 P',
  };

  static const _descriptions = {
    'smoked': '深灰磨砂玻璃',
    'emerald': '绿色磨砂玻璃',
    'classic': '不透明，原版质感',
    'clear': '几乎全透明，壁纸透出',
    'glyph': '只有 P 标志，壁纸透出',
  };

  /// The variant the launcher is showing; [load] fills it in during startup.
  static String current = variants.first;

  /// The glass opacity the user last chose; fixed variants ignore it.
  static int level = defaultLevel;

  static String labelOf(String variant) => _labels[variant] ?? variant;

  static String descriptionOf(String variant) => _descriptions[variant] ?? '';

  /// Preview drawn over a blurred wallpaper; [at] defaults to [level].
  static String previewOf(String variant, [int? at]) {
    final name = isGlass(variant) ? '${variant}_${at ?? level}' : variant;
    return 'assets/icon/variants/$name.png';
  }

  /// The settings row's subtitle, e.g. `烟熏玻璃 · 90%`.
  static String get label =>
      isGlass(current) ? '${labelOf(current)} · $level%' : labelOf(current);

  /// Reads the enabled alias back from the system.
  static Future<String> load() async {
    if (Platform.isAndroid) {
      try {
        final state = await _channel.invokeMapMethod<String, Object?>('get');
        if (state != null) {
          current = state['variant'] as String? ?? current;
          level = (state['level'] as num?)?.toInt() ?? level;
        }
      } on PlatformException {
        // Keep the default; the picker still opens.
      } on MissingPluginException {
        // Keep the default; the picker still opens.
      }
    }
    return current;
  }

  static Future<void> set(String variant, int at) async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('set', {
      'variant': variant,
      'level': at,
    });
    current = variant;
    level = at;
  }
}

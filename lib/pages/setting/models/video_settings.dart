import 'dart:io';

import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_switch.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/pages/setting/widgets/ordered_multi_select_dialog.dart';
import 'package:PiliPlus/pages/setting/widgets/select_dialog.dart';
import 'package:PiliPlus/plugin/pl_player/models/audio_output_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/hwdec_type.dart';
import 'package:PiliPlus/utils/cdn_selector.dart';
import 'package:PiliPlus/utils/filtering_text.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

List<SettingsModel> get videoSettings => [
  const SwitchModel(
    title: '开启硬解',
    subtitle: '以较低功耗播放视频，若异常卡死请关闭',
    leading: Icon(Icons.flash_on_outlined),
    setKey: SettingBoxKey.enableHA,
    defaultVal: true,
  ),
  const SwitchModel(
    title: '免登录1080P',
    subtitle: '免登录查看1080P视频',
    leading: Icon(Icons.hd_outlined),
    setKey: SettingBoxKey.p1080,
    defaultVal: true,
  ),
  NormalModel(
    title: 'B站定向流量支持',
    subtitle: '若套餐含B站定向流量，则会自动使用。可查阅运营商的流量记录确认。',
    leading: const Icon(Icons.perm_data_setting_outlined),
    getTrailing: (theme) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.lock_outline_rounded,
          size: 16,
          color: theme.colorScheme.outline,
        ),
        const SizedBox(width: 6),
        // A locked indicator rather than a control: a null handler keeps the
        // switch inert and lets it render its own disabled state.
        const GlassToggleSwitch(value: true, onChanged: null),
      ],
    ),
  ),
  NormalModel(
    title: 'CDN 设置',
    leading: const Icon(MdiIcons.cloudPlusOutline),
    getSubtitle: () =>
        '当前使用：${VideoUtils.cdnServiceDisplay}，部分 CDN 可能失效，如无法播放请尝试切换',
    listenable: CdnSelector.revision,
    onTap: _showCDNDialog,
    popoverBuilder: (context, close, setState) => CdnSelectPopover(
      close: close,
      onSelected: (res) => _applyCdn(res, setState),
    ),
  ),
  NormalModel(
    title: '直播 CDN 设置',
    leading: const Icon(MdiIcons.cloudPlusOutline),
    getSubtitle: () => Pref.liveCdnUrl == null
        ? '当前使用：自动选择（测速选优，卡顿自动切换）'
        : '当前使用：${Pref.liveCdnUrl}（手动指定）',
    onTap: _showLiveCDNDialog,
    popoverBuilder: (context, close, setState) => GlassTextInputPopover(
      title: '直播 CDN Host',
      description: '留空或点击“自动选择”会按当前直播间线路测速并自动切换；指定 Host 后将固定使用该 CDN。',
      hintText: '例如 d1--cn-gotcha08.bilivideo.com',
      close: close,
      initialValue: Pref.liveCdnUrl ?? '',
      leadingAction: TextButton(
        onPressed: () {
          _saveLiveCdn('', setState);
          close();
        },
        child: const Text('自动选择'),
      ),
      onConfirm: (value) {
        _saveLiveCdn(value, setState);
        return true;
      },
    ),
  ),
  const SwitchModel(
    title: 'CDN 测速',
    leading: Icon(Icons.speed),
    subtitle: '测速通过模拟加载视频实现（自动选择也会测速），注意流量消耗，结果仅供参考',
    setKey: SettingBoxKey.cdnSpeedTest,
    defaultVal: true,
  ),
  SwitchModel(
    title: '音频不跟随 CDN 设置',
    subtitle: '直接采用备用 URL，可解决部分视频无声',
    leading: const Icon(MdiIcons.musicNotePlus),
    setKey: SettingBoxKey.disableAudioCDN,
    defaultVal: false,
    onChanged: (value) => VideoUtils.disableAudioCDN = value,
  ),
  // The stored code can predate the enum list — an old build may have written
  // a quality this version no longer offers — so the label goes through
  // `fromCode`, which falls back to the code itself rather than leaving the
  // row blank.
  SelectModel<int>(
    title: '默认画质',
    leading: const Icon(Icons.video_settings_outlined),
    getSubtitle: () =>
        '当前画质：${VideoQuality.fromCode(Pref.defaultVideoQa).desc}',
    descOf: (value) => '当前画质：${VideoQuality.fromCode(value).desc}',
    value: () => Pref.defaultVideoQa,
    values: VideoQuality.values.map((e) => (e.code, e.desc)).toList(),
    onSelected: (_, value, setState) async {
      await GStorage.setting.put(SettingBoxKey.defaultVideoQa, value);
      setState();
    },
  ),
  SelectModel<int>(
    title: '蜂窝网络画质',
    leading: const Icon(Icons.video_settings_outlined),
    getSubtitle: () =>
        '当前画质：${VideoQuality.fromCode(Pref.defaultVideoQaCellular).desc}',
    descOf: (value) => '当前画质：${VideoQuality.fromCode(value).desc}',
    value: () => Pref.defaultVideoQaCellular,
    values: VideoQuality.values.map((e) => (e.code, e.desc)).toList(),
    onSelected: (_, value, setState) async {
      await GStorage.setting.put(SettingBoxKey.defaultVideoQaCellular, value);
      setState();
    },
  ),
  SelectModel<int>(
    title: '默认音质',
    leading: const Icon(Icons.music_video_outlined),
    getSubtitle: () =>
        '当前音质：${AudioQuality.fromCode(Pref.defaultAudioQa).desc}',
    descOf: (value) => '当前音质：${AudioQuality.fromCode(value).desc}',
    value: () => Pref.defaultAudioQa,
    values: AudioQuality.values.map((e) => (e.code, e.desc)).toList(),
    onSelected: (_, value, setState) async {
      await GStorage.setting.put(SettingBoxKey.defaultAudioQa, value);
      setState();
    },
  ),
  SelectModel<int>(
    title: '蜂窝网络音质',
    leading: const Icon(Icons.music_video_outlined),
    getSubtitle: () =>
        '当前音质：${AudioQuality.fromCode(Pref.defaultAudioQaCellular).desc}',
    descOf: (value) => '当前音质：${AudioQuality.fromCode(value).desc}',
    value: () => Pref.defaultAudioQaCellular,
    values: AudioQuality.values.map((e) => (e.code, e.desc)).toList(),
    onSelected: (_, value, setState) async {
      await GStorage.setting.put(SettingBoxKey.defaultAudioQaCellular, value);
      setState();
    },
  ),
  SelectModel<int>(
    title: '直播默认画质',
    leading: const Icon(Icons.video_settings_outlined),
    getSubtitle: () => '当前画质：${LiveQuality.fromCode(Pref.liveQuality).desc}',
    descOf: (value) => '当前画质：${LiveQuality.fromCode(value).desc}',
    value: () => Pref.liveQuality,
    values: LiveQuality.values.map((e) => (e.code, e.desc)).toList(),
    onSelected: (_, value, setState) async {
      await GStorage.setting.put(SettingBoxKey.liveQuality, value);
      setState();
    },
  ),
  SelectModel<int>(
    title: '蜂窝网络直播默认画质',
    leading: const Icon(Icons.video_settings_outlined),
    getSubtitle: () =>
        '当前画质：${LiveQuality.fromCode(Pref.liveQualityCellular).desc}',
    descOf: (value) => '当前画质：${LiveQuality.fromCode(value).desc}',
    value: () => Pref.liveQualityCellular,
    values: LiveQuality.values.map((e) => (e.code, e.desc)).toList(),
    onSelected: (_, value, setState) async {
      await GStorage.setting.put(SettingBoxKey.liveQualityCellular, value);
      setState();
    },
  ),
  const SwitchModel(
    title: '直播自动清晰度',
    subtitle: '卡顿时自动降低清晰度，稳定后尝试升回；手动选择的清晰度作为上限',
    leading: Icon(Icons.auto_awesome_outlined),
    setKey: SettingBoxKey.liveAutoQuality,
    defaultVal: true,
  ),
  NormalModel(
    title: '首选解码格式',
    leading: const Icon(Icons.movie_creation_outlined),
    getSubtitle: () =>
        '首选解码格式：${(Pref.preferCodecs.map((i) => i.name).join(","))}，请根据设备支持情况与需求调整',
    onTap: _showCodecsDialog,
    popoverBuilder: (context, close, setState) =>
        GlassOrderedMultiSelectPopover<VideoDecodeFormatType>(
          title: '首选解码格式',
          initValues: Pref.preferCodecs,
          values: {for (final e in VideoDecodeFormatType.values) e: e.name},
          close: close,
          onDone: (res) async {
            if (res.isEmpty) return;
            await GStorage.setting.put(
              SettingBoxKey.preferCodecs,
              res.map((i) => i.name).toList(),
            );
            setState();
          },
        ),
  ),
  NormalModel(
    title: '蜂窝网络首选解码格式',
    leading: const Icon(Icons.movie_creation_outlined),
    getSubtitle: () =>
        '首选解码格式：${(Pref.preferCodecsCellular.map((i) => i.name).join(","))}，请根据设备支持情况与需求调整',
    onTap: _showCellularCodecsDialog,
    popoverBuilder: (context, close, setState) =>
        GlassOrderedMultiSelectPopover<VideoDecodeFormatType>(
          title: '蜂窝网络首选解码格式',
          initValues: Pref.preferCodecsCellular,
          values: {for (final e in VideoDecodeFormatType.values) e: e.name},
          close: close,
          onDone: (res) async {
            if (res.isEmpty) return;
            await GStorage.setting.put(
              SettingBoxKey.preferCodecsCellular,
              res.map((i) => i.name).toList(),
            );
            setState();
          },
        ),
  ),
  if (kDebugMode || Platform.isAndroid)
    NormalModel(
      title: '音频输出设备',
      leading: const Icon(Icons.speaker_outlined),
      getSubtitle: () => '当前：${Pref.audioOutput}',
      onTap: _showAudioOutputDialog,
      popoverBuilder: (context, close, setState) =>
          GlassOrderedMultiSelectPopover<String>(
            title: '音频输出设备',
            initValues: Pref.audioOutput.split(','),
            values: {for (final e in AudioOutput.values) e.name: e.label},
            close: close,
            onDone: (res) async {
              if (res.isEmpty) return;
              await GStorage.setting.put(SettingBoxKey.audioOutput, res.join(','));
              setState();
            },
          ),
    ),
  NormalModel(
    title: '缓冲大小',
    leading: const Icon(Icons.storage_outlined),
    getSubtitle: () =>
        '当前：${Pref.bufferSize}MB。点播视频的前向和后向缓冲区大小（此选项即mpv的--demuxer-max-bytes，--demuxer-max-back-bytes）。直播流请设置下方的直播缓冲大小',
    onTap: _showBufferSizeDialog,
    popoverBuilder: (context, close, setState) => _decimalPopover(
      key: SettingBoxKey.bufferSize,
      defVal: Pref.bufferSize,
      title: '缓冲大小',
      suffix: 'MB',
      close: close,
      setState: setState,
    ),
  ),
  NormalModel(
    title: '缓冲时长',
    leading: const Icon(Icons.av_timer),
    getSubtitle: () =>
        '当前：${Pref.bufferSec}s。点播视频的实际缓冲为大小与时长二者的最小值（此选项即mpv的--cache-secs）。直播流该选项无效，请设置下方的直播缓冲时长',
    onTap: _showBufferSecDialog,
    popoverBuilder: (context, close, setState) => _decimalPopover(
      key: SettingBoxKey.bufferSec,
      defVal: Pref.bufferSec,
      title: '缓冲时长',
      suffix: 's',
      close: close,
      setState: setState,
    ),
  ),
  NormalModel(
    title: '直播缓冲大小',
    leading: const Icon(Icons.storage_outlined),
    getSubtitle: () =>
        '当前：${Pref.liveBufferSize > 0 ? '${Pref.liveBufferSize}MB' : '跟随缓冲大小（${(Pref.bufferSize * 2).toStringAsFixed(0)}MB）'}。仅对直播流生效，小于等于0时使用缓冲大小的2倍（此选项即mpv的--demuxer-max-bytes）',
    onTap: _showLiveBufferSizeDialog,
    popoverBuilder: (context, close, setState) => _decimalPopover(
      key: SettingBoxKey.liveBufferSize,
      defVal: Pref.liveBufferSize,
      title: '直播缓冲大小',
      suffix: 'MB',
      close: close,
      setState: setState,
    ),
  ),
  NormalModel(
    title: '直播缓冲时长',
    leading: const Icon(Icons.av_timer),
    getSubtitle: () =>
        '当前：${Pref.liveBufferSec > 0 ? '${Pref.liveBufferSec}s' : '不限制'}。仅对直播流生效，大于0时可限制直播缓冲时长以降低延迟（此选项即mpv的--cache-secs）',
    onTap: _showLiveBufferSecDialog,
    popoverBuilder: (context, close, setState) => _decimalPopover(
      key: SettingBoxKey.liveBufferSec,
      defVal: Pref.liveBufferSec,
      title: '直播缓冲时长',
      suffix: 's',
      close: close,
      setState: setState,
    ),
  ),
  NormalModel(
    title: '自动同步',
    leading: const Icon(Icons.sync_rounded),
    getSubtitle: () => '当前：${Pref.autosync}（此项即mpv的--autosync）',
    onTap: _showAutoSyncDialog,
    popoverBuilder: (context, close, setState) => GlassTextInputPopover(
      title: '自动同步',
      close: close,
      initialValue: Pref.autosync.toString(),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onConfirm: (value) => _saveAutoSync(value, setState),
    ),
  ),
  SelectModel<String>(
    title: '视频同步',
    leading: const Icon(Icons.view_timeline_outlined),
    getSubtitle: () => '当前：${Pref.videoSync}（此项即mpv的--video-sync）',
    descOf: (value) => '当前：$value（此项即mpv的--video-sync）',
    value: () => Pref.videoSync,
    values: const [
      'audio',
      'display-resample',
      'display-resample-vdrop',
      'display-resample-desync',
      'display-tempo',
      'display-vdrop',
      'display-adrop',
      'display-desync',
      'desync',
    ].map((e) => (e, e)).toList(),
    onSelected: (_, value, setState) async {
      await GStorage.setting.put(SettingBoxKey.videoSync, value);
      setState();
    },
  ),
  NormalModel(
    title: '硬解模式',
    leading: const Icon(Icons.memory_outlined),
    getSubtitle: () => '当前：${Pref.hardwareDecoding}（此项即mpv的--hwdec）',
    onTap: _showHwDecDialog,
    popoverBuilder: (context, close, setState) =>
        GlassOrderedMultiSelectPopover<String>(
          title: '硬解模式',
          initValues: Pref.hardwareDecoding.split(','),
          values: {
            for (final e in HwDecType.values) e.hwdec: '${e.hwdec}\n${e.desc}',
          },
          close: close,
          onDone: (res) async {
            if (res.isEmpty) return;
            await GStorage.setting.put(
              SettingBoxKey.hardwareDecoding,
              res.join(','),
            );
            setState();
          },
        ),
  ),
];

Future<void> _applyCdn(CDNService res, VoidCallback setState) async {
  VideoUtils.cdnService = res;
  await GStorage.setting.put(SettingBoxKey.CDNService, res.name);
  CdnSelector.onServiceSelected(res);
  setState();
}

Future<void> _showCDNDialog(BuildContext context, VoidCallback setState) async {
  final res = await showGlassDialog<CDNService>(
    context: context,
    builder: (context) => const CdnSelectDialog(),
  );
  if (res != null) await _applyCdn(res, setState);
}

Future<void> _saveLiveCdn(String value, VoidCallback setState) async {
  String? res = value;
  if (res.isEmpty) {
    res = null;
    await GStorage.setting.delete(SettingBoxKey.liveCdnUrl);
  } else {
    if (!res.startsWith('http')) {
      res = 'https://$res';
    }
    await GStorage.setting.put(SettingBoxKey.liveCdnUrl, res);
  }
  VideoUtils.liveCdnUrl = res;
  setState();
}

Future<void> _showLiveCDNDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassInputDialog(
    context: context,
    title: '直播 CDN Host',
    description: '留空或点击“自动选择”会按当前直播间线路测速并自动切换；指定 Host 后将固定使用该 CDN。',
    hintText: '例如 d1--cn-gotcha08.bilivideo.com',
    initialValue: Pref.liveCdnUrl ?? '',
    leadingActionText: '自动选择',
    onLeadingAction: () => _saveLiveCdn('', setState),
  );
  if (res != null) await _saveLiveCdn(res, setState);
}

Future<void> _showCodecsDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<List<VideoDecodeFormatType>>(
    context: context,
    builder: (context) => OrderedMultiSelectDialog<VideoDecodeFormatType>(
      title: const Text('首选解码格式'),
      initValues: Pref.preferCodecs,
      values: {for (final e in VideoDecodeFormatType.values) e: e.name},
    ),
  );
  if (res != null && res.isNotEmpty) {
    await GStorage.setting.put(
      SettingBoxKey.preferCodecs,
      res.map((i) => i.name).toList(),
    );
    setState();
  }
}

Future<void> _showCellularCodecsDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<List<VideoDecodeFormatType>>(
    context: context,
    builder: (context) => OrderedMultiSelectDialog<VideoDecodeFormatType>(
      title: const Text('蜂窝网络首选解码格式'),
      initValues: Pref.preferCodecsCellular,
      values: {for (final e in VideoDecodeFormatType.values) e: e.name},
    ),
  );
  if (res != null && res.isNotEmpty) {
    await GStorage.setting.put(
      SettingBoxKey.preferCodecsCellular,
      res.map((i) => i.name).toList(),
    );
    setState();
  }
}

Future<void> _showAudioOutputDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<List<String>>(
    context: context,
    builder: (context) => OrderedMultiSelectDialog<String>(
      title: const Text('音频输出设备'),
      initValues: Pref.audioOutput.split(','),
      values: {
        for (final e in AudioOutput.values) e.name: e.label,
      },
    ),
  );
  if (res != null && res.isNotEmpty) {
    await GStorage.setting.put(
      SettingBoxKey.audioOutput,
      res.join(','),
    );
    setState();
  }
}

Future<void> _showHwDecDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<List<String>>(
    context: context,
    builder: (context) => OrderedMultiSelectDialog<String>(
      title: const Text('硬解模式'),
      initValues: Pref.hardwareDecoding.split(','),
      values: {
        for (final e in HwDecType.values) e.hwdec: '${e.hwdec}\n${e.desc}',
      },
    ),
  );
  if (res != null && res.isNotEmpty) {
    await GStorage.setting.put(
      SettingBoxKey.hardwareDecoding,
      res.join(','),
    );
    setState();
  }
}

void _showAutoSyncDialog(BuildContext context, VoidCallback setState) {
  showGlassInputDialog(
    context: context,
    title: '自动同步',
    initialValue: Pref.autosync.toString(),
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    onConfirm: (value) => _saveAutoSync(value, setState),
  );
}

bool _saveAutoSync(String value, VoidCallback setState) {
  try {
    int.parse(value);
  } catch (e) {
    SmartDialog.showToast(e.toString());
    return false;
  }
  GStorage.setting.put(SettingBoxKey.autosync, value).whenComplete(setState);
  return true;
}

bool _saveDecimal(String key, String value, VoidCallback setState) {
  final double val;
  try {
    val = double.parse(value);
  } catch (e) {
    SmartDialog.showToast(e.toString());
    return false;
  }
  GStorage.setting.put(key, val).whenComplete(setState);
  return true;
}

void _showDecimalDialog(
  BuildContext context,
  VoidCallback setState, {
  required String key,
  required double defVal,
  required String title,
  required String? suffix,
}) {
  showGlassInputDialog(
    context: context,
    title: title,
    initialValue: (GStorage.setting.get(key) ?? defVal).toString(),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: FilteringText.decimal,
    suffixText: suffix,
    onConfirm: (value) => _saveDecimal(key, value, setState),
  );
}

GlassTextInputPopover _decimalPopover({
  required String key,
  required double defVal,
  required String title,
  required String? suffix,
  required VoidCallback close,
  required VoidCallback setState,
}) {
  return GlassTextInputPopover(
    title: title,
    close: close,
    initialValue: (GStorage.setting.get(key) ?? defVal).toString(),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: FilteringText.decimal,
    suffixText: suffix,
    onConfirm: (value) => _saveDecimal(key, value, setState),
  );
}

void _showBufferSizeDialog(BuildContext context, VoidCallback setState) =>
    _showDecimalDialog(
      context,
      setState,
      key: SettingBoxKey.bufferSize,
      defVal: Pref.bufferSize,
      title: '缓冲大小',
      suffix: 'MB',
    );

void _showBufferSecDialog(BuildContext context, VoidCallback setState) =>
    _showDecimalDialog(
      context,
      setState,
      key: SettingBoxKey.bufferSec,
      defVal: Pref.bufferSec,
      title: '缓冲时长',
      suffix: 's',
    );

void _showLiveBufferSizeDialog(BuildContext context, VoidCallback setState) =>
    _showDecimalDialog(
      context,
      setState,
      key: SettingBoxKey.liveBufferSize,
      defVal: Pref.liveBufferSize,
      title: '直播缓冲大小',
      suffix: 'MB',
    );

void _showLiveBufferSecDialog(BuildContext context, VoidCallback setState) =>
    _showDecimalDialog(
      context,
      setState,
      key: SettingBoxKey.liveBufferSec,
      defVal: Pref.liveBufferSec,
      title: '直播缓冲时长',
      suffix: 's',
    );

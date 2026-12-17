import 'dart:async';

import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/utils/sponsor_block_server.dart';
import 'package:dio/dio.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the 空降助手 server picker.
///
/// The known deployments are probed the moment the dialog opens, so the choice
/// is made against a live latency instead of a guess. Any other address can be
/// typed into the field at the bottom; it is probed on demand and validated
/// before it is returned.
///
/// Returns the chosen address in normalized form, `''` when [allowDisable] is
/// set and the user picked 不启用, or null when the dialog was dismissed.
Future<String?> showSponsorBlockServerPicker(
  BuildContext context, {
  required String current,
  bool allowDisable = false,
  TextStyle? titleStyle,
}) => showGlassDialog<String>(
  context: context,
  builder: (_) => _ServerPickerDialog(
    current: current,
    allowDisable: allowDisable,
    titleStyle: titleStyle,
  ),
);

/// The same picker, laid out for the settings popover that grows out of the
/// 服务器地址 row.
///
/// The probe and validation logic is shared with the dialog; only the surface
/// it is drawn on differs, so the two can never disagree about which
/// addresses are offered.
class SponsorBlockServerPickerPopover extends StatelessWidget {
  const SponsorBlockServerPickerPopover({
    super.key,
    required this.current,
    required this.onSelected,
    required this.close,
    this.allowDisable = false,
  });

  final String current;
  final bool allowDisable;
  final ValueChanged<String> onSelected;
  final VoidCallback close;

  @override
  Widget build(BuildContext context) {
    return _ServerPickerDialog(
      current: current,
      allowDisable: allowDisable,
      popover: true,
      onSelected: onSelected,
      close: close,
    );
  }
}

class _Preset {
  const _Preset(this.name, this.url);

  final String name;
  final String url;
}

/// Known deployments, probed when the dialog opens. The official server is
/// the default; the previous community deployment is kept as a choice.
const List<_Preset> _presets = [
  _Preset('官方（默认）', SponsorBlockApi.server),
  _Preset('官方备用', SponsorBlockApi.officialBackupServer),
  _Preset('旧版社区', SponsorBlockApi.communityServer),
];

enum _ProbeStatus { testing, ok, fail }

class _Probe {
  const _Probe(this.status, [this.ms = 0]);

  final _ProbeStatus status;
  final int ms;
}

class _ServerPickerDialog extends StatefulWidget {
  const _ServerPickerDialog({
    required this.current,
    required this.allowDisable,
    this.titleStyle,
    this.popover = false,
    this.onSelected,
    this.close,
  });

  final String current;
  final bool allowDisable;
  final TextStyle? titleStyle;

  /// Whether the picker is drawn inside a settings popover instead of a
  /// dialog.
  ///
  /// The sponsor page opens every row's control as a platter that grows out
  /// of the row, so this picker has to be able to live inside one; a dialog
  /// route would fade in over the page and read as a different kind of
  /// control.
  final bool popover;

  /// The chosen address, used in popover mode.
  final ValueChanged<String>? onSelected;

  /// Dismisses the popover, used in popover mode.
  final VoidCallback? close;

  @override
  State<_ServerPickerDialog> createState() => _ServerPickerDialogState();
}

class _ServerPickerDialogState extends State<_ServerPickerDialog> {
  static final _probeOptions = Options(
    receiveTimeout: const Duration(seconds: 6),
    sendTimeout: const Duration(seconds: 6),
    validateStatus: (_) => true,
  );

  late final TextEditingController _customController;
  final Map<String, _Probe> _probes = {};

  /// The address the dialog would return: a preset, a typed one, or `''` for
  /// 不启用. [current] is the normalized form of the stored setting.
  late String _selected;
  late bool _customSelected;

  @override
  void initState() {
    super.initState();
    final current = SponsorBlockServer.normalize(widget.current);
    final presetUrls = _presets.map((e) => SponsorBlockServer.normalize(e.url));
    _customSelected = current.isNotEmpty && !presetUrls.contains(current);
    _selected = current;
    _customController = TextEditingController(
      text: _customSelected ? current : '',
    );
    for (final url in presetUrls) {
      _probes[url] = const _Probe(_ProbeStatus.testing);
      _kickProbe(url);
    }
    if (_customSelected) {
      _probes[current] = const _Probe(_ProbeStatus.testing);
      _kickProbe(current);
    }
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  /// Asks one address whether it is ready, bounded by [_probeOptions] and a
  /// cancel timer so a black-holed host cannot hold the dialog for the whole
  /// 10 s connect timeout of the shared client.
  Future<_Probe> _runProbe(String base) async {
    final stopwatch = Stopwatch()..start();
    final cancelToken = CancelToken();
    final timer = Timer(const Duration(seconds: 6), cancelToken.cancel);
    try {
      final res = await Request().get(
        '$base/api/ready',
        options: _probeOptions,
        cancelToken: cancelToken,
      );
      stopwatch.stop();
      final data = res.data;
      // 官方服务器返回 200 纯文本 OK，社区服务器返回 {"ready": true}
      final ready =
          res.statusCode == 200 && (data is! Map || data['ready'] == true);
      return ready
          ? _Probe(_ProbeStatus.ok, stopwatch.elapsedMilliseconds)
          : const _Probe(_ProbeStatus.fail);
    } finally {
      timer.cancel();
    }
  }

  void _kickProbe(String url) {
    _runProbe(url).then((result) {
      if (mounted) {
        setState(() => _probes[url] = result);
      }
    });
  }

  void _startProbe(String url) {
    final key = SponsorBlockServer.normalize(url);
    if (key.isEmpty || _probes[key]?.status == _ProbeStatus.testing) {
      return;
    }
    setState(() => _probes[key] = const _Probe(_ProbeStatus.testing));
    _kickProbe(key);
  }

  void _confirm() {
    final value = _customSelected
        ? SponsorBlockServer.normalize(_customController.text)
        : _selected;
    if (value.isEmpty) {
      if (widget.allowDisable) {
        _finish('');
        return;
      }
      SmartDialog.showToast('请输入服务器地址');
      return;
    }
    if (!SponsorBlockServer.isValid(value)) {
      SmartDialog.showToast('地址需以 http:// 或 https:// 开头');
      return;
    }
    _finish(value);
  }

  /// Returns the chosen address, either as a dialog result or to the row that
  /// grew the popover.
  void _finish(String value) {
    if (widget.popover) {
      widget.onSelected?.call(value);
      widget.close?.call();
    } else {
      Navigator.pop(context, value);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.popover) {
      return GlassDialogBody(
        title: '服务器地址',
        onCancel: widget.close,
        onConfirm: _confirm,
        child: _body(context, glass: true),
      );
    }
    return GlassAdaptive(
      material: _materialDialog,
      glass: _glassDialog,
    );
  }

  Widget _materialDialog(BuildContext context) {
    final theme = Theme.of(context);
    return GlassAlertDialog(
      title: Text('服务器地址', style: widget.titleStyle),
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      content: _body(context, glass: false),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            '取消',
            style: TextStyle(color: theme.colorScheme.outline),
          ),
        ),
        TextButton(onPressed: _confirm, child: const Text('确定')),
      ],
    );
  }

  Widget _glassDialog(BuildContext context) {
    return GlassAlertDialog(
      constraints: const BoxConstraints.tightFor(
        width: GlassOverlayMetrics.popoverWidth,
      ),
      contentPadding: EdgeInsets.zero,
      content: GlassDialogBody(
        title: '服务器地址',
        onCancel: () => Navigator.pop(context),
        onConfirm: _confirm,
        child: _body(context, glass: true),
      ),
    );
  }

  Widget _body(BuildContext context, {required bool glass}) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 420),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.allowDisable) _disabledRow(context, glass: glass),
            for (final preset in _presets)
              _serverRow(
                context,
                glass: glass,
                name: preset.name,
                url: SponsorBlockServer.normalize(preset.url),
              ),
            if (glass)
              const SizedBox(height: 4)
            else
              const Divider(height: 20),
            _customField(context, glass: glass),
          ],
        ),
      ),
    );
  }

  Widget _serverRow(
    BuildContext context, {
    required bool glass,
    required String name,
    required String url,
  }) {
    final theme = Theme.of(context);
    final selected = !_customSelected && _selected == url;
    void onTap() => setState(() {
      _customSelected = false;
      _selected = url;
      _customController.clear();
    });
    if (glass) {
      return SettingOverlayRow(
        title: name,
        // A self-hosted address is longer than the row; let it wrap so the
        // user can still tell two servers apart.
        subtitleWidget: Text(url),
        icon: selected
            ? Icon(
                Icons.check,
                size: GlassOverlayMetrics.checkSize,
                color: theme.colorScheme.primary,
              )
            : const SizedBox(width: GlassOverlayMetrics.checkSize),
        trailing: _probeChip(context, url),
        onTap: onTap,
      );
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      onTap: onTap,
      leading: Icon(
        selected ? Icons.check_circle : Icons.circle_outlined,
        size: 20,
        color: selected
            ? theme.colorScheme.primary
            : theme.colorScheme.outline,
      ),
      title: Text(name),
      subtitle: Text(
        url,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
      ),
      trailing: _probeChip(context, url),
    );
  }

  Widget _disabledRow(BuildContext context, {required bool glass}) {
    final theme = Theme.of(context);
    final selected = !_customSelected && _selected.isEmpty;
    void onTap() => setState(() {
      _customSelected = false;
      _selected = '';
      _customController.clear();
    });
    if (glass) {
      return SettingOverlayRow(
        title: '不启用',
        subtitle: '只使用主服务器',
        icon: selected
            ? Icon(
                Icons.check,
                size: GlassOverlayMetrics.checkSize,
                color: theme.colorScheme.primary,
              )
            : const SizedBox(width: GlassOverlayMetrics.checkSize),
        onTap: onTap,
      );
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      onTap: onTap,
      leading: Icon(
        selected ? Icons.check_circle : Icons.circle_outlined,
        size: 20,
        color: selected
            ? theme.colorScheme.primary
            : theme.colorScheme.outline,
      ),
      title: const Text('不启用'),
      subtitle: Text(
        '只使用主服务器',
        style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
      ),
    );
  }

  Widget _customField(BuildContext context, {required bool glass}) {
    final theme = Theme.of(context);
    final typed = SponsorBlockServer.normalize(_customController.text);
    void onChanged(String text) {
      final value = SponsorBlockServer.normalize(text);
      setState(() {
        _customSelected = true;
        if (value.isNotEmpty) {
          _selected = value;
        }
      });
    }

    void onSubmitted(String text) {
      final value = SponsorBlockServer.normalize(text);
      if (value.isNotEmpty) {
        _startProbe(value);
      }
    }

    if (glass) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _customSelected ? Icons.check : Icons.circle_outlined,
                  size: GlassOverlayMetrics.checkSize,
                  color: _customSelected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline,
                ),
                const SizedBox(width: GlassOverlayMetrics.iconGap),
                const Text(
                  '自定义',
                  style: TextStyle(fontSize: GlassOverlayMetrics.titleSize),
                ),
                const Spacer(),
                if (typed.isNotEmpty) _probeChip(context, typed),
              ],
            ),
            const SizedBox(height: 8),
            GlassTextField(
              controller: _customController,
              hintText: 'https://example.com/community',
              keyboardType: TextInputType.url,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              _customSelected ? Icons.check_circle : Icons.circle_outlined,
              size: 20,
              color: _customSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outline,
            ),
            const SizedBox(width: 16),
            Text('自定义', style: theme.textTheme.titleSmall),
            const Spacer(),
            if (typed.isNotEmpty) _probeChip(context, typed),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _customController,
          keyboardType: TextInputType.url,
          style: const TextStyle(fontSize: 13),
          decoration: const InputDecoration(
            isDense: true,
            hintText: 'https://example.com/community',
            border: OutlineInputBorder(),
          ),
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        ),
      ],
    );
  }

  Widget _probeChip(BuildContext context, String url) {
    final theme = Theme.of(context);
    final probe = _probes[url];
    if (probe == null) {
      return _probeButton(context, url, '测试', null);
    }
    switch (probe.status) {
      case _ProbeStatus.testing:
        return const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      case _ProbeStatus.ok:
        return _probeButton(
          context,
          url,
          '${probe.ms} ms',
          theme.colorScheme.primary,
        );
      case _ProbeStatus.fail:
        return _probeButton(
          context,
          url,
          '不可用',
          theme.colorScheme.error,
        );
    }
  }

  Widget _probeButton(
    BuildContext context,
    String url,
    String label,
    Color? color,
  ) {
    return TextButton(
      onPressed: () => _startProbe(url),
      style: TextButton.styleFrom(
        minimumSize: Size.zero,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: color,
      ),
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }
}

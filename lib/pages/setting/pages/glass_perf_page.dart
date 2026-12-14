import 'dart:async' show Timer;
import 'dart:ui' show FontFeature;

import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/pages/setting/widgets/settings_group.dart';
import 'package:PiliPlus/utils/glass_perf_probe.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Step 0 of `docs/glass-performance-plan.md`: read-only frame statistics.
///
/// Only reachable from a debug or profile build — the settings row that opens
/// it is hidden in release, and the probe itself registers nothing there.
class GlassPerfPage extends StatefulWidget {
  const GlassPerfPage({super.key});

  @override
  State<GlassPerfPage> createState() => _GlassPerfPageState();
}

class _GlassPerfPageState extends State<GlassPerfPage> {
  late final Timer _timer;
  late GlassPerfSnapshot _snapshot = GlassPerfProbe.snapshot();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) {
        setState(() => _snapshot = GlassPerfProbe.snapshot());
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  void _toggle() {
    if (GlassPerfProbe.isRunning) {
      GlassPerfProbe.stop();
    } else {
      GlassPerfProbe.start();
    }
    setState(() {});
  }

  void _reset() {
    GlassPerfProbe.reset();
    setState(() => _snapshot = GlassPerfProbe.snapshot());
  }

  void _copy() {
    Utils.copyText(_snapshot.report, needToast: false);
    SmartDialog.showToast('已复制');
  }

  static String _ms(double value) => '${value.toStringAsFixed(1)} ms';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final snapshot = _snapshot;
    final overBudgetColor = snapshot.overBudgetRatio > .05
        ? theme.colorScheme.error
        : null;
    return GlassPageBackground(
      child: Scaffold(
        appBar: AppBar(title: const Text('玻璃性能诊断')),
        body: ListView(
          padding: EdgeInsets.only(
            left: 12,
            right: 12,
            top: 8,
            bottom: padding.bottom + 100,
          ),
          children: [
            _sectionTitle(theme, '概览'),
            _card([
              _metric(
                theme,
                '状态',
                GlassPerfProbe.isRunning ? '记录中' : '已停止',
              ),
              _metric(
                theme,
                '窗口帧数',
                '${snapshot.frames} / ${GlassPerfProbe.capacity}',
              ),
              _metric(theme, '玻璃面数量', '${snapshot.glassCount}'),
              _metric(
                theme,
                '玻璃总面积',
                '${(snapshot.glassPhysicalArea / 10000).toStringAsFixed(1)} 万像素',
              ),
              _metric(
                theme,
                '超 8.3ms 比例',
                '${snapshot.overBudget} 帧 '
                    '(${(snapshot.overBudgetRatio * 100).toStringAsFixed(1)}%)',
                color: overBudgetColor,
              ),
            ]),
            _sectionTitle(theme, '帧时间'),
            _card([
              _metric(theme, 'UI P50 / P90 / P99', [
                _ms(snapshot.uiP50),
                _ms(snapshot.uiP90),
                _ms(snapshot.uiP99),
              ].join(' / ')),
              _metric(theme, 'Raster P50 / P90 / P99', [
                _ms(snapshot.rasterP50),
                _ms(snapshot.rasterP90),
                _ms(snapshot.rasterP99),
              ].join(' / ')),
              _metric(theme, '最慢 Raster 帧', _ms(snapshot.rasterMax)),
            ]),
            _sectionTitle(theme, '操作'),
            _card([
              Row(
                mainAxisAlignment: .end,
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: _copy,
                    child: const Text('复制'),
                  ),
                  OutlinedButton(
                    onPressed: _reset,
                    child: const Text('重置'),
                  ),
                  FilledButton.tonal(
                    onPressed: _toggle,
                    child: Text(GlassPerfProbe.isRunning ? '停止' : '开始'),
                  ),
                ],
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(left: 14, right: 14, top: 10),
              child: Text(
                '只在 debug/profile 构建里记录, release 构建不注册回调, 没有任何开销.\n'
                '窗口保留最近 ${GlassPerfProbe.capacity} 帧, 120Hz 下约 15 秒. '
                'profile 构建每 2 秒把同样的数据打到 logcat (过滤 GlassPerf), '
                '场景可以原地测; 在本页读数时页面自身的帧也计入窗口, '
                '测场景前先点「重置」, 做完后尽快回到本页.\n'
                '场景: 首页滚动 10s / 设置页滚动 10s / 连续开关弹层 20 次 / '
                '连续 push/pop 20 次 / 视频页打开底部面板.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 14, top: 16, bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: .w600,
          color: theme.colorScheme.outline,
        ),
      ),
    );
  }

  Widget _metric(
    ThemeData theme,
    String label,
    String value, {
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: .w600,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(List<Widget> contents) {
    const padding = EdgeInsets.all(12);
    return SettingsGroup(
      padding: padding,
      fallback: Card(
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: .stretch,
            children: contents,
          ),
        ),
      ),
      children: contents,
    );
  }
}

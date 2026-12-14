import 'dart:async' show Timer;
import 'dart:collection' show ListQueue;
import 'dart:ui' show FrameTiming;

import 'package:flutter/foundation.dart'
    show debugPrint, kProfileMode, kReleaseMode;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassSurfaceStats;

/// Rolling frame-time statistics for the glass work, shown on the
/// 玻璃性能诊断 page (step 0 of `docs/glass-performance-plan.md`).
///
/// Debug/profile only: [start] is a no-op in release builds, so a shipped app
/// never registers a timings callback and pays nothing for this file.
///
/// The probe keeps the last [capacity] frames — 15 s at 120 Hz — so a scenario
/// (scroll, popover, page transition) can be measured by resetting, running
/// it, then coming back to the page and reading the numbers. In profile
/// builds the same report is printed to logcat every [logInterval] instead,
/// so a scenario can be measured without navigating away from it.
abstract final class GlassPerfProbe {
  GlassPerfProbe._();

  /// Frames kept in the rolling window: 15 s at 120 Hz, 30 s at 60 Hz.
  static const int capacity = 1800;

  /// How often profile builds print the report to logcat.
  static const Duration logInterval = Duration(seconds: 2);

  /// 120 Hz frame budget — the display's default auto mode.
  static const Duration rasterBudget = Duration(microseconds: 8333);

  static final ListQueue<FrameTiming> _timings = ListQueue<FrameTiming>(
    capacity,
  );
  static bool _running = false;
  static Timer? _logTimer;

  /// Whether this build can measure at all (debug or profile).
  static bool get isAvailable => !kReleaseMode;

  /// Whether frame timings are currently being recorded.
  static bool get isRunning => _running;

  /// Frames currently held in the rolling window.
  static int get frameCount => _timings.length;

  /// Starts recording. Safe to call more than once; a no-op in release.
  static void start() {
    if (kReleaseMode || _running) return;
    _running = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    if (kProfileMode) {
      _logTimer ??= Timer.periodic(logInterval, (_) {
        if (_timings.isEmpty) return;
        debugPrint('[GlassPerf] ${snapshot().report}');
      });
    }
  }

  /// Stops recording. The window keeps whatever was recorded until [reset].
  static void stop() {
    if (!_running) return;
    _running = false;
    _logTimer?.cancel();
    _logTimer = null;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }

  /// Clears the rolling window.
  static void reset() => _timings.clear();

  static void _onTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      if (_timings.length >= capacity) {
        _timings.removeFirst();
      }
      _timings.addLast(timing);
    }
  }

  /// Computes the current window's statistics. Call at most a few times per
  /// second — it sorts the window.
  static GlassPerfSnapshot snapshot() {
    final ui = <int>[];
    final raster = <int>[];
    var overBudget = 0;
    var rasterMax = 0;
    for (final timing in _timings) {
      final uiMicros = timing.buildDuration.inMicroseconds;
      final rasterMicros = timing.rasterDuration.inMicroseconds;
      ui.add(uiMicros);
      raster.add(rasterMicros);
      if (rasterMicros > rasterBudget.inMicroseconds) overBudget++;
      if (rasterMicros > rasterMax) rasterMax = rasterMicros;
    }
    ui.sort();
    raster.sort();
    final views = WidgetsBinding.instance.platformDispatcher.views;
    return GlassPerfSnapshot(
      frames: ui.length,
      uiP50: _percentileMs(ui, 50),
      uiP90: _percentileMs(ui, 90),
      uiP99: _percentileMs(ui, 99),
      rasterP50: _percentileMs(raster, 50),
      rasterP90: _percentileMs(raster, 90),
      rasterP99: _percentileMs(raster, 99),
      rasterMax: rasterMax / 1000,
      overBudget: overBudget,
      glassCount: GlassSurfaceStats.count,
      glassArea: GlassSurfaceStats.area,
      devicePixelRatio: views.isEmpty ? 1.0 : views.first.devicePixelRatio,
    );
  }

  /// Nearest-rank percentile of a sorted microsecond list, in milliseconds.
  static double _percentileMs(List<int> sortedMicros, int percentile) {
    if (sortedMicros.isEmpty) return 0;
    final index = ((sortedMicros.length - 1) * percentile / 100).round();
    return sortedMicros[index] / 1000;
  }
}

/// One reading of the probe window.
class GlassPerfSnapshot {
  const GlassPerfSnapshot({
    required this.frames,
    required this.uiP50,
    required this.uiP90,
    required this.uiP99,
    required this.rasterP50,
    required this.rasterP90,
    required this.rasterP99,
    required this.rasterMax,
    required this.overBudget,
    required this.glassCount,
    required this.glassArea,
    required this.devicePixelRatio,
  });

  /// Frames in the window.
  final int frames;

  /// UI-thread build time, milliseconds.
  final double uiP50;
  final double uiP90;
  final double uiP99;

  /// Raster time, milliseconds.
  final double rasterP50;
  final double rasterP90;
  final double rasterP99;

  /// Slowest raster frame in the window, milliseconds.
  final double rasterMax;

  /// Frames whose raster time exceeded [GlassPerfProbe.rasterBudget].
  final int overBudget;

  /// Glass surfaces pushing a backdrop layer right now.
  final int glassCount;

  /// Their total area, in logical pixels squared.
  final double glassArea;

  final double devicePixelRatio;

  /// Total glass area in physical pixels, the unit the plan's estimates use.
  double get glassPhysicalArea =>
      glassArea * devicePixelRatio * devicePixelRatio;

  /// Share of frames over the 120 Hz raster budget, 0..1.
  double get overBudgetRatio => frames == 0 ? 0 : overBudget / frames;

  /// One-line summary for the clipboard.
  String get report =>
      'frames=$frames '
      'ui(p50/p90/p99)=${uiP50.toStringAsFixed(1)}/'
      '${uiP90.toStringAsFixed(1)}/${uiP99.toStringAsFixed(1)}ms '
      'raster(p50/p90/p99)=${rasterP50.toStringAsFixed(1)}/'
      '${rasterP90.toStringAsFixed(1)}/${rasterP99.toStringAsFixed(1)}ms '
      'rasterMax=${rasterMax.toStringAsFixed(1)}ms '
      'over8.3ms=$overBudget(${(overBudgetRatio * 100).toStringAsFixed(1)}%) '
      'glass=$glassCount '
      'area=${(glassPhysicalArea / 10000).toStringAsFixed(1)}万px';
}

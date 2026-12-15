import 'dart:convert' show jsonEncode;
import 'dart:io';

import 'package:PiliPlus/utils/json_file_handler.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:catcher_2/utils/log_printer.dart';
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

final logger = Logger(
  filter: ProductionFilter(),
  printer: PrettyLogPrinter(
    dateTimeFormat: PrettyLogPrinter.toEncodableFallback,
  ),
  level: kDebugMode ? .trace : .warning,
);

abstract final class LoggerUtils {
  static File? _logFile;
  static File? _networkLogFile;
  static const int _networkLogLimit = 60;
  static Future<void> _networkQueue = Future.value();

  static Future<File> getLogsPath() async {
    if (_logFile != null) return _logFile!;

    String dir = (await getApplicationDocumentsDirectory()).path;
    final String filename = p.join(dir, '.pili_logs.json');
    final File file = File(filename);
    if (!file.existsSync()) {
      await file.create(recursive: true);
    }
    return _logFile = file;
  }

  /// Bounded structured log for network diagnostics such as CDN probes.
  ///
  /// Entries use the same JSON shape as Catcher reports so the existing log
  /// page can display and export them without a separate viewer.
  static Future<File> getNetworkLogsPath() async {
    if (_networkLogFile != null) return _networkLogFile!;

    String dir = (await getApplicationDocumentsDirectory()).path;
    final String filename = p.join(dir, '.pili_network_logs.json');
    final File file = File(filename);
    if (!file.existsSync()) {
      await file.create(recursive: true);
    }
    return _networkLogFile = file;
  }

  static Future<void> appendNetworkLog(
    String message, {
    String source = 'Network',
    DateTime? time,
  }) {
    if (!Pref.enableLog) return Future.value();
    final stamp = time ?? DateTime.now();
    final next = _networkQueue.then((_) async {
      try {
        final file = await getNetworkLogsPath();
        final entry = jsonEncode({
          'error': message,
          'dateTime': stamp.toIso8601String(),
          'customParameters': {'source': source},
        });
        await file.writeAsString(
          '$entry\n',
          mode: FileMode.append,
          flush: true,
        );
        final lines = await file.readAsLines();
        if (lines.length > _networkLogLimit) {
          final kept = lines.sublist(lines.length - _networkLogLimit);
          await file.writeAsString('${kept.join('\n')}\n', flush: true);
        }
      } catch (_) {
        // Diagnostics must never affect network behavior.
      }
    });
    _networkQueue = next;
    return next;
  }

  static Future<bool> clearLogs() async {
    try {
      if (Pref.enableLog) {
        await JsonFileHandler.add(
          (raf) => raf.setPosition(0).then((raf) => raf.truncate(0)),
        );
      } else {
        final file = await getLogsPath();
        await file.writeAsBytes(const [], flush: true);
      }
      await _networkQueue.then((_) async {
        final networkFile = await getNetworkLogsPath();
        await networkFile.writeAsBytes(const [], flush: true);
      });
    } catch (e) {
      // if (kDebugMode) debugPrint('Error clearing file: $e');
      return false;
    }
    return true;
  }
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

// 文件格式常量放在顶层，后台 isolate 的建库函数与类共用。
const _magic = 'PPDB';
const _formatVersion = 1;
const _headerSize = 16;
const _recordSize = 32;

/// 本地空降片段数据库。
///
/// 将社区公开的 CSV 快照转换为按 (bvid, cid) 排序的定长二进制索引，
/// 查询时通过二分查找直接定位记录，不需要把整份数据加载进内存。
///
/// 文件格式（小端序）：
/// - 头部 16 字节：magic(4) + 格式版本(4) + 记录数(4) + 保留(4)
/// - 每条记录 32 字节：
///   bvidKey(8) + cid(8) + 起始毫秒(4) + 结束毫秒(4) + 分类(1) + 保留(7)
class LocalSegmentDatabase {
  LocalSegmentDatabase._();

  static final instance = LocalSegmentDatabase._();

  /// 社区公开快照，数据许可 CC BY-NC-SA 4.0。
  ///
  /// 仓库以 `data-YYYY-MM-DD` 的标签持续发布快照，所以更新时先问一次 GitHub
  /// API，取最新的数据标签；查询失败（离线、限流、接口不可达）时回退到内置
  /// 的这一份，保证没有网络也能导入。
  static const fallbackSnapshotVersion = '2026-12-12';
  static const fallbackSnapshotUrl =
      'https://github.com/yingluom/BilibiliSponsorBlock/releases/download/'
      'data-2026-12-12/public-skip-segments-2026-12-12.zip';
  static const snapshotLicense = '数据来源：小电视空降助手社区快照（CC BY-NC-SA 4.0）';

  static const _repo = 'yingluom/BilibiliSponsorBlock';
  static final _dataTag = RegExp(r'^data-(\d{4}-\d{2}-\d{2})$');

  Future<Directory> _dir() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}/sponsor_block');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _dataFile() async => File('${(await _dir()).path}/segments.bin');

  Future<File> _metaFile() async => File('${(await _dir()).path}/meta.json');

  Future<LocalSegmentDbStatus?> status() async {
    try {
      final meta = await _metaFile();
      if (!await meta.exists()) return null;
      if (!await (await _dataFile()).exists()) return null;
      final json = jsonDecode(await meta.readAsString());
      if (json is! Map) return null;
      return LocalSegmentDbStatus(
        version: json['version'] as String? ?? '',
        count: (json['count'] as num?)?.toInt() ?? 0,
        videos: (json['videos'] as num?)?.toInt() ?? 0,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['updatedAt'] as num?)?.toInt() ?? 0,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// 查询某个视频的本地片段，未导入或没有记录时返回 null。
  Future<List<SegmentItemModel>?> query(String bvid, int cid) async {
    try {
      final key = _packBvid(bvid);
      if (key == null) return null;
      final file = await _dataFile();
      if (!await file.exists()) return null;
      final raf = await file.open();
      try {
        await raf.setPosition(0);
        final header = await raf.read(_headerSize);
        if (header.length < _headerSize ||
            String.fromCharCodes(header, 0, 4) != _magic ||
            ByteData.sublistView(header).getUint32(4, Endian.little) !=
                _formatVersion) {
          return null;
        }
        final length = await raf.length();
        if (length < _headerSize + _recordSize) return null;
        final count = (length - _headerSize) ~/ _recordSize;
        var lo = 0;
        var hi = count;
        while (lo < hi) {
          final mid = (lo + hi) >> 1;
          final record = await _readRecord(raf, mid);
          if (record.key < key ||
              (record.key == key && record.cid < cid)) {
            lo = mid + 1;
          } else {
            hi = mid;
          }
        }
        final result = <SegmentItemModel>[];
        var index = lo;
        while (index < count) {
          final record = await _readRecord(raf, index);
          if (record.key != key || record.cid != cid) break;
          result.add(
            SegmentItemModel(
              category: SegmentType.values[record.category].name,
              segment: [record.start, record.end],
              uuid: '',
            ),
          );
          index++;
        }
        return result.isEmpty ? null : result;
      } finally {
        await raf.close();
      }
    } catch (_) {
      return null;
    }
  }

  /// 下载快照并导入为本地索引。
  Future<LocalSegmentDbStatus> downloadAndImport({
    void Function(int received, int total)? onProgress,
    void Function()? onImportStart,
  }) async {
    final dio = Dio(
      BaseOptions(
        followRedirects: true,
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(minutes: 5),
      ),
    );
    final (version, url) = await _resolveSnapshot(dio);
    final res = await dio.get<List<int>>(url, onReceiveProgress: onProgress);
    final bytes = res.data;
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('快照下载失败');
    }

    onImportStart?.call();

    final dir = await _dir();
    final tmpPath = '${dir.path}/segments.bin.tmp';
    final result = await compute(
      _buildIndex,
      (Uint8List.fromList(bytes), tmpPath),
    );

    final tmp = File(tmpPath);
    final target = File('${dir.path}/segments.bin');
    if (await target.exists()) {
      await target.delete();
    }
    await tmp.rename(target.path);

    final status = LocalSegmentDbStatus(
      version: version,
      count: result.count,
      videos: result.videos,
      updatedAt: DateTime.now(),
    );
    await (await _metaFile()).writeAsString(
      jsonEncode({
        'version': status.version,
        'count': status.count,
        'videos': status.videos,
        'updatedAt': status.updatedAt.millisecondsSinceEpoch,
      }),
    );
    return status;
  }

  /// 最新快照的 (版本, 下载地址)。
  ///
  /// 一次 API 调用就能拿到全部发布记录，取标签最新的 `data-*` 条目，再取其中
  /// 的 zip 资产地址；因此数据更新不再需要跟着发版。
  Future<(String, String)> _resolveSnapshot(Dio dio) async {
    try {
      final res = await dio.get<List<dynamic>>(
        'https://api.github.com/repos/$_repo/releases',
        queryParameters: {'per_page': 30},
        options: Options(
          // BaseOptions 要的是字节流（zip），这里单独要 JSON。
          responseType: ResponseType.json,
          headers: const {
            'user-agent': 'PiliPlus',
            'accept': 'application/vnd.github+json',
          },
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      final releases = res.data;
      if (releases != null) {
        String? bestDate;
        String? bestUrl;
        for (final release in releases) {
          if (release is! Map) continue;
          final tag = release['tag_name'];
          if (tag is! String) continue;
          final match = _dataTag.firstMatch(tag);
          if (match == null) continue;
          final date = match.group(1)!;
          if (bestDate != null && date.compareTo(bestDate) <= 0) continue;
          final assets = release['assets'];
          if (assets is! List) continue;
          for (final asset in assets) {
            if (asset is! Map) continue;
            final name = asset['name'];
            final url = asset['browser_download_url'];
            if (name is String && name.endsWith('.zip') && url is String) {
              bestDate = date;
              bestUrl = url;
              break;
            }
          }
        }
        if (bestDate != null && bestUrl != null) return (bestDate, bestUrl);
      }
    } catch (_) {
      // 离线、限流或接口不可达：用内置快照。
    }
    return (fallbackSnapshotVersion, fallbackSnapshotUrl);
  }

  Future<void> delete() async {
    final data = await _dataFile();
    if (await data.exists()) {
      await data.delete();
    }
    final meta = await _metaFile();
    if (await meta.exists()) {
      await meta.delete();
    }
  }

  Future<_Record> _readRecord(RandomAccessFile raf, int index) async {
    await raf.setPosition(_headerSize + index * _recordSize);
    final bytes = await raf.read(_recordSize);
    final data = ByteData.sublistView(bytes);
    return _Record(
      key: data.getUint64(0, Endian.little),
      cid: data.getUint64(8, Endian.little),
      start: data.getUint32(16, Endian.little),
      end: data.getUint32(20, Endian.little),
      category: data.getUint8(24),
    );
  }
}

class _Record {
  const _Record({
    required this.key,
    required this.cid,
    required this.start,
    required this.end,
    required this.category,
  });

  final int key;
  final int cid;
  final int start;
  final int end;
  final int category;
}

class LocalSegmentDbStatus {
  const LocalSegmentDbStatus({
    required this.version,
    required this.count,
    required this.videos,
    required this.updatedAt,
  });

  final String version;
  final int count;
  final int videos;
  final DateTime updatedAt;
}

class _ImportResult {
  const _ImportResult(this.count, this.videos);

  final int count;
  final int videos;
}

/// 把 bvid 的 10 位 base62 尾串打包成整数。
///
/// 字符按 ASCII 顺序映射（0-9 < A-Z < a-z），等长字符串的字典序
/// 与打包后的整数序一致，因此可以直接按整数排序和二分查找。
int? _packBvid(String bvid) {
  if (bvid.length != 12 || !bvid.startsWith('BV')) return null;
  var value = 0;
  for (var i = 2; i < 12; i++) {
    final code = bvid.codeUnitAt(i);
    final int digit;
    if (code >= 0x30 && code <= 0x39) {
      digit = code - 0x30;
    } else if (code >= 0x41 && code <= 0x5A) {
      digit = code - 0x41 + 10;
    } else if (code >= 0x61 && code <= 0x7A) {
      digit = code - 0x61 + 36;
    } else {
      return null;
    }
    value = value * 62 + digit;
  }
  return value;
}

int _categoryIndex(String name) {
  for (var i = 0; i < SegmentType.values.length; i++) {
    if (SegmentType.values[i].name == name) return i;
  }
  return -1;
}

/// 在后台 isolate 中解析快照并写出二进制索引。
Future<_ImportResult> _buildIndex((Uint8List, String) args) async {
  final (zipBytes, outPath) = args;
  final archive = ZipDecoder().decodeBytes(zipBytes);
  ArchiveFile? csv;
  for (final file in archive.files) {
    if (file.isFile && file.name.toLowerCase().endsWith('.csv')) {
      csv = file;
      break;
    }
  }
  if (csv == null) {
    throw const FormatException('快照中缺少 CSV 文件');
  }
  final bytes = csv.readBytes();
  if (bytes == null) {
    throw const FormatException('快照 CSV 读取失败');
  }

  final rows = <(int, int, int, int, int)>[];
  var lineNo = 0;
  await for (final line
      in Stream<List<int>>.value(
        bytes,
      ).transform(const Utf8Decoder(allowMalformed: true)).transform(
        const LineSplitter(),
      )) {
    lineNo++;
    if (lineNo == 1 || line.isEmpty) continue;
    final parts = line.split(',');
    if (parts.length < 5) continue;
    final key = _packBvid(parts[0]);
    if (key == null) continue;
    final cid = int.tryParse(parts[1]);
    final start = double.tryParse(parts[2]);
    final end = double.tryParse(parts[3]);
    final category = _categoryIndex(parts[4]);
    if (cid == null || start == null || end == null || category < 0) {
      continue;
    }
    final startMs = (start * 1000).round();
    final endMs = (end * 1000).round();
    if (endMs <= startMs || startMs < 0) continue;
    rows.add((key, cid, startMs, endMs, category));
  }

  rows.sort((a, b) {
    var result = a.$1.compareTo(b.$1);
    if (result != 0) return result;
    result = a.$2.compareTo(b.$2);
    if (result != 0) return result;
    return a.$3.compareTo(b.$3);
  });

  // 去重并统计视频数
  final unique = <(int, int, int, int, int)>[];
  var videos = 0;
  (int, int)? lastVideo;
  for (final row in rows) {
    if (unique.isNotEmpty) {
      final prev = unique.last;
      if (prev.$1 == row.$1 &&
          prev.$2 == row.$2 &&
          prev.$3 == row.$3 &&
          prev.$4 == row.$4 &&
          prev.$5 == row.$5) {
        continue;
      }
    }
    final video = (row.$1, row.$2);
    if (lastVideo != video) {
      lastVideo = video;
      videos++;
    }
    unique.add(row);
  }

  final buffer = Uint8List(_headerSize + unique.length * _recordSize);
  buffer.setRange(0, 4, ascii.encode(_magic));
  final data = ByteData.sublistView(buffer);
  data.setUint32(4, _formatVersion, Endian.little);
  data.setUint32(8, unique.length, Endian.little);
  for (var i = 0; i < unique.length; i++) {
    final row = unique[i];
    final offset = _headerSize + i * _recordSize;
    data.setUint64(offset, row.$1, Endian.little);
    data.setUint64(offset + 8, row.$2, Endian.little);
    data.setUint32(offset + 16, row.$3, Endian.little);
    data.setUint32(offset + 20, row.$4, Endian.little);
    data.setUint8(offset + 24, row.$5);
  }
  await File(outPath).writeAsBytes(buffer, flush: true);
  return _ImportResult(unique.length, videos);
}

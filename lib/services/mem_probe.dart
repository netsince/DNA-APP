import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 内存探针：仅在 `DNA_MEM_LOG=1` 时启用。
///
/// 启动阶段每 500ms 采一次（前 20 秒），之后每 5 秒一次，写入
/// `%TEMP%\dna_mem.log`：RSS / Dart 堆 / 图片缓存。平时零开销。
class MemProbe {
  MemProbe._();

  static File? _file;

  static void startIfRequested() {
    if (kIsWeb || Platform.environment['DNA_MEM_LOG'] != '1') return;
    final File file = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}dna_mem.log',
    );
    _file = file;
    try {
      file.writeAsStringSync('--- session ${DateTime.now()} ---\n');
    } catch (_) {}

    int fast = 0;
    Timer.periodic(const Duration(milliseconds: 500), (Timer timer) {
      fast++;
      _sample();
      if (fast >= 40) {
        timer.cancel();
        Timer.periodic(const Duration(seconds: 5), (_) => _sample());
      }
    });
  }

  static void _sample() {
    final File? file = _file;
    if (file == null) return;
    try {
      final double rss = ProcessInfo.currentRss / (1024 * 1024);
      final double maxRss = ProcessInfo.maxRss / (1024 * 1024);
      final ImageCache cache = PaintingBinding.instance.imageCache;
      file.writeAsStringSync(
        '${DateTime.now().toIso8601String()}  '
        'rss=${rss.toStringAsFixed(0)}MB  max=${maxRss.toStringAsFixed(0)}MB  '
        'imgCache=${(cache.currentSizeBytes / (1024 * 1024)).toStringAsFixed(1)}MB'
        '/${cache.currentSize}  live=${cache.liveImageCount}\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
  }
}

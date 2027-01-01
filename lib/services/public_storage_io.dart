import 'dart:io';

import 'package:flutter/services.dart';

const MethodChannel _channel =
    MethodChannel('com.netsince.dna/public_storage');

/// 把备份文件发布到公共下载目录，返回给用户看的相对路径（`Download/DNA/x.zip`）。
///
/// 只在 Android 上有实现：iOS 的 Documents 已经是「文件」App 可见的位置（见
/// Info.plist 的 UIFileSharingEnabled），桌面端 `getDownloadsDirectory()` 本身可用，
/// 这两类平台直接返回 null，由调用方保持原路径。
Future<String?> publishToPublicDownloads({
  required String sourcePath,
  required String fileName,
}) async {
  if (!Platform.isAndroid) return null;
  try {
    return await _channel.invokeMethod<String>('publishDownload', <String, Object>{
      'path': sourcePath,
      'name': fileName,
    });
  } catch (_) {
    // 发布失败不影响本地那份：调用方会保留应用目录里的备份。
    return null;
  }
}

/// 清理公共下载目录里同一前缀的旧备份，只保留最近 [keep] 个。
Future<void> prunePublicDownloads({
  required String prefix,
  required int keep,
}) async {
  if (!Platform.isAndroid) return;
  try {
    await _channel.invokeMethod<void>('pruneDownloads', <String, Object>{
      'prefix': prefix,
      'keep': keep,
    });
  } catch (_) {
    // 清理失败不影响备份本身
  }
}

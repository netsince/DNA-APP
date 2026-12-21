import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../state/app_controller.dart';
import 'public_storage.dart';
import 'settings_service.dart';

/// 每日自动备份服务。
///
/// 行为：
/// - 默认开启；每天「首次进入应用」时生成一次全量备份（角色 / 世界 / 对话，不含设置）。
/// - **写到用户找得到的地方**：Android 发布到公共下载目录 `Download/DNA/`，
///   iOS 写在 Documents（已在 Info.plist 开文件共享，「文件」App 可见），
///   桌面写系统下载目录。保留最近 5 天。
/// - 全程静默，无任何提示；任何失败都被吞掉，不影响正常使用。
/// - 设置中可关闭，关闭后不再自动备份。
///
/// 历史：早先这里直接调 `getDownloadsDirectory()` 就以为万事大吉，但 path_provider
/// 在 Android / iOS 上**没有实现它**，异常被 try/catch 吞掉后一律回退到应用文档
/// 目录：备份进了沙盒，用户在文件管理器里看不到，卸载还会连备份一起删。
class AutoBackupService {
  static const String _dirName = 'dna_auto_backups';
  static const int _keepDays = 5;
  static const String _filePrefix = 'auto_backup_';

  /// 解析**能直接写**的本地目录。
  ///
  /// 桌面端就是系统下载目录（那里本来就是公共的，不用再搬）；Android / iOS 的
  /// `getDownloadsDirectory()` 没有实现，回退到应用文档目录，再由
  /// [publishToPublicDownloads] 搬到公共位置（Android 走 MediaStore）。
  static Future<Directory> _resolveWritableDir() async {
    Directory pick(Directory base) =>
        Directory(path.join(base.path, _dirName));
    try {
      final Directory? downloads = await getDownloadsDirectory();
      if (downloads != null) {
        return pick(downloads);
      }
    } catch (_) {
      // Android / iOS 没有这个概念，走回退。
    }
    return pick(await getApplicationDocumentsDirectory());
  }

  /// 删掉本地那份备份；删不掉就算了（不影响备份本身）。
  static Future<void> _deleteQuietly(String filePath) async {
    try {
      final File file = File(filePath);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 忽略
    }
  }

  static String _dayKey(DateTime d) {
    String p(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${p(d.month)}-${p(d.day)}';
  }

  /// 每天首次进入应用时调用。若当天已备份（或已关闭）则直接返回。
  /// 设计为 fire-and-forget：调用方无需 await，失败也静默。
  static Future<void> maybeBackup(AppController controller) async {
    try {
      if (!controller.settings.autoBackup) return;

      final SettingsService service = controller.settingsService;
      final String today = _dayKey(DateTime.now());
      if (await service.getLastAutoBackupDate() == today) return;

      // 先写到「确定可写」的本地目录：流式写出，内存峰值仅单文件大小。
      // 手机上公共目录 Dart 侧写不了，由 publishToPublicDownloads 走原生搬过去。
      Directory dir = await _resolveWritableDir();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final String fileName = '$_filePrefix$today.zip';
      final String localPath = path.join(dir.path, fileName);
      final r = await controller.exportAllDataToFile(localPath);
      if (!r.success || r.data == null) return;

      // 搬到用户找得到的位置。搬成功就删掉本地那份，避免同一份备份占两遍空间
      // （自动备份动辄几百 MB）。搬不动（老系统、权限被拒）就保留本地副本 ——
      // 看不见总好过没有。
      final String? publicPath = await publishToPublicDownloads(
        sourcePath: localPath,
        fileName: fileName,
      );
      if (publicPath != null) {
        await _deleteQuietly(localPath);
        await prunePublicDownloads(prefix: _filePrefix, keep: _keepDays);
      } else {
        await _prune(dir);
      }

      await service.saveLastAutoBackupDate(today);
    } catch (_) {
      // 全程无感：任何异常都不提示、不阻断使用
    }
  }

  /// 仅保留最近 [_keepDays] 天的备份（文件名含 YYYY-MM-DD，字典序即时间序）。
  static Future<void> _prune(Directory dir) async {
    try {
      if (!await dir.exists()) return;
      final List<File> files = <File>[];
      await for (final FileSystemEntity e in dir.list()) {
        if (e is File &&
            path.basename(e.path).startsWith(_filePrefix) &&
            path.basename(e.path).endsWith('.zip')) {
          files.add(e);
        }
      }
      files.sort((File a, File b) =>
          path.basename(a.path).compareTo(path.basename(b.path)));
      if (files.length > _keepDays) {
        final List<File> toDelete = files.sublist(0, files.length - _keepDays);
        for (final File f in toDelete) {
          try {
            await f.delete();
          } catch (_) {
            // 删除失败忽略
          }
        }
      }
    } catch (_) {
      // 忽略
    }
  }
}

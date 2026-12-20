import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

/// 备份文件名。放在应用文档目录下，用户可在「文件 / 下载」里找到并手动恢复。
const String _dirName = 'pre_migration';
const String _rootDirName = 'dna_backups';

Future<Directory?> _dir() async {
  try {
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory dir = Directory(path.join(docs.path, _rootDirName, _dirName));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  } catch (_) {
    // 拿不到目录（测试环境、权限异常）就放弃备份，不阻断迁移。
    return null;
  }
}

/// 只写一次：第一次迁移的那份才是「原始状态」，之后重入不能覆盖它。
Future<void> writeMigrationBackupIfAbsent(String fileName, String json) async {
  final Directory? dir = await _dir();
  if (dir == null) return;
  final File file = File(path.join(dir.path, fileName));
  if (await file.exists()) return;
  try {
    await file.writeAsString(json, flush: true);
  } catch (_) {
    // 磁盘满等异常：备份失败不影响迁移继续（但下面会再次尝试还原路径）。
  }
}

Future<String?> readMigrationBackup(String fileName) async {
  final Directory? dir = await _dir();
  if (dir == null) return null;
  final File file = File(path.join(dir.path, fileName));
  if (!await file.exists()) return null;
  try {
    return await file.readAsString();
  } catch (_) {
    return null;
  }
}

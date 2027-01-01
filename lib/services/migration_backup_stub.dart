/// 非 IO 平台（Web）：没有文件系统，跳过备份。
Future<void> writeMigrationBackupIfAbsent(String fileName, String json) async {}

/// 非 IO 平台：没有备份可读。
Future<String?> readMigrationBackup(String fileName) async => null;

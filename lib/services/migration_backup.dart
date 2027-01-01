/// 迁移前的原始内容备份（只在 IO 平台上有实现）。
///
/// 为什么要它：0.4.2 的迁移是「先 clear 再逐条写回」，中途被杀进程就只剩半截，
/// 而且不可重入。现在改成：迁移前先把原始条目落成一份 JSON，迁移中被中断就在下次
/// 启动时用它还原再来一遍。
library;

export 'migration_backup_stub.dart'
    if (dart.library.io) 'migration_backup_io.dart';

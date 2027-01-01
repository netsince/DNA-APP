/// 非 IO 平台（Web）：没有公共下载目录，直接返回 null。
Future<String?> publishToPublicDownloads({
  required String sourcePath,
  required String fileName,
}) async =>
    null;

/// 非 IO 平台：什么都不用清理。
Future<void> prunePublicDownloads({
  required String prefix,
  required int keep,
}) async {}

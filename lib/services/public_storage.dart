/// 把文件发布到「用户找得到的地方」。
///
/// 背景：每日自动备份原先直接调 `getDownloadsDirectory()`，但 path_provider 在
/// **Android / iOS 上都没有实现它**（抛 UnsupportedError），代码里那层 try/catch
/// 把异常吞掉后一律回退到应用文档目录 —— 备份落在沙盒里，用户在文件管理器里
/// 永远看不到，卸载还会一起删掉。
///
/// 现在按平台分开处理：
/// * Android：走原生 MediaStore 写进公共下载目录 `Download/DNA/`（API 29+ 无需权限）；
/// * iOS：备份本来就在 Documents，开启 Info.plist 的文件共享后「文件」App 可见；
/// * 桌面：`getDownloadsDirectory()` 本来就是正常实现的，保持原样；
/// * Web：不适用，返回 null。
library;

export 'public_storage_stub.dart'
    if (dart.library.io) 'public_storage_io.dart';

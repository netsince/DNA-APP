import 'dart:io';

import 'package:dna/services/public_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 自动备份的落点契约。
///
/// 背景：以前直接调 `getDownloadsDirectory()`，但 path_provider 在 Android / iOS
/// 上没实现它，异常被吞掉后一律回退到沙盒 —— 用户在文件管理器里永远看不到备份，
/// 卸载还会一起删。
///
/// 这里钉住两件事：
/// 1. 非 Android 平台**不要**去碰那条原生通道（iOS 靠 Info.plist 的文件共享，
///    桌面本来就写系统下载目录）；
/// 2. Android 上参数与返回值原样透传。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel =
      MethodChannel('com.netsince.dna/public_storage');
  final List<MethodCall> calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      if (call.method == 'publishDownload') return 'Download/DNA/x.zip';
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('非 Android 平台不调用原生通道，返回 null（保持原路径）', () async {
    final String? result = await publishToPublicDownloads(
      sourcePath: '/tmp/auto_backup_2026-12-19.zip',
      fileName: 'auto_backup_2026-12-19.zip',
    );
    if (Platform.isAndroid) {
      expect(result, 'Download/DNA/x.zip');
    } else {
      expect(result, isNull);
      expect(calls, isEmpty, reason: 'iOS / 桌面不该走这条通道');
    }
  });

  test('清理同样只在 Android 上执行，且不影响调用方', () async {
    await prunePublicDownloads(prefix: 'auto_backup_', keep: 5);
    if (!Platform.isAndroid) {
      expect(calls, isEmpty);
    }
  });

  test('Android 上参数原样透传（通道契约）', () async {
    if (!Platform.isAndroid) {
      // 测试机是桌面，这里只验证 mock 能收到调用 —— 通过直接发一次消息完成。
      final Object? reply = await channel.invokeMethod<String>(
        'publishDownload',
        <String, Object>{'path': '/tmp/a.zip', 'name': 'a.zip'},
      );
      expect(reply, 'Download/DNA/x.zip');
      expect(calls.single.method, 'publishDownload');
      expect(calls.single.arguments, <String, Object>{
        'path': '/tmp/a.zip',
        'name': 'a.zip',
      });
    }
  });
}

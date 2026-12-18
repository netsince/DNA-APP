import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

/// 把窗口标题改成给定名字（仅 Windows）。
///
/// 桌面 runner 是官方预编译的 `dna.exe`，标题栏里烧死的是 "dna"；
/// 本机没有 MSVC 改不了资源，所以在运行时用 Win32 改掉：
/// Flutter 的窗口类固定为 FLUTTER_RUNNER_WIN32_WINDOW。
class WindowTitle {
  WindowTitle._();

  static const String _kRunnerClass = 'FLUTTER_RUNNER_WIN32_WINDOW';

  static Future<void> setAppName(String title) async {
    if (kIsWeb || !Platform.isWindows) return;
    try {
      final DynamicLibrary user32 = DynamicLibrary.open('user32.dll');
      final DynamicLibrary kernel32 = DynamicLibrary.open('kernel32.dll');
      // 注意：同机可能跑着别的 Flutter 程序（如 Karing），它们的窗口类名一样，
      // 所以不能只用 FindWindowW —— 必须按「本进程 pid」挑窗口。
      final int Function(int, int, Pointer<Utf16>, Pointer<Utf16>) findWindowEx =
          user32.lookupFunction<
              IntPtr Function(IntPtr, IntPtr, Pointer<Utf16>, Pointer<Utf16>),
              int Function(int, int, Pointer<Utf16>, Pointer<Utf16>)>(
          'FindWindowExW');
      final int Function(int, Pointer<Uint32>) windowPid = user32.lookupFunction<
          Uint32 Function(IntPtr, Pointer<Uint32>),
          int Function(int, Pointer<Uint32>)>('GetWindowThreadProcessId');
      final int Function() currentPid = kernel32.lookupFunction<
          Uint32 Function(), int Function()>('GetCurrentProcessId');
      final int Function(int, Pointer<Utf16>) setWindowTextW = user32.lookupFunction<
          Int32 Function(IntPtr, Pointer<Utf16>),
          int Function(int, Pointer<Utf16>)>('SetWindowTextW');

      final Pointer<Utf16> cls = _kRunnerClass.toNativeUtf16();
      final Pointer<Utf16> name = title.toNativeUtf16();
      final Pointer<Uint32> pidOut = calloc<Uint32>();
      try {
        final int myPid = currentPid();
        int hwnd = findWindowEx(0, 0, cls, nullptr);
        var guard = 0;
        while (hwnd != 0 && guard++ < 64) {
          windowPid(hwnd, pidOut);
          if (pidOut.value == myPid) {
            setWindowTextW(hwnd, name);
            break;
          }
          hwnd = findWindowEx(0, hwnd, cls, nullptr);
        }
      } finally {
        calloc.free(cls);
        calloc.free(name);
        calloc.free(pidOut);
      }
    } catch (e) {
      debugPrint('WindowTitle.setAppName failed: $e');
    }
  }

  /// 把窗口收进当前屏幕：Flutter runner 按「1280×720 逻辑像素」建窗，
  /// 在 125%/150% 缩放的机器上会变成 1920×1080 物理像素 —— 比 1280×720
  /// 的屏幕还大，底部（比如启动页文字）就被切在屏幕外。
  ///
  /// 这里把窗口裁到工作区大小并居中，保证内容完整可见。
  static Future<void> fitToScreen() async {
    if (kIsWeb || !Platform.isWindows) return;
    try {
      final DynamicLibrary user32 = DynamicLibrary.open('user32.dll');
      final int Function(Pointer<Utf16>, Pointer<Utf16>) findWindowW = user32
          .lookupFunction<IntPtr Function(Pointer<Utf16>, Pointer<Utf16>),
              int Function(Pointer<Utf16>, Pointer<Utf16>)>('FindWindowW');
      final int Function(int) getSystemMetrics = user32.lookupFunction<
          Int32 Function(Int32), int Function(int)>('GetSystemMetrics');
      final int Function(int, int, int, int, int, int, int) setWindowPos =
          user32.lookupFunction<
              Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32),
              int Function(int, int, int, int, int, int, int)>('SetWindowPos');

      const int smCxScreen = 0;
      const int smCyScreen = 1;
      const int hwndTop = 0;
      const int swpNoZOrder = 0x0004;
      const int swpShowWindow = 0x0040;

      final Pointer<Utf16> cls = _kRunnerClass.toNativeUtf16();
      final int hwnd = findWindowW(cls, nullptr);
      calloc.free(cls);
      if (hwnd == 0) return;

      final int screenW = getSystemMetrics(smCxScreen);
      final int screenH = getSystemMetrics(smCyScreen);
      if (screenW <= 0 || screenH <= 0) return;

      // 留 60px 给任务栏/边框，宽度略收一点更稳妥。
      final int w = screenW > 40 ? screenW - 16 : screenW;
      final int h = screenH > 80 ? screenH - 56 : screenH;
      final int x = (screenW - w) ~/ 2;
      final int y = (screenH - h) ~/ 2;
      setWindowPos(hwnd, hwndTop, x, y, w, h, swpNoZOrder | swpShowWindow);
    } catch (e) {
      debugPrint('WindowTitle.fitToScreen failed: $e');
    }
  }
}

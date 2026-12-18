import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 桌面增强：全局热键唤起 + 剪贴板监听。
///
/// 只能在 Windows 上生效；其余平台直接跳过。
///
/// 为什么不用插件：桌面 runner 是官方预编译的 `dna.exe`，本机没有 MSVC，
/// 装不了需要重新链接的原生插件。这里用 `user32` 的 `GetAsyncKeyState`
/// 轮询组合键，`FindWindowW` 找自己的窗口再 `SetForegroundWindow` —— 纯 FFI，
/// 不需要消息泵，也不会和 Flutter 的窗口过程抢消息。
class DesktopExtras {
  DesktopExtras._();

  static const String prefsKey = 'desktop_extras_enabled';

  static bool enabled = false;

  static bool get supported => !kIsWeb && Platform.isWindows;

  static Future<void> load() async {
    if (!supported) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      enabled = prefs.getBool(prefsKey) ?? true;
    } catch (_) {
      enabled = true;
    }
  }

  static Future<void> set(bool value) async {
    enabled = value;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefsKey, value);
    } catch (_) {}
  }

  // ---------------- Win32 ----------------

  static DynamicLibrary? _user32;

  static DynamicLibrary get _lib => _user32 ??= DynamicLibrary.open('user32.dll');

  static final int Function(int vk) _getAsyncKeyState = _lib.lookupFunction<
      Int16 Function(Int32),
      int Function(int)>('GetAsyncKeyState');

  static final int Function(Pointer<Utf16> cls, Pointer<Utf16> title)
      _findWindow = _lib.lookupFunction<
          IntPtr Function(Pointer<Utf16>, Pointer<Utf16>),
          int Function(Pointer<Utf16>, Pointer<Utf16>)>('FindWindowW');

  static final int Function(int hWnd, int cmd) _showWindow = _lib.lookupFunction<
      Int32 Function(IntPtr, Int32),
      int Function(int, int)>('ShowWindow');

  static final int Function(int hWnd) _setForeground = _lib.lookupFunction<
      Int32 Function(IntPtr),
      int Function(int)>('SetForegroundWindow');

  static const int _vkControl = 0x11;
  static const int _vkMenu = 0x12; // Alt
  static const int _vkD = 0x44;

  static const String _runnerClass = 'FLUTTER_RUNNER_WIN32_WINDOW';

  static bool _keyDown(int vk) => (_getAsyncKeyState(vk) & 0x8000) != 0;

  /// 把应用窗口提到前台并聚焦。
  static bool bringToFront() {
    if (!supported) return false;
    try {
      final Pointer<Utf16> cls = _runnerClass.toNativeUtf16();
      final int hwnd = _findWindow(cls, nullptr);
      calloc.free(cls);
      if (hwnd == 0) return false;
      _showWindow(hwnd, 9); // SW_RESTORE
      _setForeground(hwnd);
      return true;
    } catch (e) {
      debugPrint('DesktopExtras.bringToFront failed: $e');
      return false;
    }
  }

  /// 启动轮询：Ctrl+Alt+D 唤回窗口。
  static void startHotkeyWatcher() {
    if (!supported || !enabled) return;
    bool latched = false;
    Stream<void>.periodic(const Duration(milliseconds: 120)).listen((_) {
      if (!enabled) return;
      final bool down = _keyDown(_vkControl) && _keyDown(_vkMenu) && _keyDown(_vkD);
      if (down && !latched) {
        latched = true;
        bringToFront();
      } else if (!down) {
        latched = false;
      }
    });
  }

  /// 剪贴板监听：内容变化时回调（只在文本有意义时触发）。
  static void startClipboardWatcher(void Function(String text) onChanged) {
    if (!supported || !enabled) return;
    String last = '';
    Stream<void>.periodic(const Duration(milliseconds: 900)).listen((_) async {
      if (!enabled) return;
      try {
        final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
        final String text = (data?.text ?? '').trim();
        if (text.isEmpty || text == last) return;
        // 同一个内容只报一次；过短的（<8 字）当作误触忽略。
        last = text;
        if (text.length < 8) return;
        onChanged(text);
      } catch (_) {}
    });
  }
}

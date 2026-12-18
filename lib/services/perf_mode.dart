import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 性能模式（省电档）。
///
/// 打开后所有玻璃改用**纯色 + 描边**渲染：
/// * 不再走 `CustomPainter`（每块 6~8 个 draw call）
/// * 不再用 `ClipRRect`（每次都会多一层离屏）
/// * shader 玻璃直接跳过
///
/// 在老机器 / 低端手机上体感差别很大，视觉上只是「没那么透」。
class PerfMode {
  PerfMode._();

  static const String prefsKey = 'perf_mode';

  /// 用户显式设置过没有（没设置过时按硬件自动判断）。
  static bool _explicit = false;
  static bool enabled = false;


  static Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool? saved = prefs.getBool(prefsKey);
      if (saved != null) {
        _explicit = true;
        enabled = saved;
      } else {
        // 没有显式设置过：玻璃画质为「关」时同样走纯色，省一遍绘制。
        enabled = false;
      }
    } catch (_) {
      enabled = false;
    }
    if (enabled) {
      debugPrint('PerfMode: on (plain glass)');
    }
  }

  static Future<void> set(bool value) async {
    enabled = value;
    _explicit = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefsKey, value);
    } catch (_) {}
  }

  static bool get isExplicit => _explicit;
}

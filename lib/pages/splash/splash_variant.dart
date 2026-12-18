import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 开场动画可选方案。
///
/// `heart` 是内置的心形 DNA 手绘动画（3.2 秒）；
/// `a1..a4` 是逐帧播放的动画包（各 97 帧 @12fps ≈ 8.1 秒），
/// 用 WebP 帧序列播放，不依赖任何视频插件。
class SplashVariant {
  const SplashVariant({
    required this.id,
    required this.label,
    required this.frames,
  });

  final String id;
  final String label;

  /// 帧数；0 表示不是帧动画（内置手绘）。
  final int frames;

  bool get isHeart => id == 'heart';

  static const String prefsKey = 'splash_variant';

  static const List<SplashVariant> all = <SplashVariant>[
    SplashVariant(id: 'heart', label: '心形 DNA（内置）', frames: 0),
    SplashVariant(id: 'a1', label: '动画 1', frames: 242),
    SplashVariant(id: 'a2', label: '动画 2', frames: 242),
    SplashVariant(id: 'a3', label: '动画 3', frames: 242),
    SplashVariant(id: 'a4', label: '动画 4', frames: 242),
  ];

  /// 帧动画的帧率。
  static const int fps = 30;

  static String _selected = 'heart';

  static String get selectedId => _selected;

  static SplashVariant get selected {
    return all.firstWhere(
      (SplashVariant v) => v.id == _selected,
      orElse: () => all.first,
    );
  }

  static String assetFor(SplashVariant v, int index) =>
      'assets/splash/${v.id}/f${index.toString().padLeft(3, '0')}.webp';

  static Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String saved = (prefs.getString(prefsKey) ?? 'heart').trim();
      _selected = all.any((SplashVariant v) => v.id == saved) ? saved : 'heart';
    } catch (_) {
      _selected = 'heart';
    }
  }

  static Future<void> set(String id) async {
    if (!all.any((SplashVariant v) => v.id == id)) return;
    _selected = id;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, id);
    } catch (e) {
      debugPrint('SplashVariant.save failed: $e');
    }
  }
}

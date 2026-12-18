import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:dna/services/shared_prefs.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 玻璃画质：高 = Paint.shader 真折射；中 = 几何玻璃（当前默认）；关 = 平底。
enum GlassQuality {
  high('high', '高（真折射）'),
  medium('medium', '中（几何高光）'),
  off('off', '关');

  const GlassQuality(this.key, this.label);

  /// 持久化用的键。**不要用 enum 标识符（`.name`）代替它**：
  /// 改成员名不该动存档 —— 那正是「重命名一次，用户设置静默丢一次」的来源。
  final String key;

  /// 界面文案。本地化时只改这里。
  final String label;

  /// 从持久化值解析。
  ///
  /// 旧实现存的是 enum 标识符，且与现在的 key 取值相同（high/medium/off），
  /// 所以历史存档能原样读回来；将来 key 若与标识符分道扬镳，也不会破。
  static GlassQuality? fromKey(String? raw) {
    if (raw == null) return null;
    for (final GlassQuality q in values) {
      if (q.key == raw) return q;
    }
    return null;
  }
}

/// 玻璃质感：不改变渲染路径，只调「底色浓淡 + 模糊」两项。
///
/// [GlassQuality] 回答「用什么方式画」（shader / 几何 / 平底），
/// [GlassTexture] 回答「画得多透」——两者正交，可自由组合。
enum GlassTexture {
  clear('clear', '高透', 0.66, 0.0),
  standard('standard', '标准', 1.0, 8.0),
  frosted('frosted', '磨砂', 1.83, 14.0),
  off('off', '关闭', 0.0, 0.0);

  const GlassTexture(this.key, this.label, this.alphaScale, this.blurSigma);

  /// 持久化键（同样不用 `.name`，避免重命名破存档）。
  final String key;

  /// 本地化文案。
  final String label;

  /// 底色 alpha 的倍率：<1 更透，>1 更实。
  final double alphaScale;

  /// 建议的 `BackdropFilter` 模糊半径（0 = 不模糊）。
  final double blurSigma;

  static GlassTexture? fromKey(String? raw) {
    if (raw == null) return null;
    for (final GlassTexture t in values) {
      if (t.key == raw) return t;
    }
    return null;
  }
}

/// 画质开关的本地存储 + 通知。默认「高」，渲染失败时自动回退到「中」。
class GlassQualityStore extends ChangeNotifier {
  GlassQualityStore._();

  static final GlassQualityStore instance = GlassQualityStore._();

  static const String prefsKey = 'glass_quality';

  GlassQuality _value = GlassQuality.high;
  GlassQuality get value => _value;

  static const String textureKey = 'glass_texture';

  GlassTexture _texture = GlassTexture.standard;

  /// 当前玻璃质感。
  GlassTexture get texture => _texture;

  /// 供 `BackdropFilter` 用的模糊半径；调用点 `blur = 0` 时可回落到这里。
  double get blurSigma => _texture.blurSigma;

  /// 把设计稿里的底色 alpha 换算成当前质感下的 alpha。
  /// 「关闭」质感直接返回 1.0（不透明），由调用点自行决定是否走纯色。
  double alphaOf(double base) => _texture == GlassTexture.off
      ? 1.0
      : (base * _texture.alphaScale).clamp(0.0, 1.0);

  /// shader 是否可用（加载失败/后端不支持时为 false，此时自动用几何版）。
  bool shaderAvailable = true;

  /// 由 GL 层在加载失败时调用。
  void markShaderUnavailable() {
    if (!shaderAvailable) return;
    shaderAvailable = false;
    notifyListeners();
  }

  Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPrefs.instance;
      final GlassQuality? stored = GlassQuality.fromKey(
        prefs.getString(prefsKey),
      );
      if (stored != null) _value = stored;
      final GlassTexture? storedTexture = GlassTexture.fromKey(
        prefs.getString(textureKey),
      );
      if (storedTexture != null) _texture = storedTexture;
    } catch (_) {}
    notifyListeners();
  }

  Future<void> set(GlassQuality q) async {
    if (_value == q) return;
    _value = q;
    notifyListeners();
    try {
      final SharedPreferences prefs = await SharedPrefs.instance;
      await prefs.setString(prefsKey, q.key);
    } catch (_) {}
  }

  Future<void> setTexture(GlassTexture t) async {
    if (_texture == t) return;
    _texture = t;
    notifyListeners();
    try {
      final SharedPreferences prefs = await SharedPrefs.instance;
      await prefs.setString(textureKey, t.key);
    } catch (_) {}
  }

  /// 实际生效的画质（shader 不可用时降级）。
  GlassQuality get effective =>
      _value == GlassQuality.high && !shaderAvailable ? GlassQuality.medium : _value;
}

/// 抓取后景纹理：把 [child] 放进 RepaintBoundary，按约 15fps 捕获成 `ui.Image`，
/// 供 [GlassQuality.high] 的 shader 玻璃采样。
///
/// 只捕获一次 0.5× 分辨率的整屏（玻璃本身会被 shader 用 y 上限排除），
/// 比每块玻璃各抓一次便宜得多。
class GlassBackdrop extends StatefulWidget {
  const GlassBackdrop({super.key, required this.child});

  final Widget child;

  static GlassBackdropState? of(BuildContext context) =>
      context.findAncestorStateOfType<GlassBackdropState>();

  @override
  State<GlassBackdrop> createState() => GlassBackdropState();
}

class GlassBackdropState extends State<GlassBackdrop> {
  final GlobalKey _boundaryKey = GlobalKey();
  final ValueNotifier<ui.Image?> image = ValueNotifier<ui.Image?>(null);

  Timer? _timer;
  bool _capturing = false;

  /// 本边界在屏幕上的左上角（逻辑像素），供 shader 玻璃换算采样原点。
  Offset get globalOffset {
    final RenderObject? ro = _boundaryKey.currentContext?.findRenderObject();
    if (ro is RenderBox && ro.hasSize) return ro.localToGlobal(Offset.zero);
    return Offset.zero;
  }

  @override
  void initState() {
    super.initState();
    // shader 玻璃只在「高」画质下才需要抓图，其余情况完全不起定时器。
    _syncTimer();
    GlassQualityStore.instance.addListener(_syncTimer);
  }

  @override
  void dispose() {
    GlassQualityStore.instance.removeListener(_syncTimer);
    _timer?.cancel();
    image.value?.dispose();
    image.dispose();
    super.dispose();
  }

  void _syncTimer() {
    final bool need = GlassQualityStore.instance.effective == GlassQuality.high;
    if (need && _timer == null) {
      _timer = Timer.periodic(const Duration(milliseconds: 66), (_) => _capture());
    } else if (!need && _timer != null) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _capture() {
    if (_capturing || !mounted) return;
    _capturing = true;
    try {
      final RenderObject? ro =
          _boundaryKey.currentContext?.findRenderObject();
      if (ro is! RenderRepaintBoundary) return;
      final ui.Image next = ro.toImageSync(pixelRatio: 0.5);
      final ui.Image? old = image.value;
      image.value = next;
      if (old != null) {
        // 让引用先切走，下一帧再释放，避免正在被 shader 使用。
        SchedulerBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
    } catch (_) {
      // 某些后端不支持同步截图，直接关掉这条路径。
      GlassQualityStore.instance.markShaderUnavailable();
      _timer?.cancel();
      _timer = null;
    } finally {
      _capturing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: _boundaryKey,
      child: widget.child,
    );
  }
}

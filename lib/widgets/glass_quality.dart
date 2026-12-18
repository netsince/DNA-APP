import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 玻璃画质：高 = Paint.shader 真折射；中 = 几何玻璃（当前默认）；关 = 平底。
enum GlassQuality {
  high('高（真折射）'),
  medium('中（几何高光）'),
  off('关');

  const GlassQuality(this.label);
  final String label;
}

/// 玻璃质感：高透 / 标准 / 磨砂 / 关闭。
enum GlassTexture {
  clear('高透'),
  standard('标准'),
  frosted('磨砂'),
  off('关闭');

  const GlassTexture(this.label);
  final String label;

  double get alphaScale => switch (this) {
        GlassTexture.clear => 0.45,
        GlassTexture.standard => 1.0,
        GlassTexture.frosted => 1.9,
        GlassTexture.off => 0.0,
      };

  /// 模糊半径（sigma）。高透不是「不模糊」，而是「糊得柔、膜更薄」：
  /// 完全不糊就只剩一块灰板，离 CSS 的 backdrop-filter 最远。
  double get blurSigma => switch (this) {
        GlassTexture.clear => 8.0,
        GlassTexture.standard => 12.0,
        GlassTexture.frosted => 20.0,
        GlassTexture.off => 0.0,
      };

  bool get isSolid => this == GlassTexture.off;
}


/// 画质开关的本地存储 + 通知。默认「高」，渲染失败时自动回退到「中」。
class GlassQualityStore extends ChangeNotifier {
  GlassQualityStore._();

  static final GlassQualityStore instance = GlassQualityStore._();

  static const String prefsKey = 'glass_quality';

  static const String textureKey = 'glass_texture';

  GlassTexture _texture = GlassTexture.clear;
  GlassTexture get texture => _texture;

  /// 当前质感的磨砂半径。
  double get blurSigma => _texture.blurSigma;

  /// 按当前质感换算基准 alpha（关闭=不透明）。
  double alphaOf(double base) {
    if (_texture == GlassTexture.off) return 1.0;
    return (base * _texture.alphaScale).clamp(0.0, 1.0);
  }

  Future<void> setTexture(GlassTexture t) async {
    if (_texture == t) return;
    _texture = t;
    notifyListeners();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(textureKey, t.name);
    } catch (_) {}
  }

  GlassQuality _value = GlassQuality.high;
  GlassQuality get value => _value;

  /// shader 是否可用（加载失败/后端不支持时为 false，此时自动用几何版）。
  bool shaderAvailable = true;

  /// 玻璃强度倍率：0.5（克制）~ 1.5（浓）。
  double _intensity = 1.0;
  double get intensity => _intensity;

  static const String intensityKey = 'glass_intensity';

  Future<void> loadIntensity() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final double? v = prefs.getDouble(intensityKey);
      if (v != null) _intensity = v.clamp(0.5, 1.5);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> setIntensity(double v) async {
    final double next = v.clamp(0.5, 1.5);
    if ((next - _intensity).abs() < 0.001) return;
    _intensity = next;
    notifyListeners();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(intensityKey, next);
    } catch (_) {}
  }

  /// 由 GL 层在加载失败时调用。
  void markShaderUnavailable() {
    if (!shaderAvailable) return;
    shaderAvailable = false;
    notifyListeners();
  }

  Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(prefsKey);
      if (raw != null) {
        for (final GlassQuality q in GlassQuality.values) {
          if (q.name == raw) {
            _value = q;
            break;
          }
        }
      }
      final String? tex = prefs.getString(textureKey);
      if (tex != null) {
        for (final GlassTexture t in GlassTexture.values) {
          if (t.name == tex) {
            _texture = t;
            break;
          }
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> set(GlassQuality q) async {
    if (_value == q) return;
    _value = q;
    notifyListeners();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, q.name);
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

  /// 有多少个 ShaderGlass 在用这块后景。没人用时根本不该抓图。
  int _consumers = 0;
  bool _scrolling = false;

  void attachConsumer() {
    _consumers++;
    _syncTimer();
  }

  void detachConsumer() {
    _consumers = (_consumers - 1).clamp(0, 1 << 30);
    _syncTimer();
  }

  /// 滚动中停抓：背景本来就在动，抓了也立刻过期，只会白烧 CPU。
  bool _onScrollNotification(ScrollNotification n) {
    if (n is ScrollStartNotification) {
      _scrolling = true;
    } else if (n is ScrollEndNotification) {
      _scrolling = false;
      _capture();
    }
    return false;
  }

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

  /// 帧计数：用来判断「现在是不是在动」。
  int _frameTick = 0;
  int _lastSeenTick = -1;

  void _syncTimer() {
    final bool need = GlassQualityStore.instance.effective == GlassQuality.high &&
        _consumers > 0;
    if (need && _timer == null) {
      _timer = Timer.periodic(const Duration(milliseconds: 40), (_) => _tick());
      SchedulerBinding.instance.addPostFrameCallback(_bumpFrame);
    } else if (!need && _timer != null) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _bumpFrame(Duration _) {
    _frameTick++;
    if (_timer != null && mounted) {
      SchedulerBinding.instance.addPostFrameCallback(_bumpFrame);
    }
  }

  /// 动的时候 15fps 抓，静止时降到 3fps：省带宽，也不影响观感。
  void _tick() {
    final bool moving = _frameTick != _lastSeenTick;
    if (_lastSeenTick >= 0 && !moving && _tickCount % 5 != 0) {
      _tickCount++;
      return;
    }
    _tickCount++;
    _lastSeenTick = _frameTick;
    _capture();
  }

  int _tickCount = 0;

  bool _verified = false;

  /// 抓图自检：抽 9 个点，若全是全透明/全黑，说明这个后端拿不到后景，
  /// 直接降级到几何玻璃（否则手机上会看到一块黑）。
  Future<void> _verifyNotBlank(ui.Image image) async {
    try {
      final ByteData? data =
          await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return;
      final Uint8List bytes = data.buffer.asUint8List();
      final int pixels = bytes.length ~/ 4;
      if (pixels == 0) return;
      int nonEmpty = 0;
      for (int i = 0; i < 9; i++) {
        final int idx = (pixels * (i + 1) ~/ 10) * 4;
        if (idx + 3 < bytes.length && bytes[idx + 3] > 8) nonEmpty++;
      }
      if (nonEmpty == 0) {
        GlassQualityStore.instance.markShaderUnavailable();
        _timer?.cancel();
        _timer = null;
      }
    } catch (_) {
      GlassQualityStore.instance.markShaderUnavailable();
    }
  }

  void _capture() {
    if (_capturing || !mounted || _scrolling) return;
    _capturing = true;
    try {
      final RenderObject? ro =
          _boundaryKey.currentContext?.findRenderObject();
      if (ro is! RenderRepaintBoundary) return;
      final ui.Image next = ro.toImageSync(pixelRatio: 0.4);
      if (!_verified) {
        _verified = true;
        _verifyNotBlank(next);
      }
      final ui.Image? old = image.value;
      image.value = next;
      if (old != null) {
        // 不能立刻 dispose：正在绘制的 shader 可能还持有它（会报
        // "Image has been disposed"）。延迟 2 秒，且在新一帧之后再释放。
        final ui.Image victim = old;
        Timer(const Duration(seconds: 2), () {
          try {
            victim.dispose();
          } catch (_) {}
        });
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
    // 只有需要抓图时才把整棵树包进 RepaintBoundary：这一层会让引擎
    // 每帧多渲染一次离屏，低画质下纯属浪费（实测占几百 MB）。
    final bool need = GlassQualityStore.instance.effective == GlassQuality.high &&
        _consumers > 0;
    if (!need) {
      return NotificationListener<ScrollNotification>(
        onNotification: _onScrollNotification,
        child: KeyedSubtree(key: _boundaryKey, child: widget.child),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: RepaintBoundary(
        key: _boundaryKey,
        child: widget.child,
      ),
    );
  }
}

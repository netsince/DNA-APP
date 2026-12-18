import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../services/perf_mode.dart';
import 'glass_quality.dart';
import 'liquid_glass.dart';

/// Paint.shader 版液态玻璃。
///
/// 与 [LiquidGlass]（纯几何高光）的区别：它采样**真实后景纹理**，在边缘按圆弧截面
/// 做位移，并按七通道（红/橙/黄/绿/青/蓝/紫）分离采样后重组——所以背景真的被掰弯，
/// 边缘也会出现色散，而不是画几圈渐变。
///
/// 依赖：
/// * 后景纹理：祖先 [GlassBackdrop] 以约 15fps 抓取（0.5× 分辨率）；
/// * `shaders/liquid_glass.frag`，在 pubspec 的 `flutter: shaders:` 注册。
///
/// 缺任一项、或画质不是「高」时，自动回退几何版，界面不会变空白。
class ShaderGlass extends StatefulWidget {
  const ShaderGlass({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.tint = Colors.white,
    this.tintAlpha = 0.06,
    this.bevel = 14,
    this.amount = 9,
    this.dispersion = 0.6,
    this.specular = 0.8,
    this.padding = EdgeInsets.zero,
    this.fill,
    this.fallbackIntensity = 1,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color tint;
  final double tintAlpha;
  final double bevel;
  final double amount;
  final double dispersion;
  final double specular;
  final EdgeInsetsGeometry padding;
  final Color? fill;
  final double fallbackIntensity;

  @override
  State<ShaderGlass> createState() => _ShaderGlassState();
}

class _ShaderGlassState extends State<ShaderGlass> {
  static ui.FragmentProgram? _program;
  static bool _programTried = false;

  /// 本控件在纹理空间里的左上角（逻辑像素）。
  final ValueNotifier<Offset> _origin = ValueNotifier<Offset>(Offset.zero);

  @override
  void initState() {
    super.initState();
    // 只有画质=高才值得把 shader 载进显存/内存。
    if (GlassQualityStore.instance.effective == GlassQuality.high) {
      _ensureProgram();
      _scheduleOriginUpdate();
    }
    GlassQualityStore.instance.addListener(_onQuality);
  }

  ValueNotifier<ui.Image?>? _imageNotifier;
  GlassBackdropState? _backdrop;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final GlassBackdropState? bd = GlassBackdrop.of(context);
    if (bd != _backdrop) {
      _backdrop?.detachConsumer();
      _backdrop = bd;
      _backdrop?.attachConsumer();
    }
    final ValueNotifier<ui.Image?>? next = bd?.image;
    if (next != _imageNotifier) {
      _imageNotifier?.removeListener(_onImageChanged);
      _imageNotifier = next;
      _imageNotifier?.addListener(_onImageChanged);
    }
  }

  void _onImageChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _backdrop?.detachConsumer();
    _imageNotifier?.removeListener(_onImageChanged);
    GlassQualityStore.instance.removeListener(_onQuality);
    _origin.dispose();
    super.dispose();
  }

  void _onQuality() {
    if (!mounted) return;
    setState(() {});
    if (GlassQualityStore.instance.effective == GlassQuality.high) {
      _ensureProgram();
    }
  }

  Future<void> _ensureProgram() async {
    if (_programTried) return;
    _programTried = true;
    try {
      _program = await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
    } catch (_) {
      _program = null;
      GlassQualityStore.instance.markShaderUnavailable();
    }
    if (mounted) setState(() {});
  }

  void _scheduleOriginUpdate() {
    if (!mounted) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final RenderObject? ro = context.findRenderObject();
      final Offset? base = GlassBackdrop.of(context)?.globalOffset;
      if (ro is RenderBox && base != null && ro.hasSize) {
        _origin.value = ro.localToGlobal(Offset.zero) - base;
      }
    });
  }

  Widget _fallback() => LiquidGlass(
        borderRadius: widget.borderRadius,
        tint: widget.tint,
        fill: widget.fill,
        intensity: widget.fallbackIntensity * GlassQualityStore.instance.intensity,
        padding: widget.padding,
        child: widget.child,
      );

  @override
  Widget build(BuildContext context) {
    if (PerfMode.enabled) return _fallback();
    final GlassQuality quality = GlassQualityStore.instance.effective;
    final GlassBackdropState? backdrop = GlassBackdrop.of(context);
    final ui.Image? image = backdrop?.image.value;

    if (quality != GlassQuality.high || _program == null || image == null) {
      return _fallback();
    }

    final double k = GlassQualityStore.instance.intensity;
    final double dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    // 兜底底色：万一 shader 这段在后端上画空（alpha=0），输入栏也不会「消失」。
    final Color baseFill =
        (widget.fill ?? Theme.of(context).colorScheme.surfaceContainerHigh)
            .withValues(alpha: GlassQualityStore.instance.alphaOf(0.10));
    // 三层结构：兜底底色 → shader 折射层 → 真实内容。
    // 内容单独放最上面一层（而不是塞进 CustomPaint 的 child），
    // 这样任何后端上都不会出现「玻璃画出来了、字和图标不见了」。
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: Stack(
        children: <Widget>[
          Positioned.fill(child: ColoredBox(color: baseFill)),
          Positioned.fill(
            child: CustomPaint(
              painter: _ShaderGlassPainter(
                dpr: dpr,
                shader: _program!.fragmentShader(),
                image: image,
                origin: _origin,
                borderRadius: widget.borderRadius,
                tint: widget.tint,
                tintAlpha: widget.tintAlpha * GlassQualityStore.instance.texture.alphaScale,
                bevel: widget.bevel * k,
                amount: widget.amount * k,
                dispersion: widget.dispersion * k,
                specular: widget.specular * k,
                dark: Theme.of(context).brightness == Brightness.dark,
              ),
            ),
          ),
          Padding(padding: widget.padding, child: widget.child),
        ],
      ),
    );
  }
}

class _ShaderGlassPainter extends CustomPainter {
  _ShaderGlassPainter({
    required this.shader,
    required this.image,
    required this.origin,
    required this.dpr,
    required this.borderRadius,
    required this.tint,
    required this.tintAlpha,
    required this.bevel,
    required this.amount,
    required this.dispersion,
    required this.specular,
    required this.dark,
  });

  final ui.FragmentShader shader;
  final ui.Image image;
  final ValueNotifier<Offset> origin;

  /// 设备像素比：`FlutterFragCoord()` 是**物理像素**，所有尺寸/偏移都要先乘它。
  final double dpr;
  final BorderRadius borderRadius;
  final Color tint;
  final double tintAlpha;
  final double bevel;
  final double amount;
  final double dispersion;
  final double specular;
  final bool dark;

  static const double _kCaptureScale = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final Offset o = origin.value;

    // 几何量用**逻辑像素**（FlutterFragCoord 与 canvas 同坐标系），
    // 只有纹理采样要换到「抓图纹理」的像素：纹理 = 物理像素 × 0.5。
    final double textureScale = dpr * _kCaptureScale;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, image.width.toDouble())
      ..setFloat(3, image.height.toDouble())
      ..setFloat(4, o.dx * textureScale)
      ..setFloat(5, o.dy * textureScale)
      ..setFloat(6, textureScale)
      ..setFloat(7, borderRadius.topLeft.x)
      ..setFloat(8, bevel)
      ..setFloat(9, amount)
      ..setFloat(10, dispersion)
      ..setFloat(11, specular)
      ..setFloat(12, tintAlpha)
      ..setFloat(13, dark ? 1.0 : 0.0)
      ..setFloat(14, (o.dy + size.height) * textureScale)
      ..setFloat(15, tint.r)
      ..setFloat(16, tint.g)
      ..setFloat(17, tint.b)
      ..setFloat(18, tint.a);

    // 纹理可能已被释放（抓图是 15fps 轮换的）——采样失败就跳过这一帧，
    // 底下还有一层兜底底色，界面不会黑也不会崩。
    try {
      shader.setImageSampler(0, image);
    } catch (_) {
      return;
    }

    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _ShaderGlassPainter old) =>
      old.image != image ||
      old.tint != tint ||
      old.amount != amount ||
      old.bevel != bevel ||
      old.dispersion != dispersion ||
      old.specular != specular;
}

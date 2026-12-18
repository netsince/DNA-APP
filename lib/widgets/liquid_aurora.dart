import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 液态玻璃的「背景被摄物」。
///
/// 玻璃要通透，前提是背后有**有形状的东西**被它糊掉：纯 canvas 色下，
/// blur 再大也看不出差别，只会得到一层灰纱。这一层负责提供那点形状——
/// 三团缓慢漂移的光斑（青绿主色 / 暖橙补色 / 紫蓝深色）、一条斜射光带、
/// 一层几乎看不见的细网格。
///
/// 成本：一个 [CustomPaint]，每帧只画 3 个径向渐变矩形 + 1 个线性渐变 + 网格线，
/// 外面套 [RepaintBoundary]，不触发上层重建。纯色背景时使用；
/// 用户选了立绘背景就不该再叠（会被立绘挡住，还白费一帧）。
class LiquidAurora extends StatefulWidget {
  const LiquidAurora({super.key, this.intensity = 1, this.animate = true});

  /// 光斑强度倍率，1 为默认。深色主题建议 1，浅色主题降到 0.45。
  final double intensity;

  /// 关掉动画（省电 / 低端机 / 性能模式）。
  final bool animate;

  @override
  State<LiquidAurora> createState() => _LiquidAuroraState();
}

class _LiquidAuroraState extends State<LiquidAurora>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 26),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant LiquidAurora old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.animate && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox.expand(
        child: AnimatedBuilder(
          animation: _c,
          builder: (BuildContext context, Widget? child) => CustomPaint(
            painter: _AuroraPainter(_c.value, widget.intensity),
          ),
        ),
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  const _AuroraPainter(this.t, this.intensity);

  /// 0..1 的循环相位。
  final double t;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final double w = size.width;
    final double h = size.height;
    final double k = intensity.clamp(0.0, 1.6);
    if (k <= 0) return;
    final double ph = t * math.pi * 2;

    void blob(Offset center, double radius, Color color) {
      canvas.drawRect(
        Rect.fromCircle(center: center, radius: radius),
        Paint()
          ..shader = ui.Gradient.radial(
            center,
            radius,
            <Color>[color, color.withValues(alpha: 0)],
            <double>[0.0, 1.0],
          ),
      );
    }

    // ① 主色光斑：左上，缓慢呼吸
    blob(
      Offset(w * (0.06 + 0.05 * math.sin(ph)), h * (0.14 + 0.04 * math.cos(ph))),
      w * 0.78,
      const Color(0xFF147B74).withValues(alpha: 0.50 * k),
    );
    // ② 暖色补色：右上，反向漂移 —— 有冷暖对比，玻璃的染色才有层次
    blob(
      Offset(w * (0.96 + 0.03 * math.cos(ph * 0.7)),
          h * (0.28 + 0.05 * math.sin(ph * 0.8))),
      w * 0.60,
      const Color(0xFFFF9A4D).withValues(alpha: 0.15 * k),
    );
    // ③ 深紫：底部，负责把画面压住，避免整体发飘
    blob(
      Offset(w * (0.58 + 0.06 * math.cos(ph * 0.6)),
          h * (0.96 + 0.03 * math.sin(ph * 0.9))),
      w * 0.82,
      const Color(0xFF7042FF).withValues(alpha: 0.17 * k),
    );

    // ④ 斜射光带：玻璃边缘的亮线大多来自它被折射
    canvas.save();
    canvas.translate(w / 2, h * 0.36);
    canvas.rotate(-0.22);
    canvas.drawRect(
      Rect.fromCenter(center: Offset.zero, width: w * 1.7, height: h * 0.15),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-w * 0.85, 0),
          Offset(w * 0.85, 0),
          <Color>[
            Colors.transparent,
            const Color(0xFF8CFFF0).withValues(alpha: 0.10 * k),
            Colors.white.withValues(alpha: 0.11 * k),
            const Color(0xFF8CFFF0).withValues(alpha: 0.07 * k),
            Colors.transparent,
          ],
          <double>[0.0, 0.30, 0.50, 0.70, 1.0],
        ),
    );
    canvas.restore();

    // ⑤ 细网格：给 blur 一个可对齐的参照物，玻璃边缘的「厚度」才看得出来
    final Paint line = Paint()
      ..color = Colors.white.withValues(alpha: 0.028 * k)
      ..strokeWidth = 0.7;
    const double step = 46;
    for (double x = step; x < w; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), line);
    }
    for (double y = step; y < h; y += step) {
      canvas.drawLine(Offset(0, y), Offset(w, y), line);
    }
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter old) =>
      old.t != t || old.intensity != intensity;
}

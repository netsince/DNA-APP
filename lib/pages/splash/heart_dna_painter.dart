import 'dart:math' as math;

import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

/// 「心形 DNA」启动标识画师。
///
/// 造型对齐官方图标：两条链勾成心形轮廓，中间是一架竖直的碱基梯，
/// 上下两端在心尖/心顶处交汇。
///
/// 全部按画布短边缩放，手机竖屏与桌面横屏都不变形。
class HeartDnaPainter extends CustomPainter {
  HeartDnaPainter({
    required this.draw, // 0..1 轮廓描画进度
    required this.ladder, // 0..1 碱基梯进度
    required this.glow, // 0..1 光晕强度
    this.color = const Color(0xFFFFFFFF),
    this.accent = const Color(0xFF7DB8FF),
  });

  final double draw;
  final double ladder;
  final double glow;
  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final double unit = math.min(size.width, size.height);
    final Offset c = Offset(size.width / 2, size.height / 2);

    // 心形宽度占短边 62%，整体略微上移给文字留位。
    final double hw = unit * 0.31; // 半宽
    final double hh = unit * 0.30; // 半高
    final Offset top = c.translate(0, -hh * 0.55);

    // ---- 背景光晕 ----
    if (glow > 0.01) {
      canvas.drawCircle(
        c,
        unit * 0.42,
        Paint()
          ..shader = RadialGradient(
            colors: <Color>[
              accent.withValues(alpha: 0.18 * glow),
              accent.withValues(alpha: 0.05 * glow),
              Colors.transparent,
            ],
            stops: const <double>[0.0, 0.5, 1.0],
          ).createShader(Rect.fromCircle(center: c, radius: unit * 0.42)),
      );
    }

    // ---- 心形轮廓：两条链 ----
    final Path left = _halfHeart(top, hw, hh, left: true);
    final Path right = _halfHeart(top, hw, hh, left: false);

    final Paint stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(6.0, unit * 0.018)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;

    final double p = draw.clamp(0.0, 1.0);

    // 用 PathMetric 做「渐进描画」。
    for (final Path path in <Path>[left, right]) {
      for (final PathMetric metric in path.computeMetrics()) {
        canvas.drawPath(
          metric.extractPath(0, metric.length * p),
          stroke,
        );
      }
    }

    // ---- 中间碱基梯 ----
    if (ladder > 0.001) {
      final double ladTop = top.dy + hh * 0.22;
      final double ladBottom = top.dy + hh * 1.42;
      final double ladHalf = hw * 0.30;
      const int rungs = 7;
      final Paint rungPaint = Paint()
        ..strokeWidth = math.max(2.0, unit * 0.006)
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.85 * ladder);

      for (int i = 0; i < rungs; i++) {
        final double t = i / (rungs - 1);
        if (t > ladder) break;
        final double y = ladTop + (ladBottom - ladTop) * t;
        // 两端收窄，模拟心形内部的锥度。
        final double taper = math.sin(math.pi * (0.18 + 0.82 * t)).abs();
        final double half = ladHalf * (0.42 + 0.58 * taper);
        // 正弦错位，制造螺旋感。
        final double wob = math.sin(t * math.pi * 2.2) * ladHalf * 0.28;
        canvas.drawLine(
          Offset(c.dx - half + wob, y),
          Offset(c.dx + half + wob, y),
          rungPaint,
        );
      }
    }
  }

  Path _halfHeart(Offset top, double hw, double hh, {required bool left}) {
    final double s = left ? -1 : 1;
    final Path path = Path()..moveTo(top.dx, top.dy);
    // 从心顶凹口出发，绕外圈回到心尖。
    path.cubicTo(
      top.dx + s * hw * 0.55,
      top.dy - hh * 0.95,
      top.dx + s * hw * 1.55,
      top.dy - hh * 0.35,
      top.dx + s * hw * 1.18,
      top.dy + hh * 0.55,
    );
    path.cubicTo(
      top.dx + s * hw * 0.90,
      top.dy + hh * 1.15,
      top.dx + s * hw * 0.32,
      top.dy + hh * 1.62,
      top.dx,
      top.dy + hh * 1.98,
    );
    return path;
  }

  @override
  bool shouldRepaint(HeartDnaPainter old) =>
      old.draw != draw || old.ladder != ladder || old.glow != glow;
}

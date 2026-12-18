import 'dart:math' as math;

import 'package:flutter/material.dart';

/// DNA 双螺旋启动动画的画师。
///
/// 与 Manim 参考片（`X:\tmp\manim_dna\splash_scene.py`）一致：
/// 两条链从上下汇聚 → 碱基对逐段亮起 → 整体缓慢自转 → 光晕呼吸。
///
/// 坐标全部按「画布短边」缩放，所以手机竖屏和桌面横屏都能撑满且不变形。
class DnaHelixPainter extends CustomPainter {
  DnaHelixPainter({
    required this.converge,
    required this.rotate,
    required this.glow,
    this.accent = const Color(0xFF7DB8FF),
    this.accentSoft = const Color(0xFFB7D3FF),
  });

  /// 0 = 两链分离在画布外，1 = 完全合拢成螺旋。
  final double converge;

  /// 自转角度（弧度）。
  final double rotate;

  /// 中心光晕强度 0..1。
  final double glow;

  final Color accent;
  final Color accentSoft;

  static const int _dots = 68;
  static const double _turns = 2.2;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double unit = math.min(size.width, size.height);

    // 螺旋整体尺寸：高度占短边 62%，半径占短边 9%。
    final double height = unit * 0.62;
    final double radius = unit * 0.092;

    // ---- 光晕 ----
    if (glow > 0.01) {
      final Paint halo = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            accent.withValues(alpha: 0.16 * glow),
            accent.withValues(alpha: 0.05 * glow),
            Colors.transparent,
          ],
          stops: const <double>[0.0, 0.55, 1.0],
        ).createShader(
          Rect.fromCircle(center: center, radius: unit * 0.34),
        );
      canvas.drawCircle(center, unit * 0.34, halo);
    }

    // 汇聚阶段：两链分别从上下偏移滑入。
    final double spread = (1 - converge) * unit * 0.5;

    final List<Offset> a = <Offset>[];
    final List<Offset> b = <Offset>[];
    for (int i = 0; i < _dots; i++) {
      final double t = i / (_dots - 1);
      final double y = -height / 2 + height * t;
      final double ang = _turns * 2 * math.pi * t + rotate;
      final double depthA = math.sin(ang);
      final double depthB = math.sin(ang + math.pi);

      a.add(center +
          Offset(radius * math.cos(ang), y - spread * depthA.clamp(-1, 1)));
      b.add(center +
          Offset(
            radius * math.cos(ang + math.pi),
            y + spread * depthB.clamp(-1, 1),
          ));
    }

    // ---- 碱基对 ----
    for (int i = 2; i < _dots - 2; i += 4) {
      final double t = i / (_dots - 1);
      // 逐段亮起：t 越小越先出现。
      final double reveal =
          ((converge - 0.25) / 0.75).clamp(0.0, 1.0) >= t ? 1.0 : 0.0;
      if (reveal == 0) continue;
      final double depth =
          (math.sin(_turns * 2 * math.pi * t + rotate) + 1) / 2;
      final Paint p = Paint()
        ..color = Color.lerp(accent, accentSoft, depth)!
            .withValues(alpha: 0.18 + 0.5 * depth)
        ..strokeWidth = math.max(1.0, unit * 0.0035)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(a[i], b[i], p);
    }

    // ---- 两条链 ----
    _drawStrand(canvas, a, accent, converge, unit);
    _drawStrand(canvas, b, accentSoft, converge, unit);
  }

  void _drawStrand(
    Canvas canvas,
    List<Offset> pts,
    Color color,
    double progress,
    double unit,
  ) {
    final int count = (pts.length * progress).floor().clamp(0, pts.length);
    final double dotR = math.max(1.2, unit * 0.0042);
    for (int i = 0; i < count; i++) {
      final double t = i / (pts.length - 1);
      final double alpha = 0.35 + 0.55 * math.sin(math.pi * t).abs();
      canvas.drawCircle(
        pts[i],
        dotR,
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(DnaHelixPainter old) =>
      old.converge != converge || old.rotate != rotate || old.glow != glow;
}

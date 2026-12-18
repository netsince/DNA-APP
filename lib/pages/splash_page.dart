import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'splash/heart_dna_painter.dart';
import 'splash/splash_variant.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key, required this.onComplete});

  final VoidCallback onComplete;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  /// 双螺旋：汇聚进度 / 自转角度 / 光晕强度。
  late Animation<double> _convergeAnim;
  late Animation<double> _rotateAnim;
  late Animation<double> _glowAnim;

  /// LOGO 下方的版本副标题。
  late Animation<double> _taglineInAnimation;
  late Animation<double> _taglineOutAnimation;

  @override
  void initState() {
    super.initState();
    // 预览用：DNA_SPLASH_MS 可把启动动画拉长（仅开发时设置）。
    try {
      final String? sc = Platform.environment['DNA_SPLASH_SCALE'];
      if (sc != null) {
        final double? v = double.tryParse(sc);
        if (v != null && v > 0.2 && v < 4.0) _frameScaleOverride = v;
      }
    } catch (_) {}
    int splashMs = 3200;
    try {
      final String? env = Platform.environment['DNA_SPLASH_MS'];
      if (env != null && int.tryParse(env) != null) {
        splashMs = int.parse(env);
      }
    } catch (_) {}
    final SplashVariant variant = SplashVariant.selected;
    final int defaultMs = variant.isHeart
        ? 3200
        : (variant.frames * 1000 ~/ SplashVariant.fps);
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: splashMs > 0 ? splashMs : defaultMs),
    );
    _controller.addListener(_onFrameTick);



    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1, end: 0.8), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.8, end: 60), weight: 70),
    ]).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.74, 1.0, curve: Curves.easeOut),
      ),
    );

    _opacityAnimation = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.69, 1.0, curve: Curves.easeOut),
      ),
    );

    // ---- 双螺旋时间轴（对齐 Manim 参考片的节奏）----
    _convergeAnim = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.34, curve: Curves.easeOutCubic),
      ),
    );
    _rotateAnim = Tween<double>(begin: 0, end: 1.15).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.16, 0.86, curve: Curves.easeInOut),
      ),
    );
    _glowAnim = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.22, 0.5, curve: Curves.easeOut),
      ),
    );

    _taglineInAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.42, 0.62, curve: Curves.easeOut),
      ),
    );

    _taglineOutAnimation = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(
        parent: _controller,
        // 在 LOGO 开始"放大穿透"之前就退干净，避免文字叠在放大的图形上。
        curve: const Interval(0.52, 0.66, curve: Curves.easeIn),
      ),
    );

    _controller.forward().then((_) {
      widget.onComplete();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 帧动画的额外缩放（调试用，环境变量 DNA_SPLASH_SCALE 覆盖）。
  /// 默认 1.0：素材本身铺满屏幕，比例交给 BoxFit.contain 处理，不做自适应缩放。
  double? _frameScaleOverride;

  /// 首帧淡入 + 末帧淡出，避免开屏一闪黑、结束硬切。
  double get _frameOpacity {
    final double v = _controller.value;
    if (v < 0.035) return (v / 0.035).clamp(0.0, 1.0);
    if (v > 0.965) return ((1.0 - v) / 0.035).clamp(0.0, 1.0);
    return 1.0;
  }

  bool _precached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_precached || !_isFrames) return;
    _precached = true;
    // 先把首帧塞进图片缓存，避免第一下出现空白再跳帧。
    precacheImage(
      AssetImage(SplashVariant.assetFor(SplashVariant.selected, 1)),
      context,
    );
  }

  /// 帧动画当前帧（仅在选了动画包时使用）。
  int _frameIndex = 0;
  bool get _isFrames => !SplashVariant.selected.isHeart;

  void _onFrameTick() {
    if (!_isFrames) return;
    final int total = SplashVariant.selected.frames;
    if (total <= 0) return;
    final int next = (_controller.value * (total - 1)).round();
    if (next != _frameIndex) {
      setState(() => _frameIndex = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 帧动画视频的边角是纯黑（#000000），背景跟着走才不会出现色差边。
      backgroundColor: _isFrames ? Colors.black : AppColors.splashBackground,
      body: SizedBox.expand(
        child: Stack(
          children: <Widget>[
            if (_isFrames)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black,
                  // 严格保持素材原始比例：铺满可用区域后按 contain 缩放，
                  // 多出来的上下留黑，不拉伸、也不裁两侧。
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (BuildContext context, Widget? child) {
                      return Opacity(opacity: _frameOpacity, child: child);
                    },
                    child: Transform.scale(
                      scale: _frameScaleOverride ?? 1.0,
                      child: Image.asset(
                        SplashVariant.assetFor(SplashVariant.selected, _frameIndex + 1),
                        fit: BoxFit.contain,
                        width: double.infinity,
                        height: double.infinity,
                        alignment: Alignment.center,
                        gaplessPlayback: true,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ),
                ),
              ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                // 点一下直接跳过开场动画。
                if (_controller.isAnimating) {
                  _controller.stop();
                  widget.onComplete();
                }
              },
              child: Center(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (BuildContext context, Widget? child) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (!_isFrames)
                        Opacity(
                          opacity: _opacityAnimation.value,
                          child: Transform.scale(
                            scale: _scaleAnimation.value,
                            child: SizedBox(
                              width: 220,
                              height: 220,
                              child: CustomPaint(
                                painter: HeartDnaPainter(
                                  draw: _convergeAnim.value,
                                  ladder: _rotateAnim.value,
                                  glow: _glowAnim.value,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (!_isFrames) const SizedBox(height: 34),
                      if (!_isFrames)
                      Opacity(
                        opacity: _taglineInAnimation.value *
                            _taglineOutAnimation.value,
                        child: const Text(
                          'DNA ULTRA',
                          style: TextStyle(
                            color: Color(0xF2FFFFFF),
                            fontSize: AppFontSize.subtitle,
                            letterSpacing: 9,
                            fontWeight: AppWeight.medium,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }
}
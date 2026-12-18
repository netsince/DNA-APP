import 'package:flutter/material.dart';

import '../services/image_storage.dart';
import '../theme/tokens.dart';
import 'liquid_glass.dart';

/// 全局画布：给所有页面垫一层深色渐变底；用户可在设置里换成自己的图片。
///
/// 玻璃质感靠「背景有层次 + 前景半透明」才成立。用户没设图时用三段渐变
/// （左上偏亮、右下偏深）制造柔和光照方向；设了图就在图上压一层同色渐变，
/// 既保留图片的层次，又保证正文对比度。
///
/// 深色配色由 [AppSurfaces] 派生，用户在「界面配色」里换底色时这里一起变。
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child, this.imageRef = ''});

  final Widget child;

  /// 应用背景图引用（绝对路径；空串 = 纯渐变）。
  final String imageRef;

  @override
  Widget build(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final Color top = Color.lerp(AppSurfaces.canvasDark, Colors.white, 0.02)!;
    final Color bottom = Color.lerp(AppSurfaces.canvasDark, Colors.black, 0.25)!;
    final ImageProvider? bg =
        imageRef.isEmpty ? null : ImageStorage.instance.providerForRef(imageRef);
    // 按屏宽解码：一张 4K 图整张解进内存，启动第一帧会明显卡一下；
    // 只解到屏幕物理宽度，肉眼没差别，内存和首帧都省下来。
    final MediaQueryData mq = MediaQuery.of(context);
    final int decodeWidth =
        (mq.size.width * mq.devicePixelRatio).round().clamp(320, 2560);

    if (bg == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? <Color>[top, AppSurfaces.canvasDark, bottom]
                : const <Color>[
                    Color(0xFFF8FAFD),
                    Color(0xFFEDF1F7),
                  ],
            stops: dark ? const <double>[0.0, 0.55, 1.0] : null,
          ),
        ),
        child: child,
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // 背景单独成层：启动动画、列表滚动这些每帧都在动的前景，
        // 不会连带把整张全屏大图和压暗渐变重新合成一遍 —— 这是之前
        // 启动掉帧的主要来源。
        RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Positioned.fill(
                child: Image(
                  image: ResizeImage(
                    bg,
                    width: decodeWidth,
                    allowUpscaling: false,
                  ),
                  fit: BoxFit.cover,
                  // 人物图头顶比脚下重要：居中裁切容易把脸切掉一截。
                  alignment: Alignment.topCenter,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                  errorBuilder:
                      (BuildContext ctx, Object error, StackTrace? stack) =>
                          const ColoredBox(color: Color(0xFF080A0D)),
                ),
              ),
              // 压暗：玻璃要「吃」到层次，正文还得看得清。
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[
                          Colors.black.withValues(alpha: 0.34),
                          AppSurfaces.canvasDark.withValues(alpha: 0.52),
                          AppSurfaces.canvasDark.withValues(alpha: 0.68),
                        ],
                        stops: const <double>[0.0, 0.55, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        child,
      ],
    );
  }
}


/// 全局画布的**值**：把「当前背景图引用」下发给需要自己铺底的透明路由。
///
/// ## 为什么需要它
///
/// 画布（[AppBackdrop]）挂在 `MaterialApp.builder`，位置在 Navigator **之上**，
/// 所以每个页面的 Scaffold 底色都是透明的，看到的底色其实是这一层。
/// 普通路由不透明，落定后下层的页面不再绘制，不会有问题；
/// 但像图标飞行、容器变换这类 `opaque: false` 的路由（飞行过程中要透出原页），
/// 如果页面自己不铺底，落定后上一页的文字会从半透明卡片缝隙里透出来——
/// 看上去就是两页叠在一起的重影。
///
/// 透明路由用 [AppBackdrop] 自己再铺一层同款画布即可；这里只负责把
/// 「用户设了什么背景图」这一条信息传下去，免得每个调用方都扛一个 controller。
class AppCanvas extends InheritedWidget {
  const AppCanvas({super.key, required this.imageRef, required super.child});

  /// 应用背景图引用（空串 = 纯渐变），与 `MaterialApp.builder` 里那份同源。
  final String imageRef;

  static AppCanvas? _maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppCanvas>();

  /// 取当前画布的背景图引用；不在 [AppCanvas] 之下（例如社区岛自建
  /// MaterialApp）时回落纯渐变。
  static String imageRefOf(BuildContext context) =>
      _maybeOf(context)?.imageRef ?? '';

  @override
  bool updateShouldNotify(AppCanvas oldWidget) =>
      oldWidget.imageRef != imageRef;
}

/// 玻璃面板：半透明填充 + 1px 高光描边 + 可选柔光投影。
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = AppInsets.card,
    this.borderRadius = AppRadius.mdAll,
    this.elevated = false,
    this.blur = false,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;

  /// 是否带 [AppShadows.glass] 投影（浮层/主卡片用）。
  final bool elevated;

  /// 是否做背景模糊（真玻璃）。详情页/对话框这类固定面板才开；
  /// 长列表里每张卡都开会让 GPU 每帧多次离屏合成。
  final bool blur;

  final bool clip;

  @override
  Widget build(BuildContext context) {
    return LiquidGlass(
      padding: padding,
      borderRadius: borderRadius,
      blur: blur ? 18 : 0,
      elevated: elevated,
      tint: Theme.of(context).colorScheme.primary,
      child: child,
    );
  }
}

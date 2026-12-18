import 'package:animations/animations.dart';
import 'package:flutter/material.dart';

import 'package:dna/theme/tokens.dart';
import 'package:dna/widgets/liquid_glass.dart';

/// 容器变换跳转:点击处的小容器平滑放大为整页,返回时缩回原位。
///
/// ## 用在哪
///
/// **「卡片/按钮 → 它的详情或编辑页」**这种存在明确"源容器"的跳转:
/// 角色卡 → 角色编辑、服务商卡 → 服务商编辑、聊天入口卡 → 聊天页。
///
/// **不要用在没有源容器的层级浏览**(如设置 → 子设置页):
/// 那种场景应继续使用 [MaterialPageRoute] 走平台原生转场。
///
/// ## 为什么统一走这个封装
///
/// * 时长 / 曲线 / 颜色从 [AppMotion] 与当前主题取,全应用一致;
/// * 关闭态底色对齐卡片,飞行中不闪色;
///   指定(如 AppBar 图标按钮传标题栏背景色 ⇒ 静止隐形);
/// * 泛型默认 `bool`,约定回传「页面内是否发生了修改」,
///   列表页据此决定是否刷新(与既有 `push().then()` 习惯对齐)。
///
/// ## 性能说明
///
/// 飞行动画期间目标页**已经在树里**(实测:飞行中段即可 find 到
/// 目标页),所以目标页首帧构建的成本会计入起飞那一帧——
/// 特别重的页面请保持懒构建,或把重活延后到首帧之后。
class AppContainer<T extends Object?> extends StatelessWidget {
  const AppContainer({
    super.key,
    required this.closedBuilder,
    required this.openBuilder,
    this.closedShape,
    this.duration,
    this.tappable = true,
    this.onClosed,
    this.closedGlass = true,
  });

  /// 关闭态:列表里的卡片 / 按钮(原样搬入,不再包 InkWell)。
  ///
  /// 注意:点击行为由容器接管,**不要**在这里再套一层
  /// InkWell/GestureDetector,否则水波纹与飞行动画会打架。
  final Widget Function(BuildContext context, VoidCallback open) closedBuilder;

  /// 打开态:全屏目标页。`action` 即"关闭并缩回原位"。
  ///
  /// 签名沿用 [OpenContainer] 的 `CloseContainerActionCallback<T>`:
  /// `action({T? returnValue})`——可无参关闭,也可回传结果
  /// (由 [onClosed] 接收)。调用方把参数标注为 `VoidCallback` 也兼容
  /// (函数子类型),只在需要回传时标注完整类型。
  final Widget Function(
    BuildContext context,
    CloseContainerActionCallback<T> close,
  )
  openBuilder;

  /// 关闭态形状(与卡片圆角一致,飞行中圆角从它插值到 0)。
  final ShapeBorder? closedShape;

  /// 覆盖默认时长(一般不用传)。
  final Duration? duration;

  /// false = 容器不自动接管点击,由 closedBuilder 里的控件自行调 `open`。
  ///
  /// 用于点击前需要校验(目标可能已被删除等)的场景:
  /// 传入 `tappable: false`,在 closedBuilder 拿到 `open` 回调,
  /// 校验通过后再调它起飞。
  final bool tappable;

  /// 容器关闭(缩回原位)时回传的结果,透传给 [OpenContainer.onClosed]。
  final void Function(T? result)? onClosed;

  /// 关闭态外框是否由本容器自己铺一层 [LiquidGlass]。
  ///
  /// 默认 true：卡片本身就是玻璃。侧边栏那几行外面已经套了统一的玻璃
  /// 外壳,这里必须传 false —— 否则两层玻璃叠在一起,会多出一圈内描边,
  /// 看上去像"框里又有一个框"。
  final bool closedGlass;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    // OpenContainer 不读全局 cardTheme:封闭态的形状/底色手动对齐,
    // 保证它替换 Card 后,静止外观与改造前一致。
    final CardThemeData card = theme.cardTheme;
    final ShapeBorder closed = closedShape ??
        card.shape ??
        RoundedRectangleBorder(borderRadius: AppRadius.mdAll);
    final BorderRadius closedRadius = closed is RoundedRectangleBorder
        ? closed.borderRadius.resolve(Directionality.of(context))
        : AppRadius.mdAll;
    return OpenContainer<T>(
      transitionDuration: duration ?? AppMotion.transform,
      transitionType: ContainerTransitionType.fade,
      // 封闭态改由 LiquidGlass 画（厚度渐变 + 高光 + 折射边）:
      // 这里底色必须透明,否则玻璃下面会垫一层死色,高光就浮不起来。
      closedColor: Colors.transparent,
      middleColor: cs.surface,
      openColor: cs.surface,
      closedElevation: card.elevation ?? 0,
      openElevation: 0,
      closedShape: closed,
      closedBuilder: (BuildContext context, VoidCallback open) {
        final Widget inner = closedBuilder(context, open);
        if (!closedGlass) return inner;
        return LiquidGlass(
          borderRadius: closedRadius,
          tint: cs.primary,
          // 真玻璃：卡片后面就是应用背景，糊一下才有厚度。
          blur: 14,
          lite: true,
          fill: Theme.of(context).brightness == Brightness.dark
              ? AppSurfaces.glassFillWeak
              : null,
          child: inner,
        );
      },
      openBuilder: openBuilder,
      tappable: tappable,
      onClosed: onClosed,
    );
  }
}

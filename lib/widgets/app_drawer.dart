import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'liquid_glass.dart';
import 'glass_quality.dart';
import '../pages/search_page.dart';
import '../state/app_controller.dart';
import 'app_container.dart';
import 'app_section.dart';
import 'drawer_cover.dart';
import 'package:dna/widgets/fit_text.dart';

export 'app_section.dart' show AppSection;

class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    required this.controller,
    required this.current,
    this.persistent = false,
  });

  final AppController controller;
  final AppSection current;

  /// 常驻模式：横屏时侧边栏固定显示，不弹抽屉，因此点击导航项不执行 pop。
  final bool persistent;

  void _navigate(BuildContext context, AppSection target) {
    // 同栏目:仅收抽屉,不切换。
    if (target == current) {
      if (!persistent) Navigator.of(context).pop();
      return;
    }
    // 栏目切换交给栏目壳:抽屉(纵向,按自上而下顺序)滑胶片,
    // 首页 → 世界会依次掠过群聊、我家、身份。框架(侧边栏/标题栏/
    // 底栏)固定在壳上不动,只有内容区在滑。
    // 先记下壳,再收抽屉(两段动画同帧并行);常驻模式无需收。
    final AppSectionShellState? shell = AppSectionShell.maybeOf(context);
    if (!persistent) Navigator.of(context).pop();
    shell?.navigateTo(target);
  }

  @override
  Widget build(BuildContext context) {
    // 常驻模式：直接返回内容（不带 Drawer 的半透明遮罩 / 滑入动画），
    // 由栏目壳（[AppSectionShell]）把它作为固定侧边栏嵌入布局。
    if (persistent) {
      return buildContent(context);
    }
    // 抽屉本体不能铺自己的底色:铺了就等于在玻璃后面垫一块不透明板,
    // 下面的页面一点都透不上来。底色交给 buildContent 里的玻璃背板。
    return Drawer(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: buildContent(context),
    );
  }

  /// 侧边栏内容。常驻模式下由外层（[AppScaffold]）直接嵌入布局。
  Widget buildContent(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool dark = theme.brightness == Brightness.dark;
    // 整块侧栏是一面高透玻璃:底层只压一层薄色 + 背景模糊。
    // 之前这里是不透明的 surfaceContainerLow,导航项叠多少层玻璃
    // 都像实心色块,后面的页面透不上来。
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: ClipRect(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: GlassQualityStore.instance.blurSigma,
                sigmaY: GlassQualityStore.instance.blurSigma,
              ),
              child: ColoredBox(
                color: dark
                    ? theme.colorScheme.surface.withValues(alpha: 0.42)
                    : Colors.white.withValues(alpha: 0.58),
              ),
            ),
          ),
        ),
        Material(
          color: Colors.transparent,
          child: ListView(
            padding: EdgeInsets.zero,
            children: <Widget>[
          // 封面：星野 + 光晕 + LOGO + 英文小标与「与汝共奏」。
          // 星点与光晕都是绘制出来的，跟着界面配色变色，不含位图。
          const RepaintBoundary(child: DrawerCover()),
          // 搜索是独立界面(不是栏目):从侧边栏这一行**容器变换**
          // 长出搜索页,关闭时缩回原位——与卡片、右上角按钮同一族
          // 动效。抽屉模式下先收抽屉再起飞(两段动画同帧并行)。
          // 搜索行只留一层胶囊玻璃：
          //   外层 AppContainer 自己铺玻璃（closedGlass 默认 true，形状取自
          //   closedShape），里面**不再**套 _glassShell。之前两层都在画：
          //   AppContainer 拿 cardTheme.shape 当外框（圆角 12 + 1px 描边），
          //   _glassShell 又铺一层圆角 8 的玻璃，于是截图上就是"方框里套个框"。
          // 形状统一成 999 胶囊，外圈那圈描边也就不再画（RoundedRectangleBorder
          // 不带 side 时 Material 不描边）。
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xxs,
            ),
            child: AppContainer<bool>(
              // 点击由 ListTile 自己发起(保留水波纹),容器不抢手势。
              tappable: false,
              closedShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
              closedBuilder: (BuildContext context, VoidCallback open) => ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
                leading: Icon(
                  Icons.search_outlined,
                  color: dark
                      ? AppSurfaces.inkSecondary
                      : AppSurfaces.canvasDark.withValues(alpha: 0.72),
                ),
                title: FitText(
                  '搜索',
                  style: TextStyle(
                    color: dark
                        ? AppSurfaces.inkSecondary
                        : AppSurfaces.canvasDark.withValues(alpha: 0.72),
                  ),
                ),
                onTap: () {
                  if (!persistent) Navigator.of(context).pop();
                  open();
                },
              ),
              openBuilder: (BuildContext context, VoidCallback close) =>
                  SearchPage(controller: controller),
            ),
          ),
          _navTile(
            dark: dark,
            icon: Icons.home_outlined,
            label: '首页',
            selected: current == AppSection.home,
            onTap: () => _navigate(context, AppSection.home),
          ),
          _navTile(
            dark: dark,
            icon: Icons.forum_outlined,
            label: '群聊',
            selected: current == AppSection.groupChats,
            onTap: () => _navigate(context, AppSection.groupChats),
          ),
          _navTile(
            dark: dark,
            icon: Icons.people_outline,
            label: '我家',
            selected: current == AppSection.myHome,
            onTap: () => _navigate(context, AppSection.myHome),
          ),
          _navTile(
            dark: dark,
            icon: Icons.photo_library_outlined,
            label: '朋友圈',
            selected: current == AppSection.moments,
            onTap: () => _navigate(context, AppSection.moments),
          ),
          // 顺序 = AppSection 枚举顺序（也是纵向滑动的胶片顺序）：
          // 身份排在「世界」下面。
          _navTile(
            dark: dark,
            icon: Icons.public_outlined,
            label: '世界',
            selected: current == AppSection.world,
            onTap: () => _navigate(context, AppSection.world),
          ),
          _navTile(
            dark: dark,
            icon: Icons.person_outline,
            label: '身份',
            selected: current == AppSection.identity,
            onTap: () => _navigate(context, AppSection.identity),
          ),
          // 「社区」可在设置里整体关掉：关掉后侧边栏（含横屏常驻侧栏）里
          // 不再出现这一行，也不做任何预热。
          if (controller.settings.enableCommunity)
            _navTile(
              dark: dark,
            icon: Icons.explore_outlined,
              label: '社区',
              selected: current == AppSection.community,
              onTap: () => _navigate(context, AppSection.community),
            ),
          _navTile(
            dark: dark,
            icon: Icons.settings_outlined,
            label: '设置',
            selected: current == AppSection.settings,
            onTap: () => _navigate(context, AppSection.settings),
          ),
            ],
          ),
        ),
      ],
    );
  }

  /// 玻璃胶囊外壳：导航项统一套一层半透明玻璃，选中态更实、描边更亮。
  Widget _glassShell({
    required bool selected,
    required Widget child,
    double? lightAngle,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xxs,
      ),
      child: LiquidGlass(
        // 侧栏一列有好几个，用轻量档：少 caustic 圈与顶部柔光
        lite: !selected,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        fill: selected
            ? AppSurfaces.glassFillStrong
            : AppSurfaces.glassFillWeak,
        tint: AppSurfaces.glassBorder,
        intensity: selected ? 1.15 : 0.85,
        // 只给选中项做真实后景模糊：一列导航里最多一块，代价可控。
        blur: selected ? 14 : 0,
        elevated: selected,
        lightAngleOverride: lightAngle,
        child: child,
      ),
    );
  }

  /// 侧边栏导航项。
  Widget _navTile({
    required bool dark,
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    // 亮色主题下 inkPrimary 是近白色，压在浅色玻璃上等于看不见，
    // 所以按主题亮度取一对颜色：暗色用白系，亮色用画布深色系。
    final Color strong = dark ? AppSurfaces.inkPrimary : AppSurfaces.canvasDark;
    final Color weak = dark
        ? AppSurfaces.inkSecondary
        : AppSurfaces.canvasDark.withValues(alpha: 0.72);
    final Color ink = selected ? strong : weak;
    return _glassShell(
      selected: selected,
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        selected: selected,
        selectedTileColor: Colors.transparent,
        leading: Icon(icon, color: ink),
        title: FitText(
          label,
          style: TextStyle(
            color: ink,
            fontWeight: selected ? AppWeight.medium : AppWeight.regular,
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}

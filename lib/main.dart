import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:dynamic_color/dynamic_color.dart';

import 'pages/auth_page.dart';
import 'pages/chat_page.dart';
import 'state/app_controller.dart';
import 'widgets/animated_font_scale.dart';
import 'theme/app_localizations.dart';
import 'theme/tokens.dart';
import 'utils/platform_capabilities.dart';
import 'island_app/community_preload.dart';
import 'pages/oobe_page.dart';
import 'bootstrap_app.dart';
import 'pages/splash/splash_animations.dart';
import 'pages/splash_page.dart';
import 'services/resume_service.dart';
import 'utils/ui_feedback.dart';
import 'widgets/app_section.dart';
import 'services/openai_service.dart';
import 'services/settings_service.dart';
import 'services/ta_service.dart';
import 'services/startup_update_check.dart';
import 'package:dna/widgets/fit_text.dart';

Future<void> main() async {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      // 图片缓存上限：Flutter 默认 1000 张 / 100MB，对聊天场景偏大。
      // 立绘、头像、表情都是大图，实际一个会话滚一屏也就几十张，
      // 条目数根本用不满；收窄到 240 张 / 96MB，减少长时间使用后的
      // 内存与显存占用，字节上限基本不动以免误伤大图缓存。
      PaintingBinding.instance.imageCache
        ..maximumSize = 240
        ..maximumSizeBytes = 96 << 20;

      final controller = AppController(
        settingsService: SettingsService(),
        openAiService: OpenAiService(),
        taService: TaService(),
      );
      // 注意：这里**不再** await controller.initialize()。
      // 数据初始化挪到 BootstrapApp 里与开场动画并行 —— 否则窗口要等初始化跑完
      // 才出现（实测 8.5–9 秒空窗），动画还没播就已经过去大半。
      FlutterError.onError = (FlutterErrorDetails details) {
        FlutterError.presentError(details);
      };
      ErrorWidget.builder = (FlutterErrorDetails details) {
        return Material(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: FitText(
                '发生错误，应用已切换到保护界面。\n${details.exceptionAsString()}',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        );
      };

      runApp(BootstrapApp(controller: controller));
    },
    (Object error, StackTrace stackTrace) {
      debugPrint('Uncaught zone error: $error\n$stackTrace');
    },
  );
}

class DnaApp extends StatefulWidget {
  const DnaApp({
    super.key,
    required this.controller,
    this.skipSplash = false,
  });

  final AppController controller;

  /// 开场动画已在 [BootstrapApp] 里播过：直接进主界面。
  final bool skipSplash;

  static const Color _fallbackSeed = AppColors.seed;

  @override
  State<DnaApp> createState() => _DnaAppState();
}

class _DnaAppState extends State<DnaApp> {
  @override
  void initState() {
    super.initState();
    widget.controller.settingsChanges.addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    widget.controller.settingsChanges.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onSettingsChanged() => setState(() {});

  static ThemeMode _resolveThemeMode(String mode) {
    switch (mode) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  @override
  Widget build(BuildContext context) {
    final String accentMode = widget.controller.settings.accentMode;
    final int? customAccentColor = widget.controller.settings.customAccentColor;

    if (accentMode == 'custom') {
      // 自定义：用用户指定颜色作为种子，统一生成整套 Material 3 配色。
      final Color seed = customAccentColor != null
          ? Color(customAccentColor)
          : DnaApp._fallbackSeed;
      final ColorScheme lightColorScheme = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.light,
      );
      final ColorScheme darkColorScheme = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.dark,
      );
      return _buildMaterialApp(lightColorScheme, darkColorScheme);
    }

    // 自动：主界面跟随系统动态取色（Monet），取不到则用默认种子色。
    return DynamicColorBuilder(
      // dynamic_color 插件回调给的是 **Flutter 自带**的 ColorScheme，而应用的
      // Material 来自 material_ui 包（Flutter 3.50 起把 Material 拆成独立包，
      // 两者的 ColorScheme 是不同的类，不能直接赋值）。
      // 用动态配色的 primary 当种子重算一套：Material You 本来就是从种子色
      // 推导整套色板，观感一致；逐字段搬运做不到（material_ui 的构造参数是
      // 私有字段，外部无法按名赋值）。
      // 参数类型由 DynamicColorBuilder 推断（来自 Flutter 自带的 ColorScheme），
      // 不显式标注就不用 import 那个已弃用的 material.dart。
      builder: (lightDynamic, darkDynamic) {
        if (lightDynamic != null || darkDynamic != null) {
          final Color dynamicSeed = (lightDynamic ?? darkDynamic)!.primary;
          return _buildMaterialApp(
            ColorScheme.fromSeed(
              seedColor: dynamicSeed,
              brightness: Brightness.light,
            ),
            ColorScheme.fromSeed(
              seedColor: dynamicSeed,
              brightness: Brightness.dark,
            ),
          );
        }
        final ColorScheme lightColorScheme = ColorScheme.fromSeed(
          seedColor: DnaApp._fallbackSeed,
          brightness: Brightness.light,
        );
        final ColorScheme darkColorScheme = ColorScheme.fromSeed(
          seedColor: DnaApp._fallbackSeed,
          brightness: Brightness.dark,
        );
        return _buildMaterialApp(lightColorScheme, darkColorScheme);
      },
    );
  }

  Widget _buildMaterialApp(
    ColorScheme lightColorScheme,
    ColorScheme darkColorScheme,
  ) {
    return MaterialApp(
      title: 'Duet Nurturing Ally',
      debugShowCheckedModeBanner: false,
      // 跟随系统语言：locale 不设，由 supportedLocales 决定能落到哪些语言。
      localizationsDelegates: kLocalizationsDelegates,
      supportedLocales: kSupportedLocales,
      themeMode: _resolveThemeMode(widget.controller.settings.themeMode),
      theme: _buildTheme(lightColorScheme, _fontFamily),
      darkTheme: _buildTheme(darkColorScheme, _fontFamily),
      // 全局字号档位：0 = 跟随系统（原样放行），1..5 = 绝对倍率。
      //
      // 挂在 MaterialApp.builder（位于 Navigator 之上）⇒ 所有路由一起变，
      // **包括社区那一整块岛**（它内嵌在主应用里、共享同一个 MaterialApp）。
      // 社区这次不做豁免：只豁免"不该动的布局"，字本身跟着放大。
      //
      // 换档时由 AnimatedFontScale 把倍率插值过去（字是"长"过去的，
      // 不是"跳"过去的）；静止时不产生任何额外覆盖。
      builder: (BuildContext context, Widget? child) => AnimatedFontScale(
        step: widget.controller.settings.fontSizeStep,
        child: child ?? const SizedBox.shrink(),
      ),
      home: AppRoot(
        controller: widget.controller,
        skipSplash: widget.skipSplash,
      ),
    );
  }

  /// 当前字体族：`null` = 跟随系统字体（默认），否则内置思源黑体。
  String? get _fontFamily =>
      AppFont.familyFor(widget.controller.settings.fontFamilyMode);

  /// 由配色方案构建完整主题。
  ///
  /// 所有视觉规范集中在此处定义(参见 `DESIGN_SPEC.md`),业务代码不再手写
  /// 卡片圆角/描边/间距,避免同类元素在不同页面长得不一样。
  ///
  /// 字体:[fontFamily] 为 `null` 时**跟随系统字体** —— 手机主题引擎改写的
  /// 那套,用户自己挑的字体不会被应用覆盖(默认);传 `AppFont.family` 则用
  /// 内置**思源黑体**(Source Han Sans / Noto Sans SC,Regular 400 + Medium
  /// 500),后者根治「中英混排跳字体」「假粗」「跨平台不一致」三个问题,
  /// 代价是不跟随系统主题字体。两者在「设置 → 界面与显示 → 字体」里切换。
  static ThemeData _buildTheme(ColorScheme cs, String? fontFamily) {
    final ThemeData base = ThemeData(
      colorScheme: cs,
      useMaterial3: true,
      fontFamily: fontFamily,
    );
    return ThemeData(
      colorScheme: cs,
      useMaterial3: true,
      fontFamily: fontFamily,

      // 桌面端:控件按鼠标操作收紧一档(触屏保持标准密度)。
      // 桌面上指针比手指精确得多,标准密度的行高与内边距偏松,
      // 一屏能看的内容太少。
      visualDensity: PlatformCapabilities.isDesktop
          ? VisualDensity.compact
          : VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),

      // 卡片:扁平 + 细描边(全局统一,替代各页面 235 处手写样式)。
      // 卡片改用 M3 的表面色阶表达层级（卡片 surfaceContainerLow、页面 surface），
      // 不再靠 1px 描边分区 —— 描边是 Web 卡片的语言。
      cardTheme: CardThemeData(
        elevation: AppElevation.flat,
        margin: const EdgeInsets.only(bottom: AppSpacing.lg),
        color: cs.surfaceContainerLow,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        clipBehavior: Clip.antiAlias,
      ),

      // 应用栏:无阴影、左对齐标题;内容滚到栏下方时抬一档色阶(scrolled-under),
      // 让"内容在栏下面滚"这件事看得出来。
      appBarTheme: AppBarTheme(
        elevation: AppElevation.flat,
        scrolledUnderElevation: 3,
        centerTitle: false,
        backgroundColor: cs.surface,
        foregroundColor: cs.onSurface,
      ),

      // 列表项:保持 Material 默认密度(此前 minVerticalPadding 被设为 8、
      // contentPadding 垂直设为 8,导致侧边栏等列表项间距翻倍、过于松散)。
      listTileTheme: const ListTileThemeData(contentPadding: AppInsets.tile),

      // 输入框:统一圆角与内边距,使用描边风格而非填充。
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cs.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: AppBorder.card(cs),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: AppBorder.card(cs),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: BorderSide(color: cs.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: BorderSide(color: cs.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: BorderSide(color: cs.error, width: 1.5),
        ),
      ),

      // 分割线:统一颜色。
      dividerTheme: DividerThemeData(
        color: AppBorder.color(cs),
        thickness: 1,
        space: 1,
      ),

      // 提示条:浮动样式,统一圆角。
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.xsAll),
      ),

      // 对话框:统一圆角。
      dialogTheme: DialogThemeData(
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      ),

      // 底部抽屉:统一顶部圆角。
      bottomSheetTheme: const BottomSheetThemeData(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.topRounded),
      ),

      // 弹窗菜单:统一圆角。
      popupMenuTheme: PopupMenuThemeData(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.smAll),
      ),

      // 文字层级:把 Material 默认字号重映射到项目自己的 6 档字号阶。
      //
      // 默认 M3 的问题:titleLarge=22 被当成卡片小标题用(实际应为 16),
      // 而 14px 上挤了 3 个级别、16→22 之间断层 6px。这里按 AppFontSize
      // 重新映射,保证语义与视觉一一对应(参见 DESIGN_SPEC.md 字号章节)。
      textTheme: _buildTextTheme(base.textTheme),
    );
  }

  /// 按 [AppFontSize] 六档重映射 Material `TextTheme`。
  ///
  /// | 槽位          | 字号 | 用途                       |
  /// |---------------|------|----------------------------|
  /// | `headlineMedium` | 24 | 大标题(启动页、空状态)     |
  /// | `headlineSmall`  | 20 | 页面标题(全屏页、OOBE)     |
  /// | `titleLarge`     | 16 | 小标题(卡片分区)           |
  /// | `titleMedium`    | 16 | 小标题(对话框/列表)        |
  /// | `titleSmall`     | 14 | 强调正文                   |
  /// | `bodyLarge`      | 16 | 大号正文(输入框)           |
  /// | `bodyMedium`     | 14 | 正文(默认)                 |
  /// | `bodySmall`      | 12 | 说明文字                   |
  /// | `labelLarge`     | 14 | 按钮文字                   |
  /// | `labelMedium`    | 12 | 次要标签                   |
  /// | `labelSmall`     | 11 | 极小标注(时间戳、角标)     |
  /// 按 [AppFontSize] 六档重映射 Material `TextTheme`。
  ///
  /// 实现已下沉到 [AppTextStyles.buildTextTheme] ——主程序与社区共用同一份，
  /// 否则两边对同一个 `titleLarge` 会得到 16 和 22 两种字号。
  static TextTheme _buildTextTheme(TextTheme base) =>
      AppTextStyles.buildTextTheme(base);
}

class AppRoot extends StatefulWidget {
  const AppRoot({
    super.key,
    required this.controller,
    this.skipSplash = false,
  });

  final AppController controller;

  /// 开场动画已由启动外壳播过。
  final bool skipSplash;

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> with WidgetsBindingObserver {
  /// 本次启动实际要播的开场动画。
  ///
  /// 不是直接读设置里的 id：引导没走完时一律用首次启动的动画
  /// （见 [effectiveSplashAnimation]）。渲染与「要不要遮挡主界面」都看它，
  /// 才不会出现「遮罩按设置判断、动画按另一套判断」的错位。
  SplashAnimationSpec get _splashSpec => effectiveSplashAnimation(
        storedId: widget.controller.settings.splashAnimation,
        completedOobe: widget.controller.settings.completedOobe,
      );

  bool _showSplash = true;
  bool _showHome = false;
  bool _requireAuth = false;
  bool _authPassed = false;
  bool _hasBeenPaused = false;

  DateTime? _pausedTime;

  /// 本次冷启动是否已经尝试过「自动继续上次聊天」。
  ///
  /// 只尝试**一次**：从聊天页返回、切后台再回前台都不重试 ——
  /// 否则"回来一下又被弹走"会变成日常。
  bool _autoResumeTried = false;

  /// 自动续玩"成功确认"的定时器（见 ResumeService.confirmAttempt）。
  Timer? _resumeConfirmTimer;

  /// 本次页面加载（冷启动/刷新）已展示过网页版提示。
  /// 刷新页面会重建整个 Dart 应用，static 状态随之重置，
  /// 因此「网页彻底关闭再打开」时仍会再次提示。
  static bool _webNoticeShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _showHome = widget.controller.settings.completedOobe;
    // Web 端不支持生物识别，强制关闭启动认证（否则无法进入应用）。
    _requireAuth =
        PlatformCapabilities.biometricAuthSupported &&
        widget.controller.settings.requireAuthForApp;
    // 开场动画：BootstrapApp 已经播过就直接进主界面；否则按设置播。
    // 'none' 表示不播。
    _showSplash = !widget.skipSplash && _splashSpec.enabled;
    widget.controller.settingsChanges.addListener(_onControllerChanged);
    // 启动后检查一次更新（可在「高级 → setupdatepage」关闭）。
    // 放在首帧之后发起，不阻塞启动。
    StartupUpdateCheck.schedule(context, widget.controller);
    // 社区（岛）的隐藏预热：首屏之后在后台把岛的初始化与「推荐」首屏数据
    // 做掉，用户点「社区」时不再转圈。关闭社区时不预热。
    _scheduleCommunityPreload();
    // 自动续玩：关掉开场动画时首帧就能尝试；开着的话等 _onSplashComplete。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeAutoResume();
    });
    // 网页版每次打开页面（冷启动/刷新）只弹一次预览提示。
    if (kIsWeb && !_webNoticeShown) {
      _webNoticeShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showWebNotice();
      });
    }
  }

  void _showWebNotice() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.info_outline,
                    color: Theme.of(sheetContext).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: FitText(
                      '欢迎使用网页版（预览版）',
                      style: TextStyle(
                        fontSize: AppFontSize.subtitle,
                        fontWeight: AppWeight.medium,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const _WebNoticeItem(
                icon: Icons.cloud_upload_outlined,
                title: '请手动备份数据',
                detail:
                    '网页版数据保存在浏览器中，清理浏览器数据会导致数据丢失。建议在「设置 → 数据管理 → 导出全部数据」中定期手动备份。',
              ),
              const SizedBox(height: 12),
              const _WebNoticeItem(
                icon: Icons.block_outlined,
                title: '部分功能已禁用',
                detail: '语音输入、语音合成、生物识别锁定等功能在网页版中不可用（设置中已置灰）。',
              ),
              const SizedBox(height: 12),
              const _WebNoticeItem(
                icon: Icons.science_outlined,
                title: '预览版',
                detail: '当前为预览版本，功能与体验可能仍在调整，请以实际使用为准。',
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const FitText('我知道了'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _resumeConfirmTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    debugPrint(
      'Lifecycle: $state, requireAuth: $_requireAuth, authPassed: $_authPassed, hasBeenPaused: $_hasBeenPaused',
    );

    if (state == AppLifecycleState.paused) {
      // 记录进入后台的时间
      _pausedTime = DateTime.now();
      _hasBeenPaused = true;
      debugPrint('Lifecycle: App paused at $_pausedTime');
    } else if (state == AppLifecycleState.resumed) {
      // 只有真正从后台切回前台（之前执行过paused）才需要验证
      if (_hasBeenPaused && _requireAuth && _authPassed) {
        debugPrint(
          'Lifecycle: Resumed from background, checking if auth reset needed',
        );
        _hasBeenPaused = false;

        // 只有在后台停留超过1秒才需要重新验证（避免快速切换）
        if (_pausedTime != null) {
          final Duration diff = DateTime.now().difference(_pausedTime!);
          debugPrint('Lifecycle: Time in background: ${diff.inSeconds}s');
          if (diff.inSeconds >= 1) {
            debugPrint('Lifecycle: Resetting auth state');
            setState(() => _authPassed = false);
          }
        }
      }
    }
  }

  void _onControllerChanged() {
    final bool newShowHome = widget.controller.settings.completedOobe;
    final bool newRequireAuth =
        PlatformCapabilities.biometricAuthSupported &&
        widget.controller.settings.requireAuthForApp;
    if ((newShowHome != _showHome || newRequireAuth != _requireAuth) &&
        mounted) {
      setState(() {
        _showHome = newShowHome;
        _requireAuth = newRequireAuth;
      });
    }
    // 用户在设置里重新打开社区：补一次预热（已预热过则内部直接返回）。
    _scheduleCommunityPreload();
  }

  /// 安排社区的隐藏预热。
  ///
  /// 两道闸门：**已过开屏**（用户已经/即将看到主界面）且**社区是开着的**。
  /// 未完成 OOBE 的新用户不做预热 —— 那会儿他还在填表，预热纯属浪费流量。
  void _scheduleCommunityPreload() {
    if (_showSplash || !_showHome) return;
    CommunityPreload.instance.schedule(
      enabled: () => widget.controller.settings.enableCommunity,
    );
  }

  void _onSplashComplete() {
    if (mounted) {
      setState(() => _showSplash = false);
    }
    _scheduleCommunityPreload();
    // 开屏结束到主界面是 500ms 的淡出（见 build 里的 AnimatedSwitcher）。
    // 等它落定再推聊天页，否则"主界面淡入"和"聊天页滑入"两段动画叠一起。
    Timer(const Duration(milliseconds: 520), () {
      if (mounted) _maybeAutoResume();
    });
  }

  void _onAuthPassed() {
    if (mounted) {
      setState(() => _authPassed = true);
    }
    // 应用锁通过可能就是自动续玩的最后一道闸门。
    _maybeAutoResume();
  }

  /// 「自动继续上次聊天」的闸门。
  ///
  /// 判断本身在 [shouldAutoResume] 里（纯函数，可单测）；这里只负责
  /// "条件不够就先等着" —— 开屏结束、解锁通过都会把这里再叫一次。
  /// 注意：条件不满足时**不置位** `_autoResumeTried`，所以不会被提前消费。
  void _maybeAutoResume() {
    if (!mounted) return;
    final AppController controller = widget.controller;
    if (!shouldAutoResume(
      enabled: controller.settings.autoOpenLastChat,
      splashDone: !_showSplash,
      oobeCompleted: _showHome,
      authRequired: _requireAuth,
      authPassed: _authPassed,
      alreadyAttempted: _autoResumeTried,
    )) {
      return;
    }
    _autoResumeTried = true;
    unawaited(_autoResume());
  }

  /// 真正把用户送回上次那场会话。
  ///
  /// 三步都不能省：先消化"上一次没走完的尝试"，再解析目标（失效静默放弃），
  /// 最后推之前立旗子、成功后清旗子 —— 这是防止"崩溃会话把用户焊死在里面"
  /// 的唯一保险（见 ResumeService）。
  Future<void> _autoResume() async {
    final ResumeService resume = ResumeService.instance;

    // ① 上次自动续玩没走到 confirm 就整进程没了 ⇒ 记一次失败。
    final int failures = await resume.consumeStaleAttempt();
    if (failures >= ResumeService.maxStartupFailures) {
      await widget.controller.saveAutoOpenLastChat(false);
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            showSnack(context, '上次的聊天打不开，已暂停自动继续');
          }
        });
      }
      return;
    }

    // ② 指针 → 可打开的目标；会话或角色任一没了就静默放弃（不弹窗）。
    final String? saved = await resume.lastConversationId();
    final ResumeTarget? target = resolveResumeTarget(
      conversationId: saved,
      // 必须是「全部会话」：指针是打开聊天页时无条件记下的，
      // 群聊也会被记。只传单聊列表的话，群聊永远查不到 →
      // 下面那段会当作「会话已删」把指针清掉，群聊自动续玩彻底失效。
      conversations: widget.controller.allConversations,
      tas: widget.controller.tas,
    );
    if (!mounted) return;
    if (target == null) {
      if (saved != null) {
        await resume.clearLast();
      }
      return;
    }

    // ③ 推入用的路由与手动点进聊天完全一致（MaterialPageRoute），
    //    否则"自动进入"会长得像另一个功能。
    await resume.beginAttempt(target.conversationId);
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ChatPage(
          controller: widget.controller,
          conversationId: target.conversationId,
          isGroup: target.isGroup,
        ),
      ),
    );
    _resumeConfirmTimer?.cancel();
    _resumeConfirmTimer = Timer(ResumeService.confirmDelay, () {
      unawaited(resume.confirmAttempt());
    });
  }

  @override
  Widget build(BuildContext context) {
    // 如果需要验证且未通过，显示验证页面
    if (_requireAuth && !_authPassed && !_showSplash) {
      return AuthPage(
        onAuthPassed: _onAuthPassed,
        requireAuthForApp: _requireAuth,
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeOut,
      transitionBuilder: (Widget child, Animation<double> animation) {
        return FadeTransition(opacity: animation, child: child);
      },
      child: _showSplash
          ? SplashPage(
              key: const ValueKey<bool>(true),
              animation: _splashSpec,
              onComplete: _onSplashComplete,
            )
          : IndexedStack(
              key: const ValueKey<bool>(false),
              index: _showHome ? 1 : 0,
              children: <Widget>[
                OobePage(controller: widget.controller),
                AppSectionShell(controller: widget.controller),
              ],
            ),
    );
  }
}

/// 网页版预览提示中的单条说明。
class _WebNoticeItem extends StatelessWidget {
  const _WebNoticeItem({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, size: 20, color: cs.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              FitText(
                title,
                style: const TextStyle(fontWeight: AppWeight.medium),
              ),
              const SizedBox(height: 2),
              FitText(
                detail,
                style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

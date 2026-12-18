// ignore_for_file: deprecated_member_use
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import 'package:dna/theme/font_scale.dart';
import 'package:dna/theme/app_palette.dart';
import 'package:dna/theme/tokens.dart';
import 'package:dna/widgets/glass_quality.dart';
import 'package:dna/services/desktop_extras.dart';
import 'package:dna/pages/splash/splash_variant.dart';
import 'package:dna/services/perf_mode.dart';

import '../../services/app_icon_service.dart';
import '../../services/image_pick_capability.dart';
import '../../services/image_storage.dart';
import '../../state/app_controller.dart';
import 'package:dna/widgets/fit_text.dart';
import 'package:dna/widgets/setting_section.dart';
import 'app_icon_page.dart';

/// 设置 → 界面与显示。
///
/// 由原「主题与颜色」「应用与启动」「聊天界面」三页**合并**而来。
/// 三者本质都是「界面长什么样」,拆成三个入口只会让用户在设置主页多跳两次;
/// 合并后用 [SettingSection] 在页内分区,一次看全。
class AppearanceDisplayPage extends StatefulWidget {
  const AppearanceDisplayPage({super.key, required this.controller});
  final AppController controller;

  @override
  State<AppearanceDisplayPage> createState() => _AppearanceDisplayPageState();
}

class _AppearanceDisplayPageState extends State<AppearanceDisplayPage> {
  static const Color _defaultAccent = AppColors.seed;

  // ---- 主题 ----
  late String _themeMode;
  late String _accentMode;
  int? _customAccentColor;

  // ---- 界面配色（画布/玻璃底色）----
  late String _paletteKey;
  int? _customCanvasColor;
  int? _customGlassColor;

  // ---- 字体 ----
  String _fontFamilyMode = AppFont.modeSystem;

  // ---- 应用与启动 ----
  bool _showSplash = true;
  bool _autoOpenLastChat = false;
  int _fontSizeStep = AppFontScale.followSystem;
  bool _showBottomNav = false;
  bool _enableCommunity = true;
  bool _showExitToMainApp = true;
  String _chatInputStyle = 'capsule';
  bool _chatQuickSidebar = true;
  bool _chatSwipeSwitch = true;
  bool _showTokenDashboard = false;
  String _iconKey = 'default';
  final bool _iconSupported = AppIconService.isSupported || kIsWeb;

  // ---- 聊天界面 ----
  int _chatMaskStrength = 75;
  int _chatBubbleOpacity = 100;
  String _chatBackgroundRef = '';
  bool _halfScreenChat = false;
  bool _dynamicHalfScreen = false;
  bool _showMessageAvatar = true;
  bool _showMessageRetry = true;
  bool _showMessageCopy = true;
  bool _showMessageContinue = true;

  @override
  void initState() {
    super.initState();
    final s = widget.controller.settings;
    _themeMode = s.themeMode;
    _accentMode = s.accentMode;
    _customAccentColor = s.customAccentColor;
    _paletteKey = s.paletteKey;
    _customCanvasColor = s.customCanvasColor;
    _customGlassColor = s.customGlassColor;

    _fontFamilyMode = s.fontFamilyMode;

    _showSplash = s.showSplashAnimation;
    _autoOpenLastChat = s.autoOpenLastChat;
    _fontSizeStep = AppFontScale.clampStep(s.fontSizeStep);
    _showBottomNav = s.showBottomNav;
    _enableCommunity = s.enableCommunity;
    _showExitToMainApp = s.showExitToMainApp;
    _chatInputStyle = s.chatInputStyle;
    _chatQuickSidebar = s.chatQuickSidebar;
    _chatSwipeSwitch = s.chatSwipeSwitch;
    _showTokenDashboard = s.showTokenDashboard;
    _iconKey = s.appIcon;

    _chatMaskStrength = s.chatMaskStrength;
    _chatBubbleOpacity = s.chatBubbleOpacity;
    _chatBackgroundRef = s.chatBackgroundRef;
    _halfScreenChat = s.halfScreenChat;
    _dynamicHalfScreen = s.dynamicHalfScreen;
    _showMessageAvatar = s.showMessageAvatar;
    _showMessageRetry = s.showMessageRetry;
    _showMessageCopy = s.showMessageCopy;
    _showMessageContinue = s.showMessageContinue;
  }

  /// 选一张本地图片作为聊天背景：存进 ImageStorage，写设置，删掉旧图。
  Future<void> _pickChatBackground() async {
    final PickedImage? picked = await const DefaultImagePickCapability()
        .pickAndCrop(context, aspect: null);
    if (picked == null) {
      return;
    }
    final String ref = await ImageStorage.instance.saveBytes(
      taId: '__app__',
      slot: 'chat_bg',
      bytes: picked.bytes,
      ext: picked.extension,
    );
    final String old = _chatBackgroundRef;
    if (old.isNotEmpty && old != ref) {
      await ImageStorage.instance.delete(old);
    }
    await widget.controller.saveChatBackgroundRef(ref);
    if (!mounted) {
      return;
    }
    setState(() => _chatBackgroundRef = ref);
  }

  /// 恢复跟随角色卡立绘。
  Future<void> _clearChatBackground() async {
    final String old = _chatBackgroundRef;
    await widget.controller.saveChatBackgroundRef('');
    if (old.isNotEmpty) {
      await ImageStorage.instance.delete(old);
    }
    if (!mounted) {
      return;
    }
    setState(() => _chatBackgroundRef = '');
  }

  /// 当前自定义背景的缩略图；未设置或读不到文件时返回 null。
  Widget? _chatBackgroundThumb() {
    final ImageProvider? provider =
        ImageStorage.instance.providerForRef(_chatBackgroundRef);
    if (provider == null) {
      return null;
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 72,
        height: 48,
        child: Image(
          image: ResizeImage(provider, width: 256, height: 256),
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  AppIconOption get _currentIcon {
    for (final AppIconOption opt in AppIconService.availableOptions) {
      if (opt.key == _iconKey) return opt;
    }
    return AppIconOption.defaultIcon;
  }

  Color get _currentCustomColor =>
      _customAccentColor != null ? Color(_customAccentColor!) : _defaultAccent;

  Future<void> _saveQuickButtons() =>
      widget.controller.saveMessageQuickButtons(
        showAvatar: _showMessageAvatar,
        showRetry: _showMessageRetry,
        showCopy: _showMessageCopy,
        showContinue: _showMessageContinue,
      );

  Future<void> _selectTheme(String mode) async {
    if (_themeMode == mode) return;
    setState(() => _themeMode = mode);
    await widget.controller.saveThemeMode(mode);
  }

  Future<void> _selectAccentMode(String mode) async {
    if (_accentMode == mode) return;
    setState(() => _accentMode = mode);
    await widget.controller.saveAccentMode(mode);
  }

  /// 切换字体：跟随系统 / 内置思源黑体。
  ///
  /// 主题由 `DnaApp` 按 `settings.fontFamilyMode` 重建，保存后立刻生效
  /// （不需要重启）。
  Future<void> _selectFontFamily(String mode) async {
    if (_fontFamilyMode == mode) return;
    setState(() => _fontFamilyMode = mode);
    await widget.controller.saveFontFamilyMode(mode);
  }

  /// 切换聊天输入栏样式：胶囊 / 经典（0.2.0 旧样式）。
  Future<void> _selectChatInputStyle(String style) async {
    if (_chatInputStyle == style) return;
    setState(() => _chatInputStyle = style);
    await widget.controller.saveChatInputStyle(style);
  }

  Future<Color?> _showColorPicker({
    required String title,
    required Color initial,
  }) async {
    Color pickerColor = initial;
    return showDialog<Color>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: FitText(title),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: pickerColor,
            onColorChanged: (Color c) => pickerColor = c,
            enableAlpha: false,
            pickerAreaHeightPercent: 0.7,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const FitText('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(pickerColor),
            child: const FitText('确定'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickColor() async {
    final Color? result = await _showColorPicker(
      title: '挑选专属主题色',
      initial: _currentCustomColor,
    );
    if (result != null && mounted) {
      setState(() => _customAccentColor = result.toARGB32());
      await widget.controller.saveCustomAccentColor(result.toARGB32());
    }
  }

  /// 当前生效的界面配色（未选自定义时用预设值做兜底）。
  AppPaletteResolved get _currentPalette => AppPalette.resolve(
        key: _paletteKey,
        customCanvas: _customCanvasColor,
        customGlass: _customGlassColor,
      );

  Future<void> _selectPaletteKey(String key) async {
    if (_paletteKey == key) return;
    setState(() => _paletteKey = key);
    await widget.controller.savePaletteKey(key);
  }

  /// 自定义画布 / 玻璃底色。
  Future<void> _pickPaletteColor({required bool isCanvas}) async {
    final Color current =
        isCanvas ? _currentPalette.canvas : _currentPalette.glassFill;
    final Color? result = await _showColorPicker(
      title: isCanvas ? '挑选画布底色' : '挑选玻璃底色',
      initial: current.withValues(alpha: 1),
    );
    if (result == null || !mounted) return;
    final int argb = result.toARGB32();
    setState(() {
      if (isCanvas) {
        _customCanvasColor = argb;
      } else {
        _customGlassColor = argb;
      }
      _paletteKey = AppPalette.customKey;
    });
    if (_paletteKey != AppPalette.customKey) {
      await widget.controller.savePaletteKey(AppPalette.customKey);
    }
    await widget.controller.saveCustomPaletteColors(
      canvas: _customCanvasColor,
      glass: _customGlassColor,
    );
  }

  Future<void> _resetPalette() async {
    setState(() {
      _paletteKey = AppPalette.fallback.key;
      _customCanvasColor = null;
      _customGlassColor = null;
    });
    await widget.controller.savePaletteKey(AppPalette.fallback.key);
    await widget.controller.saveCustomPaletteColors();
  }

  // ---- 界面配色 UI ----

  Widget _paletteSwatch(Color canvas, Color glass) {
    return Container(
      height: 38,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xs),
        color: canvas,
      ),
      alignment: Alignment.center,
      child: Container(
        width: 36,
        height: 20,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          color: glass,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.12),
          ),
        ),
      ),
    );
  }

  Widget _paletteChip(AppPalette p) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final bool selected = _paletteKey == p.key;
    final Color glassOnCanvas = Color.alphaBlend(
      p.glassTint.withValues(alpha: 0.32),
      p.canvas,
    );
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: () => _selectPaletteKey(p.key),
      child: Container(
        width: 84,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: selected ? cs.primary : cs.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _paletteSwatch(p.canvas, glassOnCanvas),
            const SizedBox(height: 5),
            FitText(
              p.name,
              style: theme.textTheme.labelSmall?.copyWith(
                color: selected ? cs.primary : cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _customPaletteChip() {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final bool selected = _paletteKey == AppPalette.customKey;
    final AppPaletteResolved cur = _currentPalette;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: () {
        if (_paletteKey == AppPalette.customKey) {
          _pickPaletteColor(isCanvas: true);
        } else {
          setState(() => _paletteKey = AppPalette.customKey);
          widget.controller.savePaletteKey(AppPalette.customKey);
        }
      },
      child: Container(
        width: 84,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: selected ? cs.primary : cs.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _paletteSwatch(
              cur.canvas,
              Color.alphaBlend(cur.glassFill, cur.canvas),
            ),
            const SizedBox(height: 5),
            FitText(
              '自定义',
              style: theme.textTheme.labelSmall?.copyWith(
                color: selected ? cs.primary : cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _paletteColorTile(String label, Color color, VoidCallback onTap) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      leading: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: cs.outlineVariant),
        ),
      ),
      title: FitText(label),
      trailing: const Icon(Icons.colorize, size: 20),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme ts = theme.textTheme;

    return Scaffold(
      appBar: AppBar(title: const FitText('界面与显示')),
      body: ListView(
        padding: AppInsets.page,
        children: <Widget>[
          // ===== 0. 玻璃画质 =====
          SettingSection(
            title: '玻璃画质',
            icon: Icons.blur_on_outlined,
            children: <Widget>[
              FitText(
                '高 = 真实折射（采样后景 + 七通道色散），中 = 几何高光，关 = 平底。'
                '「高」固定约 15fps 抓一次后景，滑动长列表时可能掉帧，卡就切到「中」。',
                style: ts.bodySmall?.copyWith(color: cs.outline),
              ),
              AppSpacing.hXs,
              AnimatedBuilder(
                animation: GlassQualityStore.instance,
                builder: (BuildContext context, _) {
                  final GlassQuality current = GlassQualityStore.instance.value;
                  return SegmentedButton<GlassQuality>(
                    segments: GlassQuality.values
                        .map((GlassQuality q) => ButtonSegment<GlassQuality>(
                              value: q,
                              label: FitText(q.label),
                            ))
                        .toList(),
                    selected: <GlassQuality>{current},
                    onSelectionChanged: (Set<GlassQuality> next) {
                      if (next.isNotEmpty) {
                        GlassQualityStore.instance.set(next.first);
                      }
                    },
                  );
                },
              ),
          // ===== 0.1 玻璃质感 =====
          SettingSection(
            title: '玻璃质感',
            icon: Icons.texture_outlined,
            children: <Widget>[
              FitText(
                '高透 = 几乎不压暗，透出底色；标准 = 轻微磨砂；磨砂 = 明显雾面；关闭 = 不透明纯色。',
                style: ts.bodySmall?.copyWith(color: cs.outline),
              ),
              AppSpacing.hXs,
              AnimatedBuilder(
                animation: GlassQualityStore.instance,
                builder: (BuildContext context, _) {
                  final GlassTexture current = GlassQualityStore.instance.texture;
                  return SegmentedButton<GlassTexture>(
                    segments: GlassTexture.values
                        .map((GlassTexture t) => ButtonSegment<GlassTexture>(
                              value: t,
                              label: FitText(t.label),
                            ))
                        .toList(),
                    selected: <GlassTexture>{current},
                    onSelectionChanged: (Set<GlassTexture> next) {
                      if (next.isNotEmpty) {
                        GlassQualityStore.instance.setTexture(next.first);
                      }
                    },
                  );
                },
              ),
            ],
          ),
          AppSpacing.hXs,
              if (DesktopExtras.supported)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: DesktopExtras.enabled,
                  title: const FitText('桌面增强（Ctrl+Alt+D 唤回窗口）'),
                  subtitle: const FitText('窗口被压到后台或最小化时，按 Ctrl+Alt+D 直接调出来。'),
                  onChanged: (bool v) async {
                    await DesktopExtras.set(v);
                    setState(() {});
                  },
                ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: PerfMode.enabled,
                title: const FitText('性能模式（老机器 / 低端机）'),
                subtitle: const FitText('玻璃改成纯色卡片：不画高光、不做裁剪，最省资源'),
                onChanged: (bool v) async {
                  await PerfMode.set(v);
                  setState(() {});
                },
              ),
              AnimatedBuilder(
                animation: GlassQualityStore.instance,
                builder: (BuildContext context, _) {
                  final double v = GlassQualityStore.instance.intensity;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: FitText('玻璃强度',
                                style: ts.bodyMedium),
                          ),
                          FitText('${(v * 100).round()}%',
                              style: ts.bodySmall?.copyWith(color: cs.primary)),
                        ],
                      ),
                      Slider(
                        value: v,
                        min: 0.5,
                        max: 1.5,
                        divisions: 10,
                        onChanged: (double next) =>
                            GlassQualityStore.instance.setIntensity(next),
                      ),
                      FitText(
                        '只影响折射位移、色散与边缘光；图片多的会话里觉得花就往下调。',
                        style: ts.bodySmall?.copyWith(color: cs.outline),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),

          // ===== 0.5 开场动画 =====
          SettingSection(
            title: '开场动画',
            icon: Icons.movie_outlined,
            children: <Widget>[
              FitText(
                '选一个启动时播放的动画；点屏幕可跳过。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              AppSpacing.hSm,
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final SplashVariant v in SplashVariant.all)
                    ChoiceChip(
                      label: FitText(v.label),
                      selected: SplashVariant.selectedId == v.id,
                      onSelected: (bool _) async {
                        await SplashVariant.set(v.id);
                        setState(() {});
                      },
                    ),
                ],
              ),
            ],
          ),

          // ===== 1. 明暗与配色 =====
          SettingSection(
            title: '明暗与配色',
            icon: Icons.palette_outlined,
            children: <Widget>[
              FitText(
                '明暗外观',
                style: ts.bodyLarge?.copyWith(fontWeight: AppWeight.medium),
              ),
              AppSpacing.hXs,
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: 'system',
                    label: FitText('跟随系统'),
                    icon: Icon(Icons.brightness_auto),
                  ),
                  ButtonSegment<String>(
                    value: 'light',
                    label: FitText('亮色'),
                    icon: Icon(Icons.light_mode),
                  ),
                  ButtonSegment<String>(
                    value: 'dark',
                    label: FitText('暗色'),
                    icon: Icon(Icons.dark_mode),
                  ),
                ],
                selected: <String>{_themeMode},
                onSelectionChanged: (Set<String> val) => _selectTheme(val.first),
              ),
              AppSpacing.hLg,
              FitText(
                '强调色',
                style: ts.bodyLarge?.copyWith(fontWeight: AppWeight.medium),
              ),
              AppSpacing.hSm,
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: 'auto',
                    label: FitText('自动取色'),
                  ),
                  ButtonSegment<String>(
                    value: 'custom',
                    label: FitText('自定义'),
                  ),
                ],
                selected: <String>{_accentMode},
                onSelectionChanged: (Set<String> val) =>
                    _selectAccentMode(val.first),
              ),
              if (_accentMode == 'custom') ...<Widget>[
                AppSpacing.hSm,
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                    side: BorderSide(
                      color: cs.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  leading: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: _currentCustomColor,
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                      border: Border.all(color: cs.outlineVariant),
                    ),
                  ),
                  title: const FitText('点击挑选颜色'),
                  trailing: const Icon(Icons.colorize),
                  onTap: _pickColor,
                ),
              ],
            ],
          ),

          // ===== 1.5 界面配色 =====
          SettingSection(
            title: '界面配色',
            icon: Icons.format_paint_outlined,
            children: <Widget>[
              FitText(
                '画布底色与玻璃底色会一起变；深色底观感最佳，选中即生效。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              AppSpacing.hSm,
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final AppPalette p in AppPalette.presets) _paletteChip(p),
                  _customPaletteChip(),
                ],
              ),
              if (_paletteKey == AppPalette.customKey) ...<Widget>[
                AppSpacing.hSm,
                _paletteColorTile(
                  '画布底色',
                  _currentPalette.canvas,
                  () => _pickPaletteColor(isCanvas: true),
                ),
                _paletteColorTile(
                  '玻璃底色',
                  _currentPalette.glassFill,
                  () => _pickPaletteColor(isCanvas: false),
                ),
              ],
              AppSpacing.hXs,
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _resetPalette,
                  icon: const Icon(Icons.restart_alt, size: 18),
                  label: const FitText('恢复默认'),
                ),
              ),
            ],
          ),

          // ===== 2. 字体 =====
          SettingSection(
            title: '字体',
            icon: Icons.text_fields,
            children: <Widget>[
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: AppFont.modeSystem,
                    label: FitText('系统字体'),
                  ),
                  ButtonSegment<String>(
                    value: AppFont.modeSourceHan,
                    label: FitText('思源黑体'),
                  ),
                ],
                selected: <String>{_fontFamilyMode},
                onSelectionChanged: (Set<String> val) =>
                    _selectFontFamily(val.first),
              ),
              AppSpacing.hLg,
              // 全局字号：0 跟随系统，1..5 从最小到最大。
              // 主应用与社区共用一个倍率 —— 社区不再单独适配字号体系。
              FitText(
                '字号',
                style: ts.bodyLarge?.copyWith(fontWeight: AppWeight.medium),
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Slider(
                      value: _fontSizeStep.toDouble(),
                      min: 0,
                      max: AppFontScale.maxStep.toDouble(),
                      divisions: AppFontScale.maxStep,
                      label: AppFontScale.labelOf(_fontSizeStep),
                      onChanged: (double v) =>
                          setState(() => _fontSizeStep = v.round()),
                      onChangeEnd: (double v) =>
                          widget.controller.saveFontSizeStep(v.round()),
                    ),
                  ),
                  SizedBox(
                    width: 76,
                    child: FitText(
                      AppFontScale.labelOf(_fontSizeStep),
                      textAlign: TextAlign.right,
                      style: ts.bodyMedium,
                    ),
                  ),
                ],
              ),
            ],
          ),

          // ===== 3. 界面元素 =====
          SettingSection(
            title: '界面元素',
            icon: Icons.tune,
            children: <Widget>[
              FitText(
                '聊天输入栏样式',
                style: ts.bodyLarge?.copyWith(fontWeight: AppWeight.medium),
              ),
              AppSpacing.hSm,
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: 'capsule',
                    label: FitText('胶囊'),
                  ),
                  ButtonSegment<String>(
                    value: 'classic',
                    label: FitText('经典'),
                  ),
                ],
                selected: <String>{_chatInputStyle},
                onSelectionChanged: (Set<String> val) =>
                    _selectChatInputStyle(val.first),
              ),
              AppSpacing.hLg,
              FitText(
                '应用背景图',
                style: ts.bodyLarge?.copyWith(fontWeight: AppWeight.medium),
              ),
              AppSpacing.hXs,
              FitText(
                _chatBackgroundRef.isEmpty
                    ? '所有页面共用这一张背景。没选图时走内置渐变；选了图，页面上的玻璃卡片会实时把这张图糊掉一部分。'
                    : '当前用的是你自己的图，全部页面共用；玻璃会模糊它，边缘留着厚度。',
                style: ts.bodySmall?.copyWith(color: cs.outline),
              ),
              AppSpacing.hXs,
              Row(
                children: <Widget>[
                  if (_chatBackgroundThumb() != null) ...<Widget>[
                    _chatBackgroundThumb()!,
                    AppSpacing.hSm,
                  ],
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickChatBackground,
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: const FitText('从相册选择'),
                    ),
                  ),
                  if (_chatBackgroundRef.isNotEmpty) ...<Widget>[
                    AppSpacing.hXs,
                    TextButton(
                      onPressed: _clearChatBackground,
                      child: const FitText('恢复默认'),
                    ),
                  ],
                ],
              ),
              AppSpacing.hLg,
              FitText(
                '背景遮罩强度',
                style: ts.bodyLarge?.copyWith(fontWeight: AppWeight.medium),
              ),
              AppSpacing.hXs,
              FitText(
                '数值越大背景越暗、文字越清晰。',
                style: ts.bodySmall?.copyWith(color: cs.outline),
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Slider(
                      value: _chatMaskStrength.toDouble(),
                      min: 0,
                      max: 100,
                      divisions: 100,
                      onChanged: (v) =>
                          setState(() => _chatMaskStrength = v.round()),
                      onChangeEnd: (v) =>
                          widget.controller.saveChatMaskStrength(v.round()),
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: FitText('$_chatMaskStrength',
                        textAlign: TextAlign.right, style: ts.bodyMedium),
                  ),
                ],
              ),
              AppSpacing.hSm,
              FitText(
                '气泡透明度',
                style: ts.bodyLarge?.copyWith(fontWeight: AppWeight.medium),
              ),
              AppSpacing.hXs,
              FitText(
                '数值越小，背景透出越多。',
                style: ts.bodySmall?.copyWith(color: cs.outline),
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Slider(
                      value: _chatBubbleOpacity.toDouble(),
                      min: 0,
                      max: 100,
                      divisions: 100,
                      onChanged: (v) =>
                          setState(() => _chatBubbleOpacity = v.round()),
                      onChangeEnd: (v) =>
                          widget.controller.saveChatBubbleOpacity(v.round()),
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: FitText('$_chatBubbleOpacity',
                        textAlign: TextAlign.right, style: ts.bodyMedium),
                  ),
                ],
              ),
              AppSpacing.hSm,
              SettingSwitch(
                title: '半屏聊天',
                subtitle: '聊天只占下半屏，上半屏留给你欣赏立绘。',
                value: _halfScreenChat,
                onChanged: (bool v) async {
                  setState(() => _halfScreenChat = v);
                  await widget.controller.saveHalfScreenChat(v);
                },
              ),
              if (_halfScreenChat)
                Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.md),
                  child: SettingSwitch(
                    title: '滚动时自动全半屏',
                    subtitle: '翻历史时展开，滚回底部时收成半屏。',
                    value: _dynamicHalfScreen,
                    onChanged: (bool v) async {
                      setState(() => _dynamicHalfScreen = v);
                      await widget.controller.saveDynamicHalfScreen(v);
                    },
                  ),
                ),
            ],
          ),

          // ===== 4. 气泡快捷按钮 =====
          SettingSection(
            title: '气泡快捷按钮',
            icon: Icons.touch_app_outlined,
            description: '关掉后仍可长按消息使用。',
            children: <Widget>[
              SettingSwitch(
                title: '角色头像',
                subtitle: '在气泡左上角显示头像，群聊里更好认人。',
                value: _showMessageAvatar,
                onChanged: (bool v) {
                  setState(() => _showMessageAvatar = v);
                  _saveQuickButtons();
                },
              ),
              SettingSwitch(
                title: '重新生成',
                value: _showMessageRetry,
                onChanged: (bool v) {
                  setState(() => _showMessageRetry = v);
                  _saveQuickButtons();
                },
              ),
              SettingSwitch(
                title: '复制',
                value: _showMessageCopy,
                onChanged: (bool v) {
                  setState(() => _showMessageCopy = v);
                  _saveQuickButtons();
                },
              ),
              SettingSwitch(
                title: '继续说',
                subtitle: '让 AI 接着没写完的内容继续。',
                value: _showMessageContinue,
                onChanged: (bool v) {
                  setState(() => _showMessageContinue = v);
                  _saveQuickButtons();
                },
              ),
            ],
          ),

          // ===== 5. 启动与导航 =====
          SettingSection(
            title: '启动与导航',
            icon: Icons.rocket_launch_outlined,
            children: <Widget>[
              SettingSwitch(
                title: '开场动画',
                subtitle: '关闭后启动直接进主界面。',
                value: _showSplash,
                onChanged: (bool v) {
                  setState(() => _showSplash = v);
                  widget.controller
                      .saveSplashAnimation(showSplashAnimation: v);
                },
              ),
              // 续玩型：开应用直接落回上次那场会话。
              // 指针由聊天页在打开/切换会话时记录（ResumeService），本开关
              // 只决定"启动时要不要自动跳"，关掉不会丢指针。
              SettingSwitch(
                title: '自动继续上次聊天',
                subtitle: '开应用直接回到上次那场聊天。',
                value: _autoOpenLastChat,
                onChanged: (bool v) {
                  setState(() => _autoOpenLastChat = v);
                  widget.controller.saveAutoOpenLastChat(v);
                },
              ),
              SettingSwitch(
                title: '底部导航栏',
                subtitle: '底部常驻四个主页面，方便单手切换。',
                value: _showBottomNav,
                onChanged: (bool v) {
                  setState(() => _showBottomNav = v);
                  widget.controller.saveShowBottomNav(v);
                },
              ),
              SettingSwitch(
                title: '社区',
                subtitle: '关闭后底栏与侧栏不再显示社区。',
                value: _enableCommunity,
                onChanged: (bool v) {
                  setState(() => _enableCommunity = v);
                  widget.controller.saveEnableCommunity(v);
                },
              ),
              SettingSwitch(
                title: '返回主应用按钮',
                subtitle: '关闭后靠横向滑动或系统返回退出',
                value: _showExitToMainApp,
                onChanged: (bool v) {
                  setState(() => _showExitToMainApp = v);
                  widget.controller.saveShowExitToMainApp(v);
                },
              ),
              SettingSwitch(
                title: '聊天快速切换栏',
                subtitle: '横屏聊天时左侧显示角色与聊天快捷列表。',
                value: _chatQuickSidebar,
                onChanged: (bool v) {
                  setState(() => _chatQuickSidebar = v);
                  widget.controller.saveChatQuickSidebar(v);
                },
              ),
              SettingSwitch(
                title: '左右滑动切换',
                subtitle: '聊天时左右滑动切换角色。',
                value: _chatSwipeSwitch,
                onChanged: (bool v) {
                  setState(() => _chatSwipeSwitch = v);
                  widget.controller.saveChatSwipeSwitch(v);
                },
              ),
              SettingSwitch(
                title: '记忆容量仪表盘',
                subtitle: '在输入栏上方显示当前上下文占用进度。',
                value: _showTokenDashboard,
                onChanged: (bool v) {
                  setState(() => _showTokenDashboard = v);
                  widget.controller.saveShowTokenDashboard(v);
                },
              ),
            ],
          ),

          // ===== 6. 应用图标 =====
          SettingSection(
            title: '应用图标',
            icon: Icons.apps_outlined,
            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Image.asset(
                    _currentIcon.assetPath,
                    width: 44,
                    height: 44,
                    errorBuilder: (_, _, _) => Container(
                      width: 44,
                      height: 44,
                      color: cs.surfaceContainerHighest,
                      alignment: Alignment.center,
                      child: Icon(Icons.android, size: 24, color: cs.outline),
                    ),
                  ),
                ),
                title: FitText(_currentIcon.label),
                subtitle: FitText(
                  _iconSupported
                      ? (kIsWeb ? '点击更换浏览器标签页图标' : '点击更换桌面启动图标')
                      : '当前平台不支持切换',
                  style: ts.bodySmall?.copyWith(color: cs.outline),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AppIconPage(controller: widget.controller),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

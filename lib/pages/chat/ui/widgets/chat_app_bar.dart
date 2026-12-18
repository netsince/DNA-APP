import '../../../../widgets/glass_quality.dart';
import 'package:flutter/material.dart';

import '../../../../models/ta.dart';
import '../../../../theme/tokens.dart';
import 'package:dna/widgets/fit_text.dart';

typedef SearchChanged = void Function(String value);
typedef NavigateMatch = void Function(int direction);
typedef ToggleSearch = void Function();
typedef ScrollToBottom = void Function();
typedef ToggleBackground = void Function();
typedef ToggleBgm = void Function();
typedef ToggleBgmAnimation = void Function();

class ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ChatAppBar({
    super.key,
    required this.searching,
    required this.searchController,
    required this.searchMatchIndex,
    required this.searchMatchesCount,
    required this.onSearchChanged,
    required this.onNavigateMatch,
    required this.onToggleSearch,
    required this.onScrollToBottom,
    required this.onOpenSettings,
    required this.onToggleBackground,
    required this.onToggleBgm,
    this.bgmEnabled = false,
    this.showBgmOption = false,
    required this.onToggleBgmAnimation,
    this.bgmAnimated = false,
    this.showBgmAnimationOption = false,
    required this.rangeSummaryInProgress,
    required this.summaryInProgress,
    required this.showTokenCounts,
    required this.onRangeSummary,
    required this.onForceSummary,
  required this.onCompactContext,
    required this.onToggleTokens,
    required this.onManageSnapshots,
    required this.onExport,
    required this.onExportMarkdown,
    required this.onExportEpub,
    required this.onOpenStoryTime,
    required this.onIntroduceEvent,
    required this.onOpenPins,
    this.backgroundMode = '',
    this.ta,
    this.subtitle,
    this.titleOverride,
    this.transparentBackground = false,
  });

  final bool searching;
  final TextEditingController searchController;
  final int searchMatchIndex;
  final int searchMatchesCount;
  final SearchChanged onSearchChanged;
  final NavigateMatch onNavigateMatch;
  final ToggleSearch onToggleSearch;
  final ScrollToBottom onScrollToBottom;

  /// 打开右侧「角色速调」抽屉（改人设 / 语音 / 思考）。
  final VoidCallback onOpenSettings;
  final ToggleBackground onToggleBackground;
  final ToggleBgm onToggleBgm;
  final bool bgmEnabled;
  final bool showBgmOption;
  final ToggleBgmAnimation onToggleBgmAnimation;
  final bool bgmAnimated;
  final bool showBgmAnimationOption;
  final bool rangeSummaryInProgress;
  final bool summaryInProgress;
  final bool showTokenCounts;
  final Future<void> Function() onRangeSummary;
  final Future<void> Function() onForceSummary;

  /// 手动压缩上下文：把超出预算、本该被丢掉的旧消息续写进摘要。
  final Future<void> Function() onCompactContext;
  final VoidCallback onToggleTokens;
  final Future<void> Function() onManageSnapshots;
  final Future<void> Function() onExport;

  /// 导出为人类可读的 Markdown（与 JSON 备份互补）。
  final Future<void> Function() onExportMarkdown;

  /// 导出成 EPUB 电子书。
  final Future<void> Function() onExportEpub;

  /// 打开「剧情时间」面板（设定故事内现在几点）。
  final Future<void> Function() onOpenStoryTime;

  /// 让角色引入一个外部事件（把场景从两人对话推开）。
  final Future<void> Function() onIntroduceEvent;

  /// 打开「记忆钉」管理面板。
  final Future<void> Function() onOpenPins;
  final String backgroundMode;
  final TA? ta;

  /// 标题下方的一行小字（场景 · 时间 / 世界名）。
  final String? subtitle;
  final String? titleOverride;
  final bool transparentBackground;

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: transparentBackground ? Colors.transparent : null,
      surfaceTintColor: transparentBackground ? Colors.transparent : null,
      elevation: transparentBackground ? 0 : null,
      title: searching
          ? Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: searchController,
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: '搜索消息',
                      border: InputBorder.none,
                    ),
                    textInputAction: TextInputAction.search,
                    onChanged: onSearchChanged,
                  ),
                ),
                FitText(
                  searchMatchesCount > 0 && searchMatchIndex >= 0
                      ? '${searchMatchIndex + 1}/$searchMatchesCount'
                      : '0/0',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            )
          : Row(
              children: <Widget>[
                _AvatarBall(ta: ta),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      FitText(
                        titleOverride ?? (ta?.name.isNotEmpty == true ? ta!.name : '聊天'),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: AppWeight.medium,
                            ),
                      ),
                      if (subtitle != null && subtitle!.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: FitText(
                                  subtitle!.trim(),
                                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant
                                            .withValues(alpha: GlassQualityStore.instance.alphaOf(0.45)),
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
      actions: searching
          ? <Widget>[
              IconButton(
                tooltip: '上一条匹配',
                onPressed: searchMatchesCount > 0 ? () => onNavigateMatch(-1) : null,
                icon: const Icon(Icons.keyboard_arrow_up),
              ),
              IconButton(
                tooltip: '下一条匹配',
                onPressed: searchMatchesCount > 0 ? () => onNavigateMatch(1) : null,
                icon: const Icon(Icons.keyboard_arrow_down),
              ),
              IconButton(
                tooltip: '关闭搜索',
                onPressed: onToggleSearch,
                icon: const Icon(Icons.close),
              ),
            ]
          : <Widget>[
              IconButton(
                tooltip: '回到底部',
                onPressed: onScrollToBottom,
                icon: const Icon(Icons.vertical_align_bottom),
              ),
              IconButton(
                tooltip: '角色速调',
                onPressed: onOpenSettings,
                icon: const Icon(Icons.tune),
              ),
              IconButton(
                tooltip: backgroundMode == 'image' ? '关闭背景图' : '显示背景图',
                onPressed: onToggleBackground,
                icon: Icon(
                  backgroundMode == 'image' ? Icons.image_not_supported : Icons.image,
                ),
              ),
              PopupMenuButton<String>(
                tooltip: '更多',
                onSelected: (String value) {
                  if (value == 'pins') {
                    onOpenPins();
                  } else if (value == 'introduce_event') {
                    onIntroduceEvent();
                  } else if (value == 'story_time') {
                    onOpenStoryTime();
                  } else if (value == 'export_md') {
                    onExportMarkdown();
                  } else if (value == 'export_epub') {
                    onExportEpub();
                  } else if (value == 'archive') {
                    onManageSnapshots();
                  } else if (value == 'export') {
                    onExport();
                  } else if (value == 'search') {
                    onToggleSearch();
                  } else if (value == 'tokens') {
                    onToggleTokens();
                  } else if (value == 'force_summary') {
                    onForceSummary();
                  } else if (value == 'compact_context') {
                    onCompactContext();
                  } else if (value == 'range_summary') {
                    onRangeSummary();
                  } else if (value == 'bgm') {
                    onToggleBgm();
                  } else if (value == 'bgm_animation') {
                    onToggleBgmAnimation();
                  }
                },
                itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                  if (showBgmOption)
                    CheckedPopupMenuItem<String>(
                      value: 'bgm',
                      checked: bgmEnabled,
                      child: const ListTile(
                        leading: Icon(Icons.music_note_outlined),
                        title: FitText('背景音乐'),
                      ),
                    ),
                  if (showBgmAnimationOption)
                    CheckedPopupMenuItem<String>(
                      value: 'bgm_animation',
                      checked: bgmAnimated,
                      child: const ListTile(
                        leading: Icon(Icons.animation_outlined),
                        title: FitText('动态背景'),
                      ),
                    ),
                  PopupMenuItem<String>(
                    value: 'range_summary',
                    enabled: !rangeSummaryInProgress,
                    child: const ListTile(
                      leading: Icon(Icons.summarize_outlined),
                      title: FitText('范围总结'),
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'force_summary',
                    enabled: !summaryInProgress,
                    child: const ListTile(
                      leading: Icon(Icons.auto_awesome),
                      title: FitText('强制摘要'),
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'compact_context',
                    enabled: !summaryInProgress,
                    child: const ListTile(
                      leading: Icon(Icons.compress),
                      title: FitText('压缩上下文'),
                    ),
                  ),
                  CheckedPopupMenuItem<String>(
                    value: 'search',
                    checked: searching,
                    child: const ListTile(
                      leading: Icon(Icons.search),
                      title: FitText('消息搜索'),
                    ),
                  ),
                  CheckedPopupMenuItem<String>(
                    value: 'tokens',
                    checked: showTokenCounts,
                    child: const ListTile(
                      leading: Icon(Icons.numbers),
                      title: FitText('显示字数/Token'),
                    ),
                  ),
                  const PopupMenuItem<String>(
                    value: 'export',
                    child: ListTile(
                      leading: Icon(Icons.file_download_outlined),
                      title: FitText('导出对话'),
                    ),
                  ),
                  const PopupMenuItem<String>(
                    value: 'pins',
                    child: ListTile(
                      leading: Icon(Icons.push_pin_outlined),
                      title: FitText('记忆钉'),
                    ),
                  ),
                  const PopupMenuItem<String>(
                    value: 'introduce_event',
                    child: ListTile(
                      leading: Icon(Icons.bolt_outlined),
                      title: FitText('引入事件'),
                    ),
                  ),
                  const PopupMenuItem<String>(
                    value: 'story_time',
                    child: ListTile(
                      leading: Icon(Icons.schedule),
                      title: FitText('剧情时间'),
                    ),
                  ),
                  const PopupMenuItem<String>(
                    value: 'export_md',
                    child: ListTile(
                      leading: Icon(Icons.description_outlined),
                      title: FitText('导出为 Markdown'),
                    ),
                  ),
                  const PopupMenuItem<String>(
                    value: 'export_epub',
                    child: ListTile(
                      leading: Icon(Icons.menu_book_outlined),
                      title: FitText('导出为 EPUB'),
                    ),
                  ),
                  const PopupMenuItem<String>(
                    value: 'archive',
                    child: ListTile(
                      leading: Icon(Icons.save),
                      title: FitText('存档'),
                    ),
                  ),
                ],
                child: const Icon(Icons.more_horiz),
              ),
            ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

/// 顶栏左侧的角色头像球（无图片时退化成名字首字）。
class _AvatarBall extends StatelessWidget {
  const _AvatarBall({required this.ta});

  final TA? ta;

  @override
  Widget build(BuildContext context) {
    final String name = (ta?.name ?? '').trim();
    final String initial = name.isEmpty ? '·' : name.characters.first;
    final Color accent = Theme.of(context).colorScheme.primary;
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: accent.withValues(alpha: 0.18),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Text(
        initial,
        style: TextStyle(
          color: accent,
          fontSize: AppFontSize.caption,
          fontWeight: AppWeight.medium,
        ),
      ),
    );
  }
}

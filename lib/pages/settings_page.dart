import 'package:material_ui/material_ui.dart';

import '../state/app_controller.dart';
import '../theme/tokens.dart';
import '../widgets/app_section.dart';
import '../widgets/app_surface.dart';
import 'package:dna/widgets/fit_text.dart';
import 'settings/settings_catalog.dart';
import 'settings/settings_usage_store.dart';
import 'settings/settings_search_page.dart';

/// 设置主页。
///
/// 分组与入口的内容全部来自 [settingsCatalog]（单一数据源），这里只负责装配
/// 外壳：搜索框 + 可保留滚动位置的内容体。
///
/// ## 2026-11 结构评审后的变化
///
/// * **搜索从标题栏图标变成页内搜索框**：原来只有一个 24×24 图标，普通用户
///   看不出那是「搜全部设置」；搜索框吸顶，滚动时不消失。
/// * **宽窗两列**：1280×832 下单列要滚 617px 才能看全 14 项，而每行右侧约
///   300px 是空的。改成两列分组栅格后一屏放完（分组按原顺序切段，先读左列）。
/// * **行尾显示当前值**：能从 [AppSettings] 读出来的值直接写在行尾，
///   未配置的项用警示色（`statusOf` 见 settings_spec.dart）。
/// * **组头收紧**：图标 20→18px、组间距 24→16px，让「分类」与「条目」分层。
SectionPageData settingsSection(AppController controller) {
  // 结构守护测试(settings_structure_test)以此名字断言"滚动位置保留"。
  // ignore: no_leading_underscores_for_local_identifiers
  final ValueNotifier<double> _scrollOffset = ValueNotifier<double>(0);

  return SectionPageData(
    section: AppSection.settings,
    contentMaxWidth: AppSize.pageMaxWidth,
    appBar: (BuildContext context) => AppBar(
      title: const FitText('设置'),
    ),
    body: (BuildContext context) =>
        SettingsBody(controller: controller, scrollOffset: _scrollOffset),
  );
}

/// 设置内容体：搜索框 + 居中限宽的分组列表（宽窗两列）。
class SettingsBody extends StatelessWidget {
  const SettingsBody({
    super.key,
    required this.controller,
    required this.scrollOffset,
  });

  final AppController controller;

  /// 跨页面保留的滚动位置。
  ///
  /// 从子页返回时回到原来的位置，而不是跳回顶部 —— 主页有多组、内容超过
  /// 一屏，跳回顶部会让用户重新滚一遍。
  final ValueNotifier<double> scrollOffset;

  /// 宽窗从这个宽度起改用两列分组栅格（M3 expanded 的起点）。
  static const double _twoColumnWidth = 840;

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final List<SettingsGroup> groups = settingsCatalog(controller);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double w = constraints.maxWidth > AppSize.settingsMaxWidth
            ? AppSize.settingsMaxWidth
            : constraints.maxWidth;
        final bool twoColumn = constraints.maxWidth >= _twoColumnWidth;
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: w),
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.lg,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: _SearchBar(
                    controller: controller,
                    onOpen: () => _push(
                      context,
                      SettingsSearchPage(controller: controller),
                    ),
                  ),
                ),
                Expanded(
                  child: _SettingsScrollBody(
                    initialOffset: scrollOffset.value,
                    onOffsetChanged: (double v) => scrollOffset.value = v,
                    twoColumn: twoColumn,
                    columns: twoColumn ? _split(groups) : <List<SettingsGroup>>[groups],
                    onOpen: (SettingsEntry entry) {
                      // 记一次打开：搜索页的「常用 / 最近使用」靠它。
                      SettingsUsageStore.instance.record(entry.spec.id);
                      _push(context, entry.page());
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 按**原顺序**切成两段（左列前 k 组，右列其余），k 取两列组数最接近的切点。
  ///
  /// 不用「谁矮塞谁」：那会把第 2 组甩到右列，左列只剩 1/3/5 组，读起来是跳读。
  static List<List<SettingsGroup>> _split(List<SettingsGroup> groups) {
    if (groups.length < 2) return <List<SettingsGroup>>[groups];
    final int k = (groups.length + 1) ~/ 2;
    return <List<SettingsGroup>>[groups.sublist(0, k), groups.sublist(k)];
  }
}

/// 可保留滚动位置的列表体。
class _SettingsScrollBody extends StatefulWidget {
  const _SettingsScrollBody({
    required this.initialOffset,
    required this.onOffsetChanged,
    required this.columns,
    required this.onOpen,
    required this.twoColumn,
  });

  final double initialOffset;
  final ValueChanged<double> onOffsetChanged;
  final List<List<SettingsGroup>> columns;
  final ValueChanged<SettingsEntry> onOpen;
  final bool twoColumn;

  @override
  State<_SettingsScrollBody> createState() => _SettingsScrollBodyState();
}

class _SettingsScrollBodyState extends State<_SettingsScrollBody> {
  late final ScrollController _ctrl;

  @override
  void initState() {
    super.initState();
    // 还原上次离开时的位置(有上限保护:内容变短时不越界)。
    _ctrl = ScrollController(initialScrollOffset: widget.initialOffset);
    _ctrl.addListener(() => widget.onOffsetChanged(_ctrl.offset));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _column(List<SettingsGroup> groups) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final SettingsGroup group in groups)
            _GroupTile(group: group, onOpen: widget.onOpen),
        ],
      );

  @override
  Widget build(BuildContext context) {
    if (!widget.twoColumn) {
      return ListView(
        controller: _ctrl,
        padding: AppInsets.page,
        children: <Widget>[
          for (final SettingsGroup group in widget.columns.first)
            _GroupTile(group: group, onOpen: widget.onOpen),
        ],
      );
    }
    return SingleChildScrollView(
      controller: _ctrl,
      padding: AppInsets.page,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(child: _column(widget.columns[0])),
          AppSpacing.wLg,
          Expanded(child: _column(widget.columns[1])),
        ],
      ),
    );
  }
}

/// 吸顶搜索框（M3 docked search bar 形态）。
class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.controller, required this.onOpen});

  final AppController controller;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final TextTheme ts = Theme.of(context).textTheme;
    return Material(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: SizedBox(
          height: 56,
          child: Row(
            children: <Widget>[
              AppSpacing.wLg,
              Icon(Icons.search, color: cs.onSurfaceVariant),
              AppSpacing.wMd,
              Expanded(
                child: Text(
                  '搜索设置',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              AppSpacing.wLg,
            ],
          ),
        ),
      ),
    );
  }
}

/// 一个设置分组：分组小标题 + 一张底里的若干行。
///
/// 层级由三件事建立：小标题的字号与语义色、组间距、以及组内至多一根 Divider。
class _GroupTile extends StatelessWidget {
  const _GroupTile({required this.group, required this.onOpen});

  final SettingsGroup group;
  final ValueChanged<SettingsEntry> onOpen;

  /// 行内文字的左边缘：行内边距 + leading 图标 + `ListTile` 默认的
  /// horizontalTitleGap（正好等于 [AppSpacing.lg]）。
  static const double _rowTextIndent =
      AppSpacing.lg + AppSize.iconCard + AppSpacing.lg;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final TextTheme ts = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.lg,
            right: AppSpacing.lg,
            bottom: AppSpacing.xs,
          ),
          child: Row(
            children: <Widget>[
              Icon(
                group.icon,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              AppSpacing.wSm,
              Expanded(
                child: FitText(
                  group.title,
                  style: ts.labelLarge?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
        AppSurfaceList(
          children: <Widget>[
            for (int i = 0; i < group.entries.length; i++) ...<Widget>[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: _rowTextIndent,
                  color: cs.outlineVariant,
                ),
              _EntryTile(
                entry: group.entries[i],
                onTap: () => onOpen(group.entries[i]),
              ),
            ],
          ],
        ),
        AppSpacing.hLg,
      ],
    );
  }
}

/// 设置入口行。
///
/// * **裸图标**，不用色块 —— 色块视觉重量过大，一屏多个会显得吵；
/// * 副标题 **`maxLines: 1`** 强制单行，用代码逼着文案写短；
/// * 行尾给**当前值**（`statusOf`），未配置用警示色；没有值的项只留箭头。
class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.onTap});

  final SettingsEntry entry;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final TextTheme ts = Theme.of(context).textTheme;
    final bool on = entry.enabled;
    final String? status = entry.status;

    return ListTile(
      enabled: on,
      contentPadding: AppInsets.tile,
      leading: Icon(
        entry.icon,
        size: AppSize.iconCard,
        color: on ? cs.primary : cs.outline,
      ),
      title: FitText(
        entry.title,
        style: ts.bodyLarge?.copyWith(
          fontWeight: AppWeight.medium,
          color: on ? null : cs.outline,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: FitText(
        entry.subtitle,
        style: ts.bodySmall?.copyWith(
          color: on ? cs.onSurfaceVariant : cs.outline,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (status != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 168),
              child: Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: ts.bodySmall?.copyWith(
                  color: on ? cs.onSurfaceVariant : cs.outline,
                ),
              ),
            ),
          if (status != null) AppSpacing.wSm,
          Icon(
            Icons.chevron_right,
            color: on ? cs.onSurfaceVariant : cs.outline.withValues(alpha: AppAlpha.half),
          ),
        ],
      ),
      onTap: on ? onTap : null,
    );
  }
}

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
SectionPageData settingsSection(AppController controller) {
  // 结构守护测试(settings_structure_test)以此名字断言"滚动位置保留"。
  // ignore: no_leading_underscores_for_local_identifiers
  final ValueNotifier<double> _scrollOffset = ValueNotifier<double>(0);

  return SectionPageData(
    section: AppSection.settings,
    contentMaxWidth: AppSize.pageMaxWidth,
    appBar: (BuildContext context) => AppBar(title: const FitText('设置')),
    body: (BuildContext context) =>
        SettingsBody(controller: controller, scrollOffset: _scrollOffset),
  );
}

/// 设置内容体：搜索框 + 居中限宽的分组列表（宽窗左侧目录、右侧详情）。
class SettingsBody extends StatefulWidget {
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

  @override
  State<SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends State<SettingsBody> {
  String? _selected;
  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller.settingsChanges,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final groups = settingsCatalog(widget.controller);
        final wide = constraints.maxWidth >= 960;
        final entries = groups.expand((g) => g.entries);
        final current = entries.firstWhere(
          (e) => e.spec.id == _selected,
          orElse: () => entries.first,
        );
        final menu = Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: _SearchBar(
                controller: widget.controller,
                onOpen: () =>
                    _push(SettingsSearchPage(controller: widget.controller)),
              ),
            ),
            Expanded(
              child: _SettingsScrollBody(
                initialOffset: widget.scrollOffset.value,
                onOffsetChanged: (v) => widget.scrollOffset.value = v,
                groups: groups,
                selected: wide ? current.spec.id : null,
                onOpen: (entry) {
                  SettingsUsageStore.instance.record(entry.spec.id);
                  if (wide) {
                    if (_selected != entry.spec.id) {
                      setState(() => _selected = entry.spec.id);
                    }
                  } else {
                    _push(entry.page());
                  }
                },
              ),
            ),
          ],
        );
        if (!wide) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.settingsMaxWidth,
              ),
              child: menu,
            ),
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 380, child: menu),
            const VerticalDivider(width: 1),
            Expanded(
              child: KeyedSubtree(
                key: ValueKey(current.spec.id),
                child: current.page(),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// 可保留滚动位置的列表体。
class _SettingsScrollBody extends StatefulWidget {
  const _SettingsScrollBody({
    required this.initialOffset,
    required this.onOffsetChanged,
    required this.groups,
    required this.onOpen,
    required this.selected,
  });

  final double initialOffset;
  final ValueChanged<double> onOffsetChanged;
  final List<SettingsGroup> groups;
  final ValueChanged<SettingsEntry> onOpen;
  final String? selected;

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

  @override
  Widget build(BuildContext context) => ListView(
    controller: _ctrl,
    padding: AppInsets.page,
    children: [
      for (final group in widget.groups)
        _GroupTile(
          group: group,
          onOpen: widget.onOpen,
          selected: widget.selected,
        ),
    ],
  );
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
  const _GroupTile({
    required this.group,
    required this.onOpen,
    required this.selected,
  });
  final String? selected;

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
              Icon(group.icon, size: 18, color: cs.onSurfaceVariant),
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
                selected: selected == group.entries[i].spec.id,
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
  const _EntryTile({
    required this.entry,
    required this.onTap,
    required this.selected,
  });
  final bool selected;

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
      selected: selected,
      selectedTileColor: cs.secondaryContainer,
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
              constraints: const BoxConstraints(maxWidth: 104),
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
            color: on
                ? cs.onSurfaceVariant
                : cs.outline.withValues(alpha: AppAlpha.half),
          ),
        ],
      ),
      onTap: on ? onTap : null,
    );
  }
}

/// 设置搜索：**字段级**索引 + 直达。
///
/// 索引直接来自 spec/settings_tree.dart —— 与设置主页渲染、页面字段渲染
/// 是同一棵树。新增一个字段，搜索自动能搜到，不需要再维护第二张表。
///
/// 覆盖两种粒度：
/// * 入口级（AI 服务与模型这类自定义页）→ 打开该页；
/// * 字段级（开场动画、温度这类具体设置项）→ 打开所属页，并把命中项展开、
///   滚到可见位置。
library;

import 'package:material_ui/material_ui.dart';

import '../../state/app_controller.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_content_frame.dart';
import '../../widgets/fit_text.dart';
import '../../widgets/state_views.dart';
import 'settings_catalog.dart';
import 'settings_search_sections.dart';
import 'settings_search_terms.dart';
import 'settings_usage_store.dart';
import 'spec/settings_fields_page.dart';
import 'spec/settings_spec.dart';
import 'spec/settings_tree.dart';

/// 一条搜索结果（入口级或字段级）。
class SettingsSearchHit {
  SettingsSearchHit.entry({required this.entry, required this.group})
    : section = null,
      item = null,
      target = null;
  SettingsSearchHit.field({
    required this.entry,
    required this.group,
    required this.section,
    required this.item,
  }) : target = null;
  SettingsSearchHit.custom({
    required this.entry,
    required this.group,
    required this.target,
  }) : section = null,
       item = null;

  final SearchTarget? target;
  String? get focusId => target?.$1 ?? item?.id;
  final SettingsEntrySpec entry;
  final String group;
  final SettingSectionSpec? section;
  final SettingItemSpec? item;

  late final String aliases = normalizeSearch(
    target?.$3 ?? settingsAliases[item?.id ?? entry.id] ?? '',
  );
  late final String haystack = normalizeSearch(
    [
      group,
      entry.title,
      if (!isField) entry.subtitle,
      if (section != null) section!.title,
      ?section?.description,
      ...?item?.searchTerms,
    ].join(' '),
  );
  late final String _normalizedTitle = normalizeSearch(title);
  static String normalizeSearch(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
  int rank(String q) {
    if (_normalizedTitle == q) return 5;
    if (_normalizedTitle.contains(q)) return 4;
    if (aliases.contains(q)) return 3;
    return haystack.contains(q) ? 1 : 0;
  }

  bool get isField => item != null || target != null;
  String get title => target?.$2 ?? item?.title ?? entry.title;
  String get subtitle {
    if (target != null) {
      if (target!.$1 == 'timeout' || target!.$1 == 'mode') {
        return '${entry.title} · 连接选项';
      }
      return target!.$1.startsWith('details.')
          ? '${entry.title} · 叙事细节'
          : entry.title;
    }
    return item == null
        ? entry.subtitle
        : '${entry.title} · ${section?.title ?? ''}';
  }

  IconData? get icon => entry.icon;
}

/// 建一次索引：入口 + 其下所有字段。
List<SettingsSearchHit> buildSettingsSearchIndex(AppController controller) {
  final SettingsRuntime runtime = SettingsRuntime(
    settings: controller.settings,
  );
  final List<SettingsSearchHit> hits = <SettingsSearchHit>[];
  // 树上的入口 + 不在主页但同样声明驱动的页面（采样参数、自由剪图、检查更新）。
  // 后者不列在主页，但用户搜「温度」「剪图」时应该能直接跳过去。
  final List<SettingsEntrySpec> entries = <SettingsEntrySpec>[
    ...settingsTree,
    ...settingsDetachedEntries,
  ];
  for (final SettingsEntrySpec spec in entries) {
    if (spec.visibleWhen != null && !spec.visibleWhen!(runtime)) continue;
    // 平台能力不满足的入口不参与搜索（与旧行为一致）。
    if (!settingsGateOpen(spec.gate) || spec.id == 'updateCheck') continue;
    final String groupTitle = settingsGroupById(spec.groupId).title;
    hits.add(SettingsSearchHit.entry(entry: spec, group: groupTitle));
    for (final target
        in customSearchTargets[spec.id] ?? const <SearchTarget>[]) {
      if (target.$1 == 'thinking' &&
          controller.settings.simpleModelMode &&
          controller.settings.provider != 'deepseek') {
        continue;
      }
      hits.add(
        SettingsSearchHit.custom(
          entry: spec,
          group: groupTitle,
          target: target,
        ),
      );
    }
    if (spec is! FieldsEntry) continue;
    for (final SettingSectionSpec section in spec.sections) {
      for (final SettingItemSpec item in section.items) {
        if (!item.searchable) continue;
        // 未探测生物识别前也能查到入口，进入后由宿主展示设备限制。
        if (!settingsItemVisible(item, runtime) &&
            !item.id.startsWith('security.requireAuthFor')) {
          final parent = searchParents[item.id];
          if (parent != null) {
            hits.add(
              SettingsSearchHit.custom(
                entry: spec,
                group: groupTitle,
                target: (
                  parent.$1,
                  '${item.title}（${parent.$2}）',
                  settingsAliases[item.id] ?? '',
                ),
              ),
            );
          }
          continue;
        }
        hits.add(
          SettingsSearchHit.field(
            entry: spec,
            group: groupTitle,
            section: section,
            item: item,
          ),
        );
      }
    }
  }
  return hits;
}

/// 设置搜索页：搜索 + 直达。
class SettingsSearchPage extends StatefulWidget {
  const SettingsSearchPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsSearchPage> createState() => _SettingsSearchPageState();
}

class _SettingsSearchPageState extends State<SettingsSearchPage> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  late List<SettingsSearchHit> _all;
  void _refreshIndex() {
    if (mounted) {
      setState(() => _all = buildSettingsSearchIndex(widget.controller));
    }
  }

  /// 「常用 / 最近使用」的两个 id 列表（来自使用记录）。
  List<String> _mostUsed = <String>[];
  List<String> _recent = <String>[];

  @override
  void initState() {
    super.initState();
    _all = buildSettingsSearchIndex(widget.controller);
    widget.controller.settingsChanges.addListener(_refreshIndex);
    _loadUsage();
  }

  Future<void> _loadUsage() async {
    final SettingsUsageStore store = SettingsUsageStore.instance;
    await store.ensureLoaded();
    if (!mounted) return;
    setState(() {
      _mostUsed = store.mostUsed();
      _recent = store.recentlyUsed();
    });
  }

  @override
  void dispose() {
    widget.controller.settingsChanges.removeListener(_refreshIndex);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _open(SettingsSearchHit hit) async {
    // 记一次打开：常用/最近使用靠它。
    SettingsUsageStore.instance.record(hit.entry.id);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => buildSettingsEntryPage(
          hit.entry,
          widget.controller,
          focusItemId: hit.focusId,
        ),
      ),
    );
    if (mounted) await _loadUsage();
  }

  @override
  Widget build(BuildContext context) {
    final List<SettingsSearchSection> sections = buildSearchSections(
      hits: _all,
      query: _query,
      mostUsedIds: _mostUsed,
      recentIds: _recent,
    );
    final bool searching = _query.trim().isNotEmpty;
    final bool nothingMatched =
        searching &&
        sections.every((SettingsSearchSection s) => s.hits.isEmpty);

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: '搜索设置',
            border: InputBorder.none,
          ),
          onChanged: (String v) => setState(() => _query = v),
        ),
      ),
      body: nothingMatched
          ? AppEmptyState(
              icon: Icons.search_off_outlined,
              title: '未找到与「$_query」相关的设置',
              description: '请尝试其他关键词。',
            )
          // 分区呈现：没搜索词时是「常用 / 最近使用」；有搜索词时按设置分组归并。
          // 行仍是直接贴在 surface 上、行间一根 Divider —— 每条结果形状一致，
          // 需要逐条扫读，套卡片只会减少一屏能看到几条。
          : AppContentFrame(
              maxWidth: AppSize.pageMaxWidth,
              child: ListView(
                padding: AppInsets.page,
                children: <Widget>[
                  for (final SettingsSearchSection section in sections) ...[
                    _SectionHeader(title: section.title, hint: section.hint),
                    for (final SettingsSearchHit hit in section.hits) ...[
                      ListTile(
                        contentPadding: AppInsets.tile,
                        leading: Icon(
                          hit.isField ? Icons.tune : hit.icon,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        title: FitText(hit.title),
                        // 结果按分组分区展示，分组名已经是分区标题；行内再拼一遍
                        // 就是同一句读两遍，还把副标题挤成「分组 · 条目 · 段」三级。
                        subtitle: FitText(hit.subtitle),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(hit),
                      ),
                      Divider(height: 1, indent: AppSpacing.lg),
                    ],
                    const SizedBox(height: AppSpacing.md),
                  ],
                ],
              ),
            ),
    );
  }
}

/// 分区标题（+ 可选提示）。
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.hint});

  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          FitText(
            title,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: AppWeight.medium,
            ),
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: FitText(
                hint!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

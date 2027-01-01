import 'settings_search_page.dart';

/// 搜索页里的一个分区（「常用」「最近使用」，或按分组归并的搜索结果）。
class SettingsSearchSection {
  const SettingsSearchSection({
    required this.title,
    required this.hits,
    this.hint,
  });

  final String title;
  final String? hint;
  final List<SettingsSearchHit> hits;
}

/// 空查询按打开记录推荐入口。有查询时先按相关度排序，同分沿用目录顺序。
List<SettingsSearchSection> buildSearchSections({
  required List<SettingsSearchHit> hits,
  required String query,
  required List<String> mostUsedIds,
  required List<String> recentIds,
  int limitPerSection = 6,
}) {
  final String q = SettingsSearchHit.normalizeSearch(query);

  if (q.isEmpty) {
    final Map<String, SettingsSearchHit> byEntryId =
        <String, SettingsSearchHit>{};
    for (final SettingsSearchHit hit in hits) {
      byEntryId.putIfAbsent(hit.entry.id, () => hit);
    }
    // 已合并的入口仍能从旧版使用记录回到新位置，保留原先的顺序。
    const moved = {
      'storyTime': 'conversationAdvanced',
      'conversationSort': 'conversationAdvanced',
      'bgm': 'tts',
      'communityServer': 'community',
      'communitySponsor': 'community',
      'updateCheck': 'about',
    };
    List<SettingsSearchHit> pick(List<String> ids) => <SettingsSearchHit>[
      for (final String id in ids.map((id) => moved[id] ?? id).toSet())
        if (byEntryId[id] != null) byEntryId[id]!,
    ].take(limitPerSection).toList();

    final recent = pick(recentIds);
    final recentKeys = recent.map((hit) => hit.entry.id).toSet();
    final frequent = pick(mostUsedIds)
        .where((h) => !recentKeys.contains(h.entry.id))
        .toList();
    final suggestions = byEntryId.values.take(limitPerSection).toList();
    return <SettingsSearchSection>[
      if (frequent.isEmpty && recent.isEmpty && suggestions.isNotEmpty)
        SettingsSearchSection(title: '推荐入口', hits: suggestions),
      if (frequent.isNotEmpty)
        SettingsSearchSection(title: '常用', hits: frequent),
      if (recent.isNotEmpty) SettingsSearchSection(title: '最近使用', hits: recent),
      if (recent.isEmpty)
        const SettingsSearchSection(
          title: '最近使用',
          hint: '暂无使用记录',
          hits: <SettingsSearchHit>[],
        ),
    ];
  }

  final ranked = <int, List<SettingsSearchHit>>{};
  for (final h in hits) {
    final score = h.rank(q);
    if (score > 0) (ranked[score] ??= []).add(h);
  }
  final matched = (ranked.keys.toList()..sort((a, b) => b.compareTo(a))).expand(
    (score) => ranked[score]!,
  );
  final Map<String, List<SettingsSearchHit>> byGroup =
      <String, List<SettingsSearchHit>>{};
  for (final SettingsSearchHit hit in matched) {
    byGroup.putIfAbsent(hit.group, () => <SettingsSearchHit>[]).add(hit);
  }
  return <SettingsSearchSection>[
    for (final MapEntry<String, List<SettingsSearchHit>> e in byGroup.entries)
      SettingsSearchSection(title: e.key, hits: e.value),
  ];
}

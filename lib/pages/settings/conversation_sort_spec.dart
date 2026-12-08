/// 设置 → 会话列表排序。
///
/// 三项互斥，一改即存。文案只讲「用户拿到什么」，不讲实现：
/// 「最近更新」两档的差别只在新的排上面还是下面，「自由排列」才需要拖。
library;

import 'package:material_ui/material_ui.dart';

import '../../models/app_settings.dart';
import '../../utils/conversation_sort.dart';
import 'spec/settings_spec.dart';

const String _sortTitle = '排序方式';
const String _sortSubtitle = '会话在列表里怎么排';
const String _sortHint = '换排序不会丢掉你拖动过的顺序，切回「自由排列」还是原样。';

final FieldsEntry conversationSortEntry = FieldsEntry(
  id: 'conversationSort',
  groupId: SettingsGroupId.dialogue,
  icon: Icons.sort_outlined,
  title: _sortTitle,
  subtitle: _sortSubtitle,
  statusOf: (AppSettings s) => _sortModeLabel(s.conversationSortMode),
  sections: <SettingSectionSpec>[
    SettingSectionSpec(
      id: 'conversationSort.mode',
      icon: Icons.sort_outlined,
      title: _sortTitle,
      description: _sortHint,
      items: <SettingItemSpec>[
        SettingChoice<ConversationSortMode>(
          id: 'conversationSort.modePicker',
          title: _sortTitle,
          subtitle: _sortSubtitle,
          key: kConversationSortModeKey,
          defaultValue: kDefaultConversationSortMode,
          layout: ChoiceLayout.radioList,
          options: const <ChoiceOption<ConversationSortMode>>[
            ChoiceOption<ConversationSortMode>(
              value: ConversationSortMode.recentFirst,
              label: '最近更新（新的在上）',
            ),
            ChoiceOption<ConversationSortMode>(
              value: ConversationSortMode.recentLast,
              label: '最近更新（新的在下）',
            ),
            ChoiceOption<ConversationSortMode>(
              value: ConversationSortMode.manual,
              label: '自由排列',
            ),
          ],
        ),
      ],
    ),
  ],
);

String _sortModeLabel(ConversationSortMode mode) {
  switch (mode) {
    case ConversationSortMode.recentFirst:
      return '新的在上';
    case ConversationSortMode.recentLast:
      return '新的在下';
    case ConversationSortMode.manual:
      return '自由排列';
  }
}

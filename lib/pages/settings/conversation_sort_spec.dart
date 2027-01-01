/// 设置 → 会话列表排序。
///
/// 三项互斥，一改即存。文案只讲「用户拿到什么」，不讲实现：
/// 「最近更新」两档的差别只在新的排上面还是下面，「自由排列」才需要拖。
library;

import 'package:material_ui/material_ui.dart';

import '../../models/app_settings.dart';
import '../../utils/conversation_sort.dart';
import 'spec/settings_spec.dart';

const String _sortTitle = '会话排序';
const String _sortSubtitle = '会话列表顺序';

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
      items: <SettingItemSpec>[
        SettingChoice<ConversationSortMode>(
          id: 'conversationSort.modePicker',
          title: _sortTitle,
          key: kConversationSortModeKey,
          defaultValue: kDefaultConversationSortMode,
          layout: ChoiceLayout.radioList,
          options: const <ChoiceOption<ConversationSortMode>>[
            ChoiceOption<ConversationSortMode>(
              value: ConversationSortMode.recentFirst,
              label: '更新时间：从新到旧',
            ),
            ChoiceOption<ConversationSortMode>(
              value: ConversationSortMode.recentLast,
              label: '更新时间：从旧到新',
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
      return '从新到旧';
    case ConversationSortMode.recentLast:
      return '从旧到新';
    case ConversationSortMode.manual:
      return '自由排列';
  }
}

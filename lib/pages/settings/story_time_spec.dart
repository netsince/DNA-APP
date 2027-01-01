/// 设置 → 剧情时间（配置驱动版）。
///
/// 一个开关：开启后聊天页的 ⋮ 菜单里会多一个「剧情时间」，可以设定故事里的
/// 日期时间，角色每轮都知道「现在几点、白天还是深夜」。
///
/// **默认关闭**。这个开关同时是新会话的默认值：会话自己的设定里可以单独覆盖
/// （见 `conversation_edit_page.dart` 的「高级」），没覆盖的会话就跟着它走。
library;

import 'package:material_ui/material_ui.dart';

import 'spec/settings_spec.dart';

const String _storyTimeTitle = '剧情时间';
const String _storyTimeSubtitle = '发送消息时自动推进剧情时间';

/// 剧情时间页的完整声明。
final FieldsEntry storyTimeEntry = FieldsEntry(
  id: 'storyTime',
  groupId: SettingsGroupId.dialogue,
  icon: Icons.schedule_outlined,
  title: _storyTimeTitle,
  subtitle: _storyTimeSubtitle,
  sections: <SettingSectionSpec>[
    SettingSectionSpec(
      id: 'storyTime.enable',
      icon: Icons.schedule_outlined,
      title: _storyTimeTitle,
      items: <SettingItemSpec>[
        SettingToggle(
          id: 'storyTime.enabled',
          title: '启用剧情时间',
          subtitle: '可在聊天菜单中设置日期和时间',
          key: 'storyTimeEnabled',
          defaultValue: false,
        ),
      ],
    ),
  ],
);

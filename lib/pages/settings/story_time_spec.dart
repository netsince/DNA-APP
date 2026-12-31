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
const String _storyTimeSubtitle = '角色知道现在几点、白天还是深夜';
const String _storyTimeHint =
    '开启后，聊天页的 ⋮ 菜单里会出现「剧情时间」：可以设定故事里的日期时间，'
    '每发一条消息自动往前推进一点。新会话默认沿用这里的开关。';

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
      description: _storyTimeHint,
      items: <SettingItemSpec>[
        SettingToggle(
          id: 'storyTime.enabled',
          title: _storyTimeTitle,
          subtitle: _storyTimeSubtitle,
          key: 'storyTimeEnabled',
          defaultValue: false,
        ),
      ],
    ),
  ],
);

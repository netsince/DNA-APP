/// 设置 → 剧情摘要与上下文（配置驱动版）。
///
/// 取代 `conversation_summary_page.dart`：8 个手写控件（1 开关 + 5 步进 + 2 文本框）
/// 与 `_autoSummary` / `_turns` / `_words` / `_ctxMessages` 及两个
/// `TextEditingController` 全部变成声明，页面不再自己维护镜像状态。
///
/// ## helper 文案为什么有的进 subtitle、有的进 hint
///
/// 渲染器对折叠数值项取 helper 的规则是 `item.hint ?? item.subtitle`：
/// * 写 subtitle —— 收起态不显示，展开后才当 helper 出现在控件下方，与旧页面
///   的 `CollapsibleNumberSetting(helper: ...)` 逐像素一致；
/// * 写 hint —— 展开时同样是 helper，但渲染器还会在条目下方再画一行常驻
///   提示（`SettingHint`），于是文案会出现两次。
///
/// 所以凡旧页面 helper 不超过 24 字（设置区副标题上限）的一律写 subtitle，
/// 超过的才退到 hint —— 让「长说明只在展开后出现」这条设计规矩尽量多成立。
///
/// ## 写入时机
///
/// 折叠控件旧页面是「每动一格就 saveXxx」，声明里写 onRelease 是因为渲染器
/// 改成拖动中只更新本地草稿、松手才落盘（同一个 `onChangeEnd` 通道）。
/// 文本框两者一致：回车/失焦才提交，声明为 onSubmit。
///
/// ## 没有 writeOverride
///
/// 旧页面的 saveSummarySettings / saveMaxContextMessages / saveLoreBudgetTokens
/// 等全是「copyWith 一个字段 + 落盘」；其中的 clamp 边界（0..1000 / 0..100000 /
/// 0..1000000 等）都宽于或等于这里声明的 min/max，控件本身已经把值限制在
/// 声明的范围内，因此走 `patchSettings` 与旧路径落盘结果相同。
library;

import 'package:material_ui/material_ui.dart';

import '../../widgets/setting_section.dart';
import '../../models/app_settings.dart';
import 'spec/settings_spec.dart';

/// 世界书注入的定位说明（词条本身在世界页编辑）。
Widget _loreScopeHint() => const SettingHint(
  '在「世界」中编辑词条',
  icon: Icons.info_outline,
);

/// 剧情摘要与上下文页的完整声明。
final FieldsEntry conversationSummaryEntry = FieldsEntry(
  id: 'conversationSummary',
  groupId: SettingsGroupId.dialogue,
  icon: Icons.history_edu_outlined,
  title: '记忆与摘要',
  subtitle: '摘要周期、字数、世界书',
  sections: <SettingSectionSpec>[
    SettingSectionSpec(
      id: 'conversationSummary.trigger',
      icon: Icons.history_edu_outlined,
      title: '自动摘要',
      summaryOf: (AppSettings s) => s.autoSummaryPrompt
          ? '每 ${s.summaryTurnInterval} 轮'
          : '已关闭',
      items: <SettingItemSpec>[
        // 旧页面拨这个开关时会连 summaryTurnInterval 一起写回（saveSummarySettings
        // 一次写两个字段），但写的是当前值 —— 只改一个键落盘结果相同。
        SettingToggle(
          id: 'conversationSummary.autoSummaryPrompt',
          title: '自动生成摘要',
          key: 'autoSummaryPrompt',
          defaultValue: true,
        ),
        SettingInt(
          id: 'conversationSummary.summaryTurnInterval',
          title: '摘要间隔',
          hint: '提问和回复各计一轮',
          key: 'summaryTurnInterval',
          defaultValue: 200,
          min: 10,
          max: 1000,
          step: 10,
          unit: '轮',
          saveMode: SettingsSaveMode.onRelease,
        ),
        SettingInt(
          id: 'conversationSummary.summaryWordThreshold',
          title: '摘要触发字数',
          hint: '新增字数或轮数达到任一条件即生成摘要',
          key: 'summaryWordThreshold',
          defaultValue: 6000,
          min: 0,
          max: 50000,
          step: 500,
          unit: '字',
          zeroLabel: '不限',
          saveMode: SettingsSaveMode.onRelease,
        ),
      ],
    ),
    SettingSectionSpec(
      id: 'conversationSummary.history',
      icon: Icons.inventory_2_outlined,
      title: '上下文范围',
      description: '超出上限时优先保留最近的消息',
      summaryOf: (AppSettings s) =>
          '${s.maxContextMessages} 条 · ${s.maxContextTokens} Token',
      items: <SettingItemSpec>[
        SettingInt(
          id: 'conversationSummary.maxContextMessages',
          title: '历史消息条数上限',
          key: 'maxContextMessages',
          defaultValue: 120,
          min: 0,
          max: 500,
          step: 10,
          unit: '条',
          zeroLabel: '不限',
          saveMode: SettingsSaveMode.onRelease,
        ),
        SettingInt(
          id: 'conversationSummary.maxContextTokens',
          title: '上下文容量上限',
          hint: '以 Token 为单位，实际用量因模型而异',
          key: 'maxContextTokens',
          defaultValue: 8000,
          min: 0,
          max: 100000,
          unit: 'Token',
          zeroLabel: '不限',
          editor: NumberEditor.textField,
          saveMode: SettingsSaveMode.onSubmit,
        ),
      ],
    ),
    SettingSectionSpec(
      id: 'conversationSummary.lore',
      icon: Icons.public_outlined,
      title: '世界书',
      summaryOf: (AppSettings s) =>
          '命中后 ${s.loreStickyRounds} 轮 · 最多 ${s.loreMaxEntries} 条',
      items: <SettingItemSpec>[
        SettingAction(
          id: 'conversationSummary.loreScopeHint',
          title: '世界书注入范围说明',
          searchable: false,
          builder: (BuildContext context, _) => _loreScopeHint(),
        ),
        // 这两项旧页面没传 step，由折叠组件按范围自动推导成 1（divisions 30 / 50）；
        // 这里用 SettingInt 的默认 step: 1，滑块刻度数与旧页面相同。
        SettingInt(
          id: 'conversationSummary.loreStickyRounds',
          title: '词条生效轮数',
          hint: '关键词匹配后，词条持续生效的轮数',
          key: 'loreStickyRounds',
          defaultValue: 3,
          min: 0,
          max: 30,
          unit: '轮',
          zeroLabel: '不持续',
          saveMode: SettingsSaveMode.onRelease,
        ),
        SettingInt(
          id: 'conversationSummary.loreMaxEntries',
          title: '单次引用词条上限',
          key: 'loreMaxEntries',
          defaultValue: 8,
          min: 0,
          max: 50,
          unit: '条',
          zeroLabel: '不限',
          saveMode: SettingsSaveMode.onRelease,
        ),
        SettingInt(
          id: 'conversationSummary.loreBudgetTokens',
          title: '世界书容量上限',
          subtitle: '超出上限时优先保留高优先级词条',
          key: 'loreBudgetTokens',
          defaultValue: 0,
          min: 0,
          max: 100000,
          unit: 'Token',
          zeroLabel: '不限',
          editor: NumberEditor.textField,
          saveMode: SettingsSaveMode.onSubmit,
        ),
      ],
    ),
  ],
);

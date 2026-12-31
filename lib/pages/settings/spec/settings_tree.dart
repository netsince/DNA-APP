/// 设置区的**唯一数据源**：设置主页、搜索、以及页面的字段渲染都读这一棵树。
///
/// ## 三条身份约定（为本地化留的路）
///
/// 1. **分组用 [SettingsGroupId] 当身份，不用分组名当 key。**
///    分组名是显示文案（会翻译），标识是身份（永不翻译）。从前这里是
///    `Map<String, IconData>{'AI 接入': …}` 加一个中文字符串数组排序 ——
///    一旦出英文界面，Map 的 key 全部失配、排序退化成原样。
/// 2. **入口与字段也各有稳定 id**（`id: 'security.requireAuthForApp'`），
///    搜索定位、测试断言、埋点都用它，跟文案无关。
/// 3. 显示文案只参与搜索匹配，不参与任何身份判断。
///
/// ## 迁移状态
///
/// * 已转成字段声明（[FieldsEntry]）：外观与聊天界面、回复与发送、剧情摘要与
///   上下文、消息与高级、安全与隐私。
/// * 仍是手写页面（[CustomEntry]）：AI 服务、提示词策略、语音合成、语音输入、
///   备份还原、社区两项、关于、开发者选项。
/// * 不在设置主页出现、但同样由声明驱动：[settingsDetachedEntries]
///   （从开发者选项/命令进入的页面）。
library;

import 'package:material_ui/material_ui.dart';

import 'package:dna/pages/settings/server_settings_body.dart';
import 'package:dna/pages/settings/sponsor_body.dart';
import '../../../models/app_settings.dart';
import '../../../state/app_controller.dart';
import 'settings_spec.dart';

import '../about_page.dart';
import '../advanced_settings_page.dart';
import '../ai_service_settings_page.dart';
import '../appearance_display_spec.dart';
import '../conversation_advanced_settings_spec.dart';
import '../conversation_prompt_strategy_page.dart';
import '../conversation_send_spec.dart';
import '../conversation_sort_spec.dart';
import '../conversation_summary_settings_spec.dart';
import '../data_settings_page.dart';
import '../free_image_settings_spec.dart';
import '../sampler_settings_spec.dart';
import '../security_settings_spec.dart';
import '../storage_settings_page.dart';
import '../story_time_spec.dart';
import '../tts_settings_spec.dart';
import '../update_settings_spec.dart';

/// 全部设置分组，**列表顺序即界面顺序**。
///
/// 2026-11 评审：分组数从 8 收到 5。四条原则——
/// 1. 组名只做分类，不复述组内条目名（旧版「AI 接入 → AI 服务与模型」同义反复）；
/// 2. 单入口不单独成组（原「记忆与上下文」「界面与显示」「关于」各自只有 1 项）；
/// 3. 归类按「用户会怎么找」，不是按页面文件怎么分（记忆并入聊天、语音并入显示与声音）；
/// 4. 低频的社区与关于合成一组，放在最后。
const List<SettingsGroupSpec> settingsGroups = <SettingsGroupSpec>[
  SettingsGroupSpec(
    id: SettingsGroupId.ai,
    title: 'AI 与模型',
    icon: Icons.memory,
  ),
  SettingsGroupSpec(
    id: SettingsGroupId.dialogue,
    title: '聊天',
    icon: Icons.chat_bubble_outline,
  ),
  SettingsGroupSpec(
    id: SettingsGroupId.appearance,
    title: '显示与声音',
    icon: Icons.palette_outlined,
  ),
  SettingsGroupSpec(
    id: SettingsGroupId.dataSecurity,
    title: '数据与安全',
    icon: Icons.shield_outlined,
  ),
  SettingsGroupSpec(
    id: SettingsGroupId.community,
    title: '社区与关于',
    icon: Icons.explore_outlined,
  ),
];

/// 按 id 取分组定义（渲染、搜索都走这里，不再各自维护映射）。
SettingsGroupSpec settingsGroupById(SettingsGroupId id) =>
    settingsGroups.firstWhere((SettingsGroupSpec g) => g.id == id);

/// 服务商的短标签（主页行尾当前值用；完整版在 AI 服务页自己渲染）。
String _providerShort(AppSettings s) {
  switch (s.provider) {
    case 'openai':
      return 'OpenAI 兼容';
    case 'anthropic':
      return 'Anthropic';
    case 'zhipu':
      return '智谱 GLM';
    case 'deepseek':
      return 'DeepSeek';
    default:
      return s.provider;
  }
}

/// 全部设置入口。
///
/// 行尾当前值（`statusOf`）只写在**能从 AppSettings 直接读出来**的入口上；
/// 需要扫描磁盘或读安装包信息的（占用空间、版本与开源）留空，不编数据。
final List<SettingsEntrySpec> settingsTree = <SettingsEntrySpec>[
  CustomEntry(
    id: 'aiService',
    groupId: SettingsGroupId.ai,
    icon: Icons.smart_toy_outlined,
    title: 'AI 服务',
    subtitle: '服务商、密钥、模型',
    statusOf: (AppSettings s) {
      final String model = s.selectedModel;
      if (model.isEmpty || model == 'none') return '未配置';
      return '${_providerShort(s)} · $model';
    },
    builder: (AppController c) => AiServiceSettingsPage(controller: c),
  ),
  CustomEntry(
    id: 'promptStrategy',
    groupId: SettingsGroupId.dialogue,
    icon: Icons.tune,
    title: '说话风格',
    subtitle: '性格、语气、长度',
    builder: (AppController c) => PromptStrategyPage(controller: c),
  ),
  conversationSendEntry,
  conversationSortEntry,
  conversationSummaryEntry,
  storyTimeEntry,
  ttsEntry,
  bgmEntry,
  appearanceEntry,
  CustomEntry(
    id: 'dataBackup',
    groupId: SettingsGroupId.dataSecurity,
    icon: Icons.storage_outlined,
    title: '备份与恢复',
    subtitle: '自动备份、导入导出',
    statusOf: (AppSettings s) => s.autoBackup ? '自动备份已开' : '自动备份已关',
    builder: (AppController c) => DataSettingsPage(controller: c),
  ),
  CustomEntry(
    id: 'storageUsage',
    groupId: SettingsGroupId.dataSecurity,
    icon: Icons.pie_chart_outline,
    title: '占用空间',
    subtitle: '分类占用、清理附件',
    builder: (AppController c) => StorageSettingsPage(controller: c),
  ),
  securityEntry,
  conversationAdvancedEntry,
  CustomEntry(
    id: 'communityServer',
    groupId: SettingsGroupId.community,
    icon: Icons.dns_outlined,
    title: '社区地址',
    subtitle: '官方或自建服务器',
    visibleWhen: (SettingsRuntime r) => r.settings.enableCommunity,
    builder: (AppController c) => Scaffold(
      appBar: AppBar(title: const Text('社区服务器')),
      body: const ServerSettingsBody(),
    ),
  ),
  CustomEntry(
    id: 'communitySponsor',
    groupId: SettingsGroupId.community,
    icon: Icons.volunteer_activism_outlined,
    title: '赞助社区',
    subtitle: '支持社区运转',
    visibleWhen: (SettingsRuntime r) => r.settings.enableCommunity,
    builder: (AppController c) => Scaffold(
      appBar: AppBar(title: const Text('赞助社区')),
      body: const SponsorBody(),
    ),
  ),
  CustomEntry(
    id: 'about',
    groupId: SettingsGroupId.community,
    icon: Icons.info_outline,
    title: '版本与开源',
    subtitle: '版本号、成员、许可',
    builder: (AppController c) => AboutPage(controller: c),
  ),
  CustomEntry(
    id: 'developer',
    groupId: SettingsGroupId.community,
    icon: Icons.terminal_outlined,
    title: '开发者选项',
    subtitle: '命令控制台与调试工具',
    // 默认藏起来：在「关于 → 版本号」连点 10 次才出现，再连点 10 次收起。
    // 里面有命令控制台和「清空全部数据」，不该让普通用户顺手点进去。
    visibleWhen: (SettingsRuntime r) => r.settings.developerOptionsUnlocked,
    builder: (AppController c) => AdvancedSettingsPage(controller: c),
  ),
];

/// 不在设置主页出现、但同样是「声明驱动」的字段页。
///
/// 它们的入口在开发者选项/命令里（自由剪图、检查更新、采样参数由 AI 服务页进入）。之所以要在这里登记，
/// 是因为「待迁移清单」的守卫测试要能看见它们 —— 否则这些 key 会被误判成
/// 「既没进树、又没登记」，跑去给它们补一份界面。
final List<FieldsEntry> settingsDetachedEntries = <FieldsEntry>[
  freeImageCropEntry,
  updateCheckEntry,
  samplerEntry,
];

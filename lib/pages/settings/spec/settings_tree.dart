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
library;

import 'package:material_ui/material_ui.dart';

import 'package:dna/pages/settings/server_settings_body.dart';
import 'package:dna/pages/settings/sponsor_body.dart';

import '../../../models/app_settings.dart';
import '../../../state/app_controller.dart';
import 'settings_spec.dart';
import '../../../utils/platform_capabilities.dart';

import '../about_page.dart';
import '../settings_catalog.dart';
import '../advanced_settings_page.dart';
import '../ai_service_settings_page.dart';
import '../ai_service_more_page.dart';
import '../prompt_strategy_advanced_page.dart';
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
const List<SettingsGroupSpec> settingsGroups = <SettingsGroupSpec>[
  SettingsGroupSpec(
    id: SettingsGroupId.ai,
    title: 'AI 与对话',
    icon: Icons.memory,
  ),
  SettingsGroupSpec(
    id: SettingsGroupId.dialogue,
    title: '聊天',
    icon: Icons.chat_bubble_outline,
  ),
  SettingsGroupSpec(
    id: SettingsGroupId.appearance,
    title: '应用',
    icon: Icons.palette_outlined,
  ),
  SettingsGroupSpec(
    id: SettingsGroupId.dataSecurity,
    title: '数据与支持',
    icon: Icons.shield_outlined,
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

// 按任务组合原字段。用稳定 id 取原声明，保留写入回调、条件和校验。
extension _Source on FieldsEntry {
  SettingSectionSpec section(String name) =>
      sections.singleWhere((s) => s.id == '$id.$name');
  SettingItemSpec field(String name) =>
      sections.expand((s) => s.items).singleWhere((i) => i.id == '$id.$name');
}

SettingAction _communityLink(String id, String title, WidgetBuilder page) =>
    SettingAction(
      id: id,
      title: title,
      visibleWhen: (r) => r.settings.enableCommunity,
      builder: (context, _) => ListTile(
        title: Text(title),
        trailing: const Icon(Icons.chevron_right),
        onTap: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: page)),
      ),
    );

/// 相关任务只提供链接，不重复定义字段，不重复生成搜索结果。
SettingSectionSpec _links(
  String source,
  List<(String, String, String)> links,
) => SettingSectionSpec(
  id: '$source.related',
  title: '相关设置',
  items: [
    for (final (title, page, field) in links)
      SettingAction(
        id: '$source.link.$field',
        title: title,
        searchable: false,
        builder: (context, controller) => ListTile(
          title: Text(title),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            final target = settingsTree.singleWhere((e) => e.id == page);
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => buildSettingsEntryPage(
                  target,
                  controller,
                  focusItemId: field,
                ),
              ),
            );
          },
        ),
      ),
  ],
);

/// 全部设置入口。
///
/// 行尾当前值（`statusOf`）只写在**能从 AppSettings 直接读出来**的入口上；
/// 需要扫描磁盘或读安装包信息的（占用空间、版本与开源）留空，不编数据。
final List<SettingsEntrySpec> settingsTree = <SettingsEntrySpec>[
  CustomEntry(
    id: 'aiService',
    groupId: SettingsGroupId.ai,
    icon: Icons.smart_toy_outlined,
    title: '模型与连接',
    subtitle: '服务商、密钥、模型、超时',
    statusOf: (AppSettings s) {
      final String model = s.selectedModel;
      if (model.isEmpty || model == 'none') return '未配置';
      return '${_providerShort(s)} · $model';
    },
    builder: (AppController c) => AiServiceSettingsPage(controller: c),
    focusedBuilder: (c, id) {
      if (id == 'timeout' || id == 'mode') {
        return AiServiceMorePage(controller: c, initialTab: 2, focusItemId: id);
      }
      if (!c.settings.simpleModelMode && id != 'model') {
        return AiServiceMorePage(
          controller: c,
          initialTab: id == 'provider' ? 1 : 0,
        );
      }
      return AiServiceSettingsPage(controller: c, focusItemId: id);
    },
  ),
  CustomEntry(
    id: 'promptStrategy',
    groupId: SettingsGroupId.ai,
    icon: Icons.tune,
    title: 'AI 回复',
    subtitle: '字数、段落、风格、尺度、重复控制',
    builder: (c) => PromptStrategyPage(controller: c),
    focusedBuilder: (c, id) => id.startsWith('details.')
        ? PromptStrategyAdvancedPage(
            controller: c,
            focusItemId: id.substring('details.'.length),
          )
        : PromptStrategyPage(controller: c, focusItemId: id),
  ),
  FieldsEntry(
    id: conversationSummaryEntry.id,
    groupId: SettingsGroupId.ai,
    icon: conversationSummaryEntry.icon,
    title: '记忆与摘要',
    subtitle: '历史消息、自动摘要、世界书、容量显示',
    sections: [
      conversationSummaryEntry.section('history'),
      SettingSectionSpec(
        id: 'memory.display',
        title: '用量显示',
        items: [appearanceEntry.field('showTokenDashboard')],
      ),
      conversationSummaryEntry.section('trigger'),
      conversationSummaryEntry.section('lore'),
    ],
  ),
  FieldsEntry(
    id: conversationSendEntry.id,
    groupId: SettingsGroupId.dialogue,
    icon: conversationSendEntry.icon,
    title: '输入与发送',
    subtitle: '输入栏、回车键、快速回复、灵感',
    sections: [
      SettingSectionSpec(
        id: 'input.layout',
        title: '输入栏',
        items: [
          appearanceEntry.field('chatInputStyle'),
          appearanceEntry.field('showUploadButton'),
          conversationSendEntry.field('showParenButton'),
        ],
      ),
      SettingSectionSpec(
        id: 'input.keyboard',
        title: '回车键',
        items: [conversationSendEntry.field('enterToSend')],
      ),
      conversationSendEntry.section('quickReply'),
      SettingSectionSpec(
        id: 'input.inspiration',
        title: '灵感',
        items: [conversationSendEntry.field('inspirationIncludeSummary')],
      ),
    ],
  ),
  FieldsEntry(
    id: conversationAdvancedEntry.id,
    groupId: SettingsGroupId.dialogue,
    icon: Icons.forum_outlined,
    title: '会话与消息',
    subtitle: '排序、剧情时间、消息操作、文本替换',
    sections: [
      ...conversationSortEntry.sections,
      ...storyTimeEntry.sections,
      SettingSectionSpec(
        id: 'messages.actions',
        title: '消息操作',
        items: [
          ...conversationAdvancedEntry.section('messageActions').items,
          conversationSendEntry.field('retrySequential'),
        ],
      ),
      SettingSectionSpec(
        id: 'messages.buttons',
        title: '气泡快捷按钮',
        items: [
          for (final name in [
            'showMessageRetry',
            'showMessageCopy',
            'showMessageContinue',
          ])
            appearanceEntry.field(name),
        ],
      ),
      conversationAdvancedEntry.section('textProcessing'),
      _links('messages', [
        ('删除确认', 'security', 'security.requireNameToDelete'),
      ]),
    ],
  ),
  FieldsEntry(
    id: 'chatAppearance',
    groupId: SettingsGroupId.dialogue,
    icon: Icons.chat_outlined,
    title: '聊天外观',
    subtitle: '背景、气泡、头像、半屏、横屏侧栏',
    sections: [
      SettingSectionSpec(
        id: 'chatAppearance.bubbles',
        title: '背景与气泡',
        items: [
          for (final name in [
            'chatMaskStrength',
            'chatBubbleOpacity',
            'showMessageAvatar',
          ])
            appearanceEntry.field(name),
        ],
      ),
      SettingSectionSpec(
        id: 'chatAppearance.layout',
        title: '聊天布局',
        items: [
          for (final name in [
            'halfScreenChat',
            'dynamicHalfScreen',
            'chatQuickSidebar',
            'chatSwipeSwitch',
          ])
            appearanceEntry.field(name),
        ],
      ),
      _links('chatAppearance', [
        ('全局字号', 'appearance', 'appearance.fontSizeStep'),
        ('输入栏样式', 'conversationSend', 'appearance.chatInputStyle'),
        ('气泡快捷按钮', 'conversationAdvanced', 'appearance.showMessageCopy'),
        ('显示记忆用量', 'conversationSummary', 'appearance.showTokenDashboard'),
      ]),
    ],
  ),
  FieldsEntry(
    id: appearanceEntry.id,
    groupId: SettingsGroupId.appearance,
    icon: appearanceEntry.icon,
    title: '主题与字体',
    subtitle: '深色模式、主题色、字号、应用图标',
    sections: [
      for (final name in ['theme', 'font', 'icon'])
        appearanceEntry.section(name),
    ],
  ),
  FieldsEntry(
    id: ttsEntry.id,
    groupId: SettingsGroupId.appearance,
    icon: ttsEntry.icon,
    title: '语音与音乐',
    subtitle: PlatformCapabilities.ttsSupported
        ? '自动朗读、音色、离线模型、背景音乐'
        : '背景音乐、音量',
    resolveRuntime: (controller, base) async =>
        PlatformCapabilities.ttsSupported
        ? await ttsEntry.resolveRuntime!(controller, base)
        : base,
    sections: [
      if (PlatformCapabilities.ttsSupported)
        ...ttsEntry.sections
      else
        SettingSectionSpec(
          id: 'audio.unavailable',
          title: '语音朗读',
          items: [
            SettingAction(
              id: 'audio.notice',
              title: '语音朗读',
              builder: (_, _) => const ListTile(title: Text('当前平台暂不支持语音朗读')),
            ),
          ],
        ),
      ...bgmEntry.sections,
    ],
  ),
  FieldsEntry(
    id: 'startup',
    groupId: SettingsGroupId.appearance,
    icon: Icons.navigation_outlined,
    title: '启动与导航',
    subtitle: '开场动画、上次会话、底部导航栏',
    sections: [
      SettingSectionSpec(
        id: 'startup.launch',
        title: '启动选项',
        items: [
          appearanceEntry.field('splashAnimation'),
          appearanceEntry.field('autoOpenLastChat'),
        ],
      ),
      SettingSectionSpec(
        id: 'startup.navigation',
        title: '导航与提示',
        items: [
          for (final name in [
            'showBottomNav',
            'showExitToMainApp',
            'snackDuration',
          ])
            appearanceEntry.field(name),
        ],
      ),
      _links('startup', [('社区入口', 'community', 'appearance.enableCommunity')]),
    ],
  ),
  FieldsEntry(
    id: 'community',
    groupId: SettingsGroupId.appearance,
    icon: Icons.explore_outlined,
    title: '社区',
    subtitle: '社区入口、服务器、赞助',
    statusOf: (s) => s.enableCommunity ? '已开启' : '已关闭',
    sections: [
      SettingSectionSpec(
        id: 'community.visibility',
        title: '导航',
        items: [appearanceEntry.field('enableCommunity')],
      ),
      SettingSectionSpec(
        id: 'community.services',
        title: '社区服务',
        items: [
          _communityLink(
            'communityServer',
            '社区服务器',
            (_) => Scaffold(
              appBar: AppBar(title: const Text('社区服务器')),
              body: const ServerSettingsBody(),
            ),
          ),
          _communityLink(
            'communitySponsor',
            '赞助社区',
            (_) => Scaffold(
              appBar: AppBar(title: const Text('赞助社区')),
              body: const SponsorBody(),
            ),
          ),
        ],
      ),
      _links('community', [('底部导航栏', 'startup', 'appearance.showBottomNav')]),
    ],
  ),
  CustomEntry(
    id: 'dataBackup',
    groupId: SettingsGroupId.dataSecurity,
    icon: Icons.storage_outlined,
    title: '备份与恢复',
    subtitle: '自动备份、导入导出',
    statusOf: (AppSettings s) => s.autoBackup ? '自动备份已开' : '自动备份已关',
    builder: (AppController c) => DataSettingsPage(controller: c),
    focusedBuilder: (c, id) => DataSettingsPage(controller: c, focusItemId: id),
  ),
  CustomEntry(
    id: 'storageUsage',
    groupId: SettingsGroupId.dataSecurity,
    icon: Icons.pie_chart_outline,
    title: '存储空间',
    subtitle: '存储明细、附件清理',
    builder: (AppController c) => StorageSettingsPage(controller: c),
  ),
  securityEntry,
  CustomEntry(
    id: 'about',
    groupId: SettingsGroupId.dataSecurity,
    icon: Icons.info_outline,
    title: '更新与关于',
    subtitle: '检查更新、版本、反馈、开源许可',
    builder: (AppController c) => AboutPage(controller: c),
    focusedBuilder: (c, id) => AboutPage(controller: c, focusItemId: id),
  ),
  CustomEntry(
    id: 'developer',
    groupId: SettingsGroupId.dataSecurity,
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

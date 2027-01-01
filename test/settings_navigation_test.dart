import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dna/models/conversation.dart';
import 'package:dna/models/ta.dart';
import 'package:dna/models/user_identity.dart';
import 'package:dna/models/world.dart';
import 'package:dna/pages/settings_page.dart';
import 'package:dna/pages/settings/settings_catalog.dart';
import 'package:dna/pages/settings/settings_anchor.dart';
import 'package:dna/pages/settings/settings_search_page.dart';
import 'package:dna/pages/settings/settings_search_sections.dart';
import 'package:dna/pages/settings/spec/settings_tree.dart';
import 'package:dna/pages/settings/spec/settings_spec.dart';
import 'package:dna/pages/settings/spec/settings_fields_page.dart';
import 'package:dna/services/hive_service.dart';
import 'package:dna/services/openai_service.dart';
import 'package:dna/services/settings_service.dart';
import 'package:dna/services/ta_service.dart';
import 'package:dna/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHive extends HiveService {
  @override
  Future<void> init() async {}
  @override
  Future<List<TA>> getTas() async => <TA>[];
  @override
  Future<List<UserIdentity>> getIdentities() async => <UserIdentity>[];
  @override
  Future<List<World>> getWorlds() async => <World>[];
  @override
  Future<List<Conversation>> getConversations() async => <Conversation>[];
  @override
  Future<List<String>> getConversationManualOrder() async => <String>[];
  @override
  Future<void> saveConversationManualOrder(List<String> order) async {}
  @override
  Future<void> deleteTa(String id) async {}
}

Future<AppController> controller() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final AppController c = AppController(
    settingsService: SettingsService(),
    openAiService: OpenAiService(),
    taService: TaService(),
    hiveService: _FakeHive(),
  );
  await c.initialize();

  return c;
}

void main() {
  test('跨页字段保留原 id 且只有一个编辑位置', () {
    final owners = <String, String>{};
    for (final page in settingsTree.whereType<FieldsEntry>()) {
      for (final item in page.sections.expand((s) => s.items)) {
        expect(owners.containsKey(item.id), isFalse, reason: item.id);
        owners[item.id] = page.id;
      }
    }
    expect(owners['appearance.enableCommunity'], 'community');
    expect(owners['appearance.splashAnimation'], 'startup');
    expect(owners['appearance.showTokenDashboard'], 'conversationSummary');
    expect(owners['appearance.chatInputStyle'], 'conversationSend');
    expect(owners['appearance.showMessageCopy'], 'conversationAdvanced');
    expect(owners['appearance.halfScreenChat'], 'chatAppearance');
    expect(owners['storyTime.enabled'], 'conversationAdvanced');
    expect(owners['tts.bgmVolume'], 'tts');
  });
  testWidgets('常用搜索词直达手写分区和字段，显示全部结果', (tester) async {
    final c = await controller();
    final hits = buildSettingsSearchIndex(c);
    List<SettingsSearchHit> findHits(String q) => buildSearchSections(
      hits: hits,
      query: q,
      mostUsedIds: [],
      recentIds: [],
    ).expand((s) => s.hits).toList();
    for (final pair in {
      '字数': 'length',
      '话太多': 'length',
      'API Key': 'provider',
      '字体大小': 'appearance.fontSizeStep',
      '关闭社区': 'appearance.enableCommunity',
      '请求超时': 'timeout',
      '口头禅': 'details.voice',
      '禁用词': 'words',
    }.entries) {
      final h = findHits(pair.key).first;
      expect(h.focusId, pair.value, reason: pair.key);
      await tester.pumpWidget(
        MaterialApp(
          home: KeyedSubtree(
            key: ValueKey(pair.key),
            child: buildSettingsEntryPage(h.entry, c, focusItemId: h.focusId),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: pair.key);
      if (h.target != null) {
        expect(find.byType(SettingsAnchor), findsOneWidget, reason: pair.key);
      }
    }
    expect(findHits('聊天').length, greaterThan(6));
    expect(
      findHits('字数').map((h) => h.focusId),
      contains('conversationSummary.summaryWordThreshold'),
    );
    expect(findHits('半屏展开').first.focusId, 'appearance.halfScreenChat');
    expect(findHits('立即检查更新').first.focusId, 'updates');
    expect(findHits('开发者选项'), isEmpty);
  });
  testWidgets('备份首页仅提供操作，替换提示保留在导入流程', (tester) async {
    final c = await controller();
    final page = settingsTree.singleWhere((e) => e.id == 'dataBackup');
    await tester.pumpWidget(MaterialApp(home: buildSettingsEntryPage(page, c)));
    await tester.pumpAndSettle();
    expect(find.text('从备份恢复'), findsWidgets);
    expect(find.text('导入对话'), findsWidgets);
    expect(find.textContaining('全部替换'), findsNothing);
    expect(find.textContaining('仅追加'), findsNothing);
    expect(find.textContaining('导入时可保留'), findsNothing);
  });

  testWidgets('社区关闭后保留入口和开关，重新开启后恢复服务入口', (tester) async {
    final c = await controller();
    await c.patchSettings('enableCommunity', false);
    final entry = settingsCatalog(c)
        .expand((g) => g.entries)
        .singleWhere((e) => e.spec.id == 'community');
    await tester.pumpWidget(MaterialApp(home: entry.page()));
    await tester.pumpAndSettle();
    expect(find.text('社区服务器'), findsNothing);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(c.settings.enableCommunity, isTrue);
    expect(find.text('社区服务器'), findsOneWidget);
  });
  testWidgets('回复段落和长度共享策略，连续修改不会丢失', (tester) async {
    final c = await controller();
    final page = settingsTree.singleWhere((s) => s.id == 'promptStrategy');
    await tester.pumpWidget(MaterialApp(home: buildSettingsEntryPage(page, c)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '3');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(c.settings.promptStrategy.formatMaxParagraphs, 3);
    final before = c.settings.promptStrategy.length;
    final other = find
        .byWidgetPredicate((w) => w is ChoiceChip && !w.selected)
        .first;
    await tester.ensureVisible(other);
    await tester.tap(other);
    await tester.pumpAndSettle();
    expect(c.settings.promptStrategy.length, isNot(before));
    expect(c.settings.promptStrategy.formatMaxParagraphs, 3);
  });
  testWidgets('宽窗目录与详情同时显示，窄窗保留目录', (tester) async {
    final c = await controller();
    final offset = ValueNotifier<double>(0);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1100, 800));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsBody(controller: c, scrollOffset: offset),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final memory = find.byWidgetPredicate(
      (w) =>
          w is ListTile &&
          w.leading is Icon &&
          (w.leading as Icon).icon == settingsTree[2].icon,
    );
    await tester.tap(memory.first);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsFieldsPage), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(375, 740));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsFieldsPage), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

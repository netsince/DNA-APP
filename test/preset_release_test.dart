import 'dart:convert';

import 'package:dna/models/conversation.dart';
import 'package:dna/models/ta.dart';
import 'package:dna/models/user_identity.dart';
import 'package:dna/models/world.dart';
import 'package:dna/services/hive_service.dart';
import 'package:dna/services/openai_service.dart';
import 'package:dna/services/preset_release_service.dart';
import 'package:dna/services/settings_service.dart';
import 'package:dna/services/ta_export_import_service.dart';
import 'package:dna/services/ta_service.dart';
import 'package:dna/state/app_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHive extends HiveService {
  final List<TA> tas = <TA>[];
  final List<Conversation> conversations = <Conversation>[];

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
  Future<void> upsertTa(TA ta) async {
    tas.removeWhere((TA t) => t.id == ta.id);
    tas.add(ta);
  }
  @override
  Future<void> upsertConversation(Conversation c) async {
    conversations.removeWhere((Conversation x) => x.id == c.id);
    conversations.add(c);
  }
}

/// 只带两个资源：清单 + 一张卡。
class _FakeAssets extends CachingAssetBundle {
  _FakeAssets(this.files);

  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async {
    final String? content = files[key];
    if (content == null) throw FlutterError('没有这个资源: $key');
    final List<int> bytes = utf8.encode(content);
    return ByteData.view(Uint8List.fromList(bytes).buffer);
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final String? content = files[key];
    if (content == null) throw FlutterError('没有这个资源: $key');
    return content;
  }
}

String _card(String id, String name) => jsonEncode(<String, dynamic>{
      'version': 2,
      'exportType': 'single',
      'exportedAt': '2026-01-01T00:00:00.000Z',
      'compressed': false,
      'character': <String, dynamic>{
        'id': id,
        'name': name,
        'gender': '无性',
        'persona': '测试用',
        'intro': '测试用',
        'opening': '你来了。',
        'tags': <String>[],
        'dialogueStyle': <dynamic>[],
        'images': <String, dynamic>{},
        'authorNoteInterval': 0,
      },
    });

Future<AppController> _boot() async {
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
  TestWidgetsFlutterBinding.ensureInitialized();

  test('释放：落卡 + 给第一张建会话，坏文件跳过不中断', () async {
    final AppController c = await _boot();
    final _FakeAssets assets = _FakeAssets(<String, String>{
      kPresetIndexAsset: jsonEncode(<String, dynamic>{
        'version': 1,
        'presets': <dynamic>[
          <String, dynamic>{'file': 'broken.dnata'},
          <String, dynamic>{'file': 'ok.dnata', 'startConversation': true},
        ],
      }),
      'assets/presets/broken.dnata': '{ 这不是 JSON',
      'assets/presets/ok.dnata': _card('preset.test', '示例角色'),
    });

    final PresetReleaseResult result =
        await PresetReleaseService.release(controller: c, bundle: assets);

    expect(result.entries, hasLength(2));
    expect(result.releasedCount, 1);
    expect(result.conversationsCreated, 1);
    expect(result.ok, isFalse, reason: '坏文件应如实记为失败');

    expect(c.getTaById('preset.test')?.name, '示例角色');
    expect(c.getConversationById('preset.conv.preset.test'), isNotNull);
  });

  test('释放是幂等的：第二次不重复建卡建会话', () async {
    final AppController c = await _boot();
    final _FakeAssets assets = _FakeAssets(<String, String>{
      kPresetIndexAsset: jsonEncode(<String, dynamic>{
        'version': 1,
        'presets': <dynamic>[
          <String, dynamic>{'file': 'ok.dnata', 'startConversation': true},
        ],
      }),
      'assets/presets/ok.dnata': _card('preset.test', '示例角色'),
    });

    await PresetReleaseService.release(controller: c, bundle: assets);
    final PresetReleaseResult second =
        await PresetReleaseService.release(controller: c, bundle: assets);

    expect(second.releasedCount, 0, reason: '同 id 已存在必须跳过');
    expect(second.conversationsCreated, 0);
  });

  test('清单缺失时安静跳过，不抛异常', () async {
    final AppController c = await _boot();
    final PresetReleaseResult result = await PresetReleaseService.release(
      controller: c,
      bundle: _FakeAssets(<String, String>{}),
    );
    expect(result.entries, isEmpty);
    expect(result.conversationsCreated, 0);
  });

  test('工程里 index.json 列出的每张卡都真的打进包并能被导入器解析', () async {
    // 走 rootBundle：既验证「文件真的被打进 assets」，也验证「能被导入器吃下」。
    final String indexRaw = await rootBundle.loadString(kPresetIndexAsset);
    final Map<String, dynamic> index =
        jsonDecode(indexRaw) as Map<String, dynamic>;
    final List<dynamic> presets = index['presets'] as List<dynamic>;
    expect(presets, isNotEmpty, reason: '清单是空的，新玩家什么也看不到');

    for (final Object? item in presets) {
      final String file = (item as Map<String, dynamic>)['file'] as String;
      final String raw = await rootBundle.loadString('$kPresetDir$file');
      final ExportImportResult<ImportResult> parsed =
          TaExportImportService.importCharacter(raw);
      expect(parsed.success, isTrue, reason: '$file 解析失败：${parsed.message}');
      final TA ta = parsed.data!.ta;
      expect(ta.name.isNotEmpty, isTrue, reason: '$file 没有名字');
      expect(ta.opening.isNotEmpty, isTrue,
          reason: '$file 没有开场白，就没有「内置聊天」');
    }
  });

  test('完成引导会释放卡片；连跑两次不会重复', () async {
    final AppController c = await _boot();
    await c.completeOobe();
    expect(c.settings.completedOobe, isTrue);
    // 真资源包 + 假 Hive：卡片与会话都应落库。
    expect(c.tas.where((TA t) => t.name == '林夏').length, 1);
    expect(c.tas.where((TA t) => t.name == '夏明朗').length, 1);
    expect(c.conversations.where((Conversation x) => x.taId.isNotEmpty).length,
        greaterThanOrEqualTo(1));

    final int before = c.tas.length;
    await c.completeOobe();
    await c.completeOobe();
    expect(c.tas.length, before, reason: '同 id 跳过，不会重复建卡');
  });
}

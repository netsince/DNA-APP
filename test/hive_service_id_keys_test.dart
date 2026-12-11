import 'dart:convert';
import 'dart:io';

import 'package:dna/models/conversation.dart';
import 'package:dna/models/dialogue_style.dart';
import 'package:dna/models/ta.dart';
import 'package:dna/models/user_identity.dart';
import 'package:dna/models/world.dart';
import 'package:dna/services/hive_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// 记账用的子类：数一数「读全表」被调了几次。
///
/// 这组测试守的不是「快了一点」，而是一条**结构性不变量**：
/// 改一条记录时不许把库里每一条都解码一遍。旧实现每次 upsert 都会调 `getX()`，
/// 所以这些断言在旧代码上是红的（见 PR 说明）。
class _SpyHiveService extends HiveService {
  int conversationReads = 0;
  int taReads = 0;
  int worldReads = 0;
  int identityReads = 0;

  @override
  Future<List<Conversation>> getConversations() {
    conversationReads++;
    return super.getConversations();
  }

  @override
  Future<List<TA>> getTas() {
    taReads++;
    return super.getTas();
  }

  @override
  Future<List<World>> getWorlds() {
    worldReads++;
    return super.getWorlds();
  }

  @override
  Future<List<UserIdentity>> getIdentities() {
    identityReads++;
    return super.getIdentities();
  }
}

Conversation _conv(String id) => Conversation(
  id: id,
  taId: 'ta-1',
  worldId: null,
  note: id,
  messages: <ConversationMessage>[
    ConversationMessage(id: '$id-m1', role: 'user', text: '你好', timestamp: 1),
  ],
  backgroundMode: 'none',
  summaries: const <ConversationSummary>[],
  archived: false,
  isGroup: false,
  groupName: '',
  groupPrompt: '',
  memberTaIds: const <String>['ta-1'],
  activeTaId: 'ta-1',
);

TA _ta(String id) => TA(
  id: id,
  name: id,
  gender: '',
  persona: '',
  intro: '',
  opening: '',
  tags: const <String>[],
  images: const <String, String>{},
  dialogueStyle: const <DialogueTurn>[],
  archived: false,
);

World _world(String id) => World(
  id: id,
  name: id,
  summary: '',
  description: '',
  tags: const <String>[],
  forbiddenWords: const <String>[],
  entries: const <WorldEntry>[],
  archived: false,
);

UserIdentity _identity(String id) =>
    UserIdentity(id: id, name: id, persona: '');

void main() {
  late Directory dir;
  late _SpyHiveService hive;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dna_hive_idkeys_');
    Hive.init(dir.path);
    hive = _SpyHiveService();
  });

  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('改一条不许读全表（旧实现每次都读）', () {
    test('upsertConversation 不读会话库', () async {
      await hive.upsertConversation(_conv('c1'));
      expect(hive.conversationReads, 0);
    });

    test('upsertTa 不读角色库', () async {
      await hive.upsertTa(_ta('ta-1'));
      expect(hive.taReads, 0);
    });

    test('upsertWorld 不读世界库', () async {
      await hive.upsertWorld(_world('w1'));
      expect(hive.worldReads, 0);
    });

    test('upsertIdentity 不读身份库', () async {
      await hive.upsertIdentity(_identity('i1'));
      expect(hive.identityReads, 0);
    });

    test('deleteConversation 不读会话库', () async {
      await hive.upsertConversation(_conv('c1'));
      await hive.deleteConversation('c1');
      expect(hive.conversationReads, 0);
    });
  });

  group('id 键的基本行为', () {
    test('同一 id 反复 upsert 只有一条，内容是最后一次', () async {
      await hive.upsertConversation(_conv('c1'));
      await hive.upsertConversation(_conv('c1').copyWith(note: '改过'));
      final List<Conversation> all = await hive.getConversations();
      expect(all, hasLength(1));
      expect(all.single.note, '改过');
    });

    test('更新已有记录不打乱它在列表里的位置', () async {
      await hive.upsertConversation(_conv('a'));
      await hive.upsertConversation(_conv('b'));
      await hive.upsertConversation(_conv('c'));
      await hive.upsertConversation(_conv('a').copyWith(note: '改过'));
      expect(
        (await hive.getConversations()).map((Conversation c) => c.id).toList(),
        <String>['a', 'b', 'c'],
      );
    });

    test('删除只影响那一条，其余顺序不变', () async {
      for (final String id in <String>['a', 'b', 'c']) {
        await hive.upsertConversation(_conv(id));
      }
      await hive.deleteConversation('b');
      expect(
        (await hive.getConversations()).map((Conversation c) => c.id).toList(),
        <String>['a', 'c'],
      );
    });

    test('saveConversations 按传入顺序落盘', () async {
      await hive.saveConversations(<Conversation>[
        _conv('z'),
        _conv('y'),
        _conv('x'),
      ]);
      expect(
        (await hive.getConversations()).map((Conversation c) => c.id).toList(),
        <String>['z', 'y', 'x'],
      );
    });
  });

  group('只改顺序（拖拽排序）', () {
    test('saveConversationOrder 只换顺序，记录内容不动', () async {
      await hive.upsertConversation(_conv('a'));
      await hive.upsertConversation(_conv('b'));
      await hive.upsertConversation(_conv('c'));
      final Box<String> box = await Hive.openBox<String>('conversations');
      final String before = box.get('a')!;

      await hive.saveConversationOrder(<String>['c', 'a', 'b']);

      expect(
        (await hive.getConversations()).map((Conversation c) => c.id).toList(),
        <String>['c', 'a', 'b'],
      );
      expect(box.get('a'), before, reason: '记录不该被重写');
    });

    test('saveTaOrder 后顺序生效', () async {
      await hive.upsertTa(_ta('t1'));
      await hive.upsertTa(_ta('t2'));
      await hive.saveTaOrder(<String>['t2', 't1']);
      expect(
        (await hive.getTas()).map((TA t) => t.id).toList(),
        <String>['t2', 't1'],
      );
    });

    test('saveWorldOrder 后顺序生效', () async {
      await hive.upsertWorld(_world('w1'));
      await hive.upsertWorld(_world('w2'));
      await hive.saveWorldOrder(<String>['w2', 'w1']);
      expect(
        (await hive.getWorlds()).map((World w) => w.id).toList(),
        <String>['w2', 'w1'],
      );
    });

    test('顺序表里有死 id 时跳过，不影响其余记录', () async {
      await hive.upsertConversation(_conv('a'));
      await hive.upsertConversation(_conv('b'));
      await hive.saveConversationOrder(<String>['ghost', 'b', 'a']);
      expect(
        (await hive.getConversations()).map((Conversation c) => c.id).toList(),
        <String>['b', 'a'],
      );
    });
  });

  group('老数据（下标键）迁移', () {
    test('读一次就迁成 id 键，顺序与内容都不变', () async {
      final Box<String> box = await Hive.openBox<String>('conversations');
      await box.put('0', jsonEncode(_conv('c1').toJson()));
      await box.put('1', jsonEncode(_conv('c2').toJson()));
      await box.put('2', jsonEncode(_conv('c3').toJson()));

      final List<Conversation> all = await hive.getConversations();
      expect(all.map((Conversation c) => c.id).toList(), <String>['c1', 'c2', 'c3']);
      expect(box.keys.toList(), <String>['c1', 'c2', 'c3']);
    });

    test('迁移之后再读不会改变任何东西（幂等）', () async {
      final Box<String> box = await Hive.openBox<String>('conversations');
      await box.put('0', jsonEncode(_conv('c1').toJson()));
      await hive.getConversations();
      final String snapshot = box.get('c1')!;

      await hive.getConversations();
      await hive.getConversations();

      expect(box.keys.toList(), <String>['c1']);
      expect(box.get('c1'), snapshot);
    });

    test('迁移后新增的记录追加在末尾，不插到老记录前面', () async {
      final Box<String> box = await Hive.openBox<String>('conversations');
      await box.put('0', jsonEncode(_conv('old').toJson()));
      await hive.upsertConversation(_conv('new'));
      expect(
        (await hive.getConversations()).map((Conversation c) => c.id).toList(),
        <String>['old', 'new'],
      );
    });

    test('解不开的记录保留原键，不静默丢弃', () async {
      final Box<String> box = await Hive.openBox<String>('tas');
      await box.put('0', '{"id":"ta-1","name":"林夏","images":{}}');
      await box.put('1', 'not-a-json');
      await hive.getTas();
      expect(box.containsKey('ta-1'), isTrue);
      expect(box.containsKey('1'), isTrue, reason: '解不开的记录也要留着');
    });
  });
}

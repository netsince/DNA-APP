import 'dart:convert';
import 'dart:io';

import 'package:dna/models/conversation.dart';
import 'package:dna/models/ta.dart';
import 'package:dna/services/hive_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// 0.4.4 的迁移回归测试。
///
/// 背景：0.4.2 的迁移只处理**字符串键**（`whereType<String>()`），而旧实现写入有两条路：
/// 整表保存用 `put('0', …)`（字符串键），单条新增用 `add(…)`（**整数键**）。
/// 于是一部分用户的 box 里两种键混着放：整数键那批既没被迁走，又被随后的
/// `box.clear()` 一起删掉 —— 这就是升级后「数据没了」的根因。
///
/// 这组测试守三条不变量：
/// 1. 整数键、字符串键、混合键，迁移后一条都不能少；
/// 2. 已经升过级（完成标记=2）但残留整数键的 box，启动自愈后要能读出来；
/// 3. 迁移幂等：连跑几次结果一致。
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dna_hive_migration_');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  String taJson(String id) => jsonEncode(<String, Object>{
        'id': id,
        'name': id,
        'gender': '',
        'persona': '',
        'intro': '',
        'opening': '',
        'tags': <String>[],
        'images': <String, String>{},
        'dialogueStyle': <Object>[],
        'archived': false,
      });

  test('整数键（旧 add 路径）的记录迁移后不能丢', () async {
    final Box<String> box = await Hive.openBox<String>('tas');
    await box.add(taJson('ta-1'));
    await box.add(taJson('ta-2'));
    await box.add(taJson('ta-3'));
    await box.close();

    final HiveService hive = HiveService();
    final List<TA> tas = await hive.getTas();

    expect(tas.map((TA t) => t.id).toList(), <String>['ta-1', 'ta-2', 'ta-3']);
  });

  test('字符串键 + 整数键混合时，两边都要保留', () async {
    final Box<String> box = await Hive.openBox<String>('tas');
    await box.put('0', taJson('ta-a'));
    await box.add(taJson('ta-b'));
    await box.put('1', taJson('ta-c'));
    await box.close();

    final HiveService hive = HiveService();
    final List<TA> tas = await hive.getTas();

    expect(tas.length, 3);
    expect(tas.map((TA t) => t.id).toSet(), <String>{'ta-a', 'ta-b', 'ta-c'});
  });

  test('已经标记为完成但残留整数键（0.4.2/0.4.3 用户）：自愈后能读到', () async {
    // 模拟：迁移写过完成标记，但整数键那批被跳过、侥幸没被 clear 掉。
    final Box<int> meta = await Hive.openBox<int>('dna_meta');
    await meta.put('schema.tas', 2);
    await meta.put('schema.conversations', 2);
    await meta.put('schema.worlds', 2);
    await meta.put('schema.identities', 2);
    await meta.close();

    final Box<String> box = await Hive.openBox<String>('tas');
    await box.put('ta-a', taJson('ta-a'));
    await box.add(taJson('ta-b')); // 残留的整数键
    await box.close();

    final HiveService hive = HiveService();
    final List<TA> tas = await hive.getTas();

    expect(tas.map((TA t) => t.id).toSet(), <String>{'ta-a', 'ta-b'});
  });

  test('迁移幂等：连续读两次结果一致，记录数不变', () async {
    final Box<String> box = await Hive.openBox<String>('tas');
    await box.add(taJson('ta-1'));
    await box.put('1', taJson('ta-2'));
    await box.close();

    final HiveService first = HiveService();
    final List<String> ids1 = (await first.getTas()).map((TA t) => t.id).toList();
    await first.getTas();

    final Box<String> after = await Hive.openBox<String>('tas');
    final int rowsAfterFirst = after.length;
    await after.close();

    final HiveService second = HiveService();
    final List<String> ids2 = (await second.getTas()).map((TA t) => t.id).toList();

    expect(ids2, ids1);
    expect(rowsAfterFirst, 2);
  });

  test('会话消息一个字都不能少（大记录）', () async {
    final List<ConversationMessage> messages = <ConversationMessage>[
      for (int i = 0; i < 400; i++)
        ConversationMessage(id: 'm$i', role: 'user', text: '第 $i 句', timestamp: i),
    ];
    final Conversation conv = Conversation(
      id: 'c1',
      taId: 'ta-1',
      worldId: null,
      note: 'note',
      messages: messages,
      backgroundMode: 'none',
      summaries: const <ConversationSummary>[],
      archived: false,
      isGroup: false,
      groupName: '',
      groupPrompt: '',
      memberTaIds: const <String>['ta-1'],
      activeTaId: 'ta-1',
    );

    final Box<String> box = await Hive.openBox<String>('conversations');
    await box.add(jsonEncode(conv.toJson())); // 旧实现的单条新增路径
    await box.close();

    final HiveService hive = HiveService();
    final List<Conversation> convs = await hive.getConversations();

    expect(convs.length, 1);
    expect(convs.single.messages.length, 400);
  });
}

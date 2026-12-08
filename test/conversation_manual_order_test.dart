import 'package:dna/models/conversation.dart';
import 'package:dna/services/hive_service.dart';
import 'package:dna/state/conversation_store.dart';
import 'package:dna/utils/conversation_sort.dart';
import 'package:flutter_test/flutter_test.dart';

/// 只记账、不碰磁盘的 Hive 替身。
///
/// 这里不桩 [HiveService]，而是**真的**用它的 [HiveService.getConversations] 语义：
/// 记账的就是真正会被 `sortedConversations` 读到的那批对象。
class _RecordingHive extends HiveService {
  _RecordingHive(this.savedOrder);

  /// 槽位表被写过几次、每次写的是什么。
  final List<List<String>> savedOrder;

  @override
  Future<void> init() async {}

  @override
  Future<void> upsertConversation(Conversation conversation) async {}

  @override
  Future<void> deleteConversation(String id) async {}

  @override
  Future<void> saveConversations(List<Conversation> conversations) async {}

  @override
  Future<void> saveConversationManualOrder(List<String> order) async {
    savedOrder.add(List<String>.from(order));
  }
}

Conversation _conv(String id, {int createdAt = 0, int updatedAt = 0}) =>
    Conversation(
      id: id,
      taId: 'ta-$id',
      worldId: null,
      note: id,
      messages: const <ConversationMessage>[],
      backgroundMode: 'none',
      summaries: const <ConversationSummary>[],
      archived: false,
      isGroup: false,
      groupName: '',
      groupPrompt: '',
      memberTaIds: <String>['ta-$id'],
      activeTaId: 'ta-$id',
      createdAt: createdAt,
      updatedAt: updatedAt,
    );

void main() {
  late List<List<String>> savedOrder;
  late ConversationStore store;

  setUp(() {
    savedOrder = <List<String>>[];
    store = ConversationStore(
      hive: _RecordingHive(savedOrder),
      onChanged: () {},
    );
  });

  group('槽位表（自由排列）', () {
    test('新建会话追加到槽位末尾 = 自由排列里在最下面', () async {
      await store.upsert(_conv('a', createdAt: 100));
      await store.upsert(_conv('b', createdAt: 200));
      await store.upsert(_conv('c', createdAt: 300));
      expect(store.manualOrder, <String>['a', 'b', 'c']);
    });

    test('再次 upsert 已有会话不动槽位（发消息不重排）', () async {
      await store.upsert(_conv('a', createdAt: 100));
      await store.upsert(_conv('b', createdAt: 200));
      await store.upsert(_conv('a', createdAt: 100));
      await store.upsert(_conv('a', createdAt: 100));
      expect(store.manualOrder, <String>['a', 'b']);
    });

    test('删除会话会把它从槽位表里摘掉', () async {
      await store.upsert(_conv('a', createdAt: 100));
      await store.upsert(_conv('b', createdAt: 200));
      await store.upsert(_conv('c', createdAt: 300));
      await store.delete('b');
      expect(store.manualOrder, <String>['a', 'c']);
    });

    test('拖拽只写槽位表，不改会话本身的存储顺序', () async {
      await store.upsert(_conv('a', createdAt: 100));
      await store.upsert(_conv('b', createdAt: 200));
      await store.upsert(_conv('c', createdAt: 300));
      await store.reorderSubset(<String>['c', 'a', 'b']);
      expect(store.manualOrder, <String>['c', 'a', 'b']);
      // 记录列表还是创建顺序 —— 拖拽没有整表重写。
      expect(
        store.items.map((Conversation c) => c.id).toList(),
        <String>['a', 'b', 'c'],
      );
      expect(savedOrder.last, <String>['c', 'a', 'b']);
    });

    test('切到别的模式再切回来，槽位顺序原样保留', () async {
      await store.upsert(_conv('a', createdAt: 100));
      await store.upsert(_conv('b', createdAt: 200));
      await store.upsert(_conv('c', createdAt: 300));
      // 拖成与时间序**相反**的顺序，这样「切回来还是原样」才不会是巧合。
      await store.reorderSubset(<String>['c', 'b', 'a']);
      final List<String> before = store.manualOrder;

      // 「最近更新」模式下：只是不读槽位表，排序走时间（真实时间戳，不是那时候的测试值）。
      final List<String> recent = sortConversations(
        store.items,
        mode: ConversationSortMode.recentFirst,
      ).map((Conversation c) => c.id).toList();
      final List<Conversation> byTimeList = <Conversation>[...store.items]
        ..sort(
          (Conversation x, Conversation y) =>
              y.updatedAt.compareTo(x.updatedAt),
        );
      expect(recent, byTimeList.map((Conversation c) => c.id).toList());

      // 切回自由排列：还是拖动后的顺序，与时间序无关。
      expect(store.manualOrder, before);
      expect(before, <String>['c', 'b', 'a']);
      expect(
        sortConversations(
          store.items,
          mode: ConversationSortMode.manual,
          manualOrder: store.manualOrder,
        ).map((Conversation c) => c.id).toList(),
        <String>['c', 'b', 'a'],
      );
    });

    test('规范化：没进过槽位表的老会话按 createdAt 追加到末尾', () async {
      store.replaceAll(
        singles: <Conversation>[
          _conv('new', createdAt: 900),
          _conv('old', createdAt: 100),
        ],
        groups: const <Conversation>[],
        manualOrder: <String>[],
      );
      await store.syncManualOrder();
      expect(store.manualOrder, <String>['old', 'new']);
    });

    test('规范化：槽位表里的死 id 被清掉', () async {
      store.replaceAll(
        singles: <Conversation>[_conv('a', createdAt: 100)],
        groups: const <Conversation>[],
        manualOrder: <String>['ghost', 'a'],
      );
      await store.syncManualOrder();
      expect(store.manualOrder, <String>['a']);
    });
  });

  group('活动时间', () {
    test('已有会话再次写回时刷新 updatedAt', () async {
      await store.upsert(_conv('a', createdAt: 100, updatedAt: 100));
      final int before =
          store.byId('a')!.updatedAt;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await store.upsert(store.byId('a')!.copyWith(note: '改过'));
      expect(store.byId('a')!.updatedAt, greaterThan(before));
    });

    test('刷新 updatedAt 不改 createdAt', () async {
      await store.upsert(_conv('a', createdAt: 100, updatedAt: 100));
      await store.upsert(store.byId('a')!.copyWith(note: '改过'));
      expect(store.byId('a')!.createdAt, 100);
    });

    test('新建时没有时间戳会被补上，不会留 0 沉底', () async {
      await store.upsert(_conv('fresh'));
      expect(store.byId('fresh')!.createdAt, greaterThan(0));
    });
  });
}

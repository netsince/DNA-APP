import 'package:dna/models/conversation.dart';
import 'package:dna/utils/conversation_sort.dart';
import 'package:flutter_test/flutter_test.dart';

Conversation _conv(
  String id, {
  int createdAt = 0,
  int updatedAt = 0,
  bool pinned = false,
}) =>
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
      pinned: pinned,
    );

List<String> _ids(List<Conversation> list) =>
    list.map((Conversation c) => c.id).toList();

void main() {
  group('最近更新', () {
    test('新的在上：按 updatedAt 降序', () {
      final List<Conversation> list = <Conversation>[
        _conv('a', updatedAt: 100),
        _conv('b', updatedAt: 300),
        _conv('c', updatedAt: 200),
      ];
      expect(
        _ids(sortConversations(list, mode: ConversationSortMode.recentFirst)),
        <String>['b', 'c', 'a'],
      );
    });

    test('新的在下：按 updatedAt 升序', () {
      final List<Conversation> list = <Conversation>[
        _conv('a', updatedAt: 100),
        _conv('b', updatedAt: 300),
        _conv('c', updatedAt: 200),
      ];
      expect(
        _ids(sortConversations(list, mode: ConversationSortMode.recentLast)),
        <String>['a', 'c', 'b'],
      );
    });

    test('没有消息的新会话用 createdAt 顶上，不会沉底', () {
      final List<Conversation> list = <Conversation>[
        _conv('old', createdAt: 100, updatedAt: 100),
        _conv('fresh', createdAt: 900),
      ];
      expect(
        _ids(sortConversations(list, mode: ConversationSortMode.recentFirst)),
        <String>['fresh', 'old'],
      );
    });

    test('置顶不参与排序：pinned 的照样按时间排', () {
      final List<Conversation> list = <Conversation>[
        _conv('pinnedOld', updatedAt: 100, pinned: true),
        _conv('plainNew', updatedAt: 900),
      ];
      expect(
        _ids(sortConversations(list, mode: ConversationSortMode.recentFirst)),
        <String>['plainNew', 'pinnedOld'],
      );
    });

    test('时间相同时保持原顺序（List.sort 不稳定，必须自己兜底）', () {
      final List<Conversation> list = <Conversation>[
        _conv('a', updatedAt: 500),
        _conv('b', updatedAt: 500),
        _conv('c', updatedAt: 500),
        _conv('d', updatedAt: 500),
        _conv('e', updatedAt: 500),
      ];
      expect(
        _ids(sortConversations(list, mode: ConversationSortMode.recentFirst)),
        <String>['a', 'b', 'c', 'd', 'e'],
      );
    });

    test('两个模式互逆（同一批数据）', () {
      final List<Conversation> list = <Conversation>[
        _conv('a', updatedAt: 100),
        _conv('b', updatedAt: 300),
        _conv('c', updatedAt: 200),
      ];
      final List<String> desc = _ids(
        sortConversations(list, mode: ConversationSortMode.recentFirst),
      );
      final List<String> asc = _ids(
        sortConversations(list, mode: ConversationSortMode.recentLast),
      );
      expect(desc.reversed.toList(), asc);
    });
  });

  group('自由排列', () {
    test('按槽位顺序排，与时间无关', () {
      final List<Conversation> list = <Conversation>[
        _conv('a', createdAt: 100),
        _conv('b', createdAt: 200),
        _conv('c', createdAt: 300),
      ];
      expect(
        _ids(
          sortConversations(
            list,
            mode: ConversationSortMode.manual,
            manualOrder: <String>['c', 'a', 'b'],
          ),
        ),
        <String>['c', 'a', 'b'],
      );
    });

    test('不在槽位表里的 id 追加到末尾，不丢会话', () {
      final List<Conversation> list = <Conversation>[
        _conv('a'),
        _conv('b'),
        _conv('imported'),
      ];
      expect(
        _ids(
          sortConversations(
            list,
            mode: ConversationSortMode.manual,
            manualOrder: <String>['b', 'a'],
          ),
        ),
        <String>['b', 'a', 'imported'],
      );
    });

    test('槽位表为空时保持原顺序', () {
      final List<Conversation> list = <Conversation>[
        _conv('a'),
        _conv('b'),
      ];
      expect(
        _ids(sortConversations(list, mode: ConversationSortMode.manual)),
        <String>['a', 'b'],
      );
    });
  });

  group('老数据迁移', () {
    test('缺失时间戳时用最早/最晚消息时间回填', () {
      final Map<String, dynamic> json = <String, dynamic>{
        'id': 'legacy',
        'taId': 'ta',
        'worldId': null,
        'note': '',
        'backgroundMode': 'none',
        'archived': false,
        'isGroup': false,
        'groupName': '',
        'groupPrompt': '',
        'memberTaIds': <String>['ta'],
        'activeTaId': 'ta',
        'messages': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'm1',
            'role': 'user',
            'text': 'hi',
            'timestamp': 5000,
          },
          <String, dynamic>{
            'id': 'm2',
            'role': 'assistant',
            'text': 'hello',
            'timestamp': 9000,
          },
        ],
      };
      final Conversation c = Conversation.fromJson(json);
      expect(c.createdAt, 5000);
      expect(c.updatedAt, 9000);
    });

    test('空会话回填 0', () {
      final Conversation c = Conversation.fromJson(<String, dynamic>{
        'id': 'empty',
        'taId': 'ta',
      });
      expect(c.createdAt, 0);
      expect(c.updatedAt, 0);
    });

    test('已有时间戳时不覆盖', () {
      final Conversation c = Conversation.fromJson(<String, dynamic>{
        'id': 'x',
        'taId': 'ta',
        'createdAt': 111,
        'updatedAt': 222,
        'messages': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'm1',
            'role': 'user',
            'text': 'hi',
            'timestamp': 999,
          },
        ],
      });
      expect(c.createdAt, 111);
      expect(c.updatedAt, 222);
    });

    test('toJson / fromJson 往返一致', () {
      final Conversation c = _conv('rt', createdAt: 10, updatedAt: 20);
      final Conversation back = Conversation.fromJson(c.toJson());
      expect(back.createdAt, 10);
      expect(back.updatedAt, 20);
    });
  });

  group('模式名往返', () {
    test('每个模式名都能解回自身', () {
      for (final ConversationSortMode m in ConversationSortMode.values) {
        expect(conversationSortModeFromName(m.name), m);
      }
    });

    test('未知值与 null 退回默认', () {
      expect(
        conversationSortModeFromName('nonsense'),
        kDefaultConversationSortMode,
      );
      expect(conversationSortModeFromName(null), kDefaultConversationSortMode);
    });
  });
}

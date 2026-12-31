import 'package:dna/models/conversation.dart';
import 'package:dna/pages/chat/story_time_prompt.dart';
import 'package:flutter_test/flutter_test.dart';

Conversation _conversation() => Conversation(
      id: 'c1',
      taId: 'ta-1',
      worldId: null,
      note: '',
      messages: <ConversationMessage>[],
      backgroundMode: 'none',
      summaries: <ConversationSummary>[],
      archived: false,
      isGroup: false,
      groupName: '',
      groupPrompt: '',
      memberTaIds: <String>['ta-1'],
      activeTaId: 'ta-1',
    );

void main() {
  group('剧情时间 · 会话字段', () {
    test('默认关闭：storyTime 与 storyTimeEnabled 都是 null', () {
      final Conversation c = _conversation();
      expect(c.storyTime, isNull);
      expect(c.storyTimeEnabled, isNull);
    });

    test('copyWith 可写 storyTime，toJson / fromJson 往返一致', () {
      final DateTime t = DateTime(2026, 3, 4, 23, 5);
      final Conversation c = _conversation().copyWith(storyTime: t);
      final Conversation back = Conversation.fromJson(c.toJson());
      expect(back.storyTime, t);
    });

    test('copyWith 可写 / 可清 storyTimeEnabled（null = 跟随设置）', () {
      final Conversation on = _conversation().copyWith(storyTimeEnabled: true);
      expect(on.storyTimeEnabled, isTrue);
      expect(Conversation.fromJson(on.toJson()).storyTimeEnabled, isTrue);

      // 哨兵：显式传 null 才清得掉；不传这个参数要保留原值。
      final Conversation cleared = on.copyWith(storyTimeEnabled: null);
      expect(cleared.storyTimeEnabled, isNull);
      expect(on.copyWith(pinned: true).storyTimeEnabled, isTrue);
    });

    test('没写 storyTimeEnabled 的老数据读回来仍是 null（跟随全局）', () {
      final Map<String, dynamic> json = _conversation().toJson();
      json.remove('storyTimeEnabled');
      expect(Conversation.fromJson(json).storyTimeEnabled, isNull);
    });
  });

  group('剧情时间 · 提示文本', () {
    test('带上日期、星期、时间与时段', () {
      final String text = storyTimePromptText(DateTime(2026, 3, 4, 20, 5));
      expect(text, contains('2026年3月4日'));
      expect(text, contains('周三'));
      expect(text, contains('20:05'));
      expect(text, contains('夜晚'));
    });

    test('深夜 / 清晨的时段各自正确', () {
      expect(storyTimePromptText(DateTime(2026, 1, 1, 2)), contains('深夜'));
      expect(storyTimePromptText(DateTime(2026, 1, 1, 6)), contains('清晨'));
      expect(storyTimePromptText(DateTime(2026, 1, 1, 12)), contains('中午'));
      expect(storyTimePromptText(DateTime(2026, 1, 1, 20)), contains('夜晚'));
    });
  });

  group('剧情时间 · 开关继承（会话覆盖 ?? 全局）', () {
    test('全局默认关闭：没覆盖的会话不生效', () {
      expect(
        storyTimeEffective(conversationOverride: null, globalSetting: false),
        isFalse,
      );
    });

    test('全局打开：没覆盖的新会话继承「开」', () {
      expect(
        storyTimeEffective(conversationOverride: null, globalSetting: true),
        isTrue,
      );
    });

    test('会话级覆盖压过全局', () {
      expect(
        storyTimeEffective(conversationOverride: false, globalSetting: true),
        isFalse,
      );
      expect(
        storyTimeEffective(conversationOverride: true, globalSetting: false),
        isTrue,
      );
    });
  });

  group('剧情时间 · 每轮推进', () {
    test('短句至少 1 分钟，长句封顶 30 分钟', () {
      expect(storyTimeAdvanceMinutes(''), 1);
      expect(storyTimeAdvanceMinutes('嗯'), 1);
      expect(storyTimeAdvanceMinutes('x' * 400), 11);
      expect(storyTimeAdvanceMinutes('x' * 4000), 30);
    });
  });
}

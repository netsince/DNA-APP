import 'package:dna/models/conversation.dart';
import 'package:flutter_test/flutter_test.dart';

/// 思考落库（工单：正文被误判成思考后，气泡空白且离开页面即丢文字）。
///
/// 守三件事：
/// 1. `thought` 能跟着消息一起存/读，老数据没有这个键也不炸；
/// 2. 空思考不写键，别给每条消息都塞一个空字段；
/// 3. 思考**不进请求上下文**——那条由 payload 只读 text 保证，这里锁数据形状。
ConversationMessage _msg({String text = '正文', String thought = ''}) =>
    ConversationMessage(
      id: 'm1',
      role: 'assistant',
      text: text,
      timestamp: 1,
      thought: thought,
    );

void main() {
  group('ConversationMessage.thought', () {
    test('默认是空串（老构造点不用改）', () {
      expect(_msg().thought, '');
    });

    test('copyWith 能写进去，也能保持不变', () {
      final ConversationMessage m = _msg();
      expect(m.copyWith(thought: '想过了').thought, '想过了');
      expect(m.copyWith(thought: '想过了').copyWith(text: '新正文').thought, '想过了');
    });

    test('toJson / fromJson 往返一致', () {
      final ConversationMessage back =
          ConversationMessage.fromJson(_msg(thought: '想一想').toJson());
      expect(back.thought, '想一想');
      expect(back.text, '正文');
    });

    test('空思考不写键（不给每条消息塞空字段）', () {
      expect(_msg().toJson().containsKey('thought'), isFalse);
      expect(_msg(thought: '有').toJson()['thought'], '有');
    });

    test('老数据缺 thought 键时回退空串', () {
      final Map<String, dynamic> json = _msg(thought: '想一想').toJson();
      json.remove('thought');
      expect(ConversationMessage.fromJson(json).thought, '');
    });

    test('正文为空、只有思考时也能完整存读（这正是丢文字的那个场景）', () {
      final ConversationMessage m = _msg(text: '', thought: '整段回答在思考里');
      final ConversationMessage back =
          ConversationMessage.fromJson(m.toJson());
      expect(back.text, '');
      expect(back.thought, '整段回答在思考里');
    });

    test('整个会话往返时思考跟着消息走', () {
      final Conversation c = Conversation(
        id: 'c1',
        taId: 'ta',
        worldId: null,
        note: '',
        messages: <ConversationMessage>[_msg(thought: '想一想')],
        backgroundMode: 'none',
        summaries: const <ConversationSummary>[],
        archived: false,
        isGroup: false,
        groupName: '',
        groupPrompt: '',
        memberTaIds: const <String>['ta'],
        activeTaId: 'ta',
      );
      final Conversation back = Conversation.fromJson(c.toJson());
      expect(back.messages.single.thought, '想一想');
    });
  });
}

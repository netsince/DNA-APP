import 'package:flutter_test/flutter_test.dart';

import 'package:dna/pages/chat/chat_models.dart';
import 'package:dna/pages/chat/chat_stream_parser.dart';

/// A2 回归测试:`<think>` 标签被流式分块切成两半时,
/// 不得把半截标签泄漏进可见正文或思考文本。
void main() {
  late Map<String, StreamParseState> states;
  late Map<String, ThoughtEntry> thoughts;
  const String id = 'm1';

  StreamParseState feed(List<String> chunks) {
    StreamParseState state = StreamParseState();
    for (final String chunk in chunks) {
      state = consumeStreamChunk(
        streamStates: states,
        thoughtsByMessageId: thoughts,
        messageId: id,
        chunk: chunk,
      );
    }
    return state;
  }

  setUp(() {
    states = <String, StreamParseState>{};
    thoughts = <String, ThoughtEntry>{};
  });

  group('consumeStreamChunk 基础行为', () {
    test('纯文本直接进入可见正文', () {
      final state = feed(<String>['你好', '呀']);
      expect(state.visible, '你好呀');
      expect(state.thought, '');
    });

    test('完整 think 块在单个 chunk 内', () {
      final state = feed(<String>['<think>内心戏</think>台词']);
      expect(state.visible, '台词');
      expect(state.thought, '内心戏');
    });
  });

  group('A2:标签跨 chunk 撕裂(holdback)', () {
    test('开标签被切断:<thi | nk>', () {
      // 标签必须贴在开头才算思考块（见「思考标签的位置判据」），
      // 这里只测「被切开」这件事本身。
      final state = feed(<String>['<thi', 'nk>秘密</think>答案']);
      expect(state.visible, '答案',
          reason: '半截 <thi 不得泄漏进可见正文');
      expect(state.thought, '秘密');
    });

    test('闭标签被切断:</thi | nk>', () {
      final state = feed(<String>['<think>abc</thi', 'nk>done']);
      expect(state.visible, 'done', reason: '闭标签之后的内容属于可见正文');
      expect(state.thought, 'abc');
      expect(state.buffer.isEmpty || !state.buffer.contains('</thi'), true);
    });

    test('buffer 恰好等于半个开标签时保持滞留', () {
      final state = feed(<String>['<thi']);
      expect(state.visible, '');
      expect(state.buffer, '<thi');
      // 补上剩余部分后正常解析
      final done = feed(<String>['nk>内容</think>可见']);
      expect(done.visible, '可见');
      expect(done.thought, '内容');
    });

    test('大小写混合的撕裂标签同样处理(findTag 口径为大小写不敏感)', () {
      final state = feed(<String>['<THIN', 'K>inner</THINK>out']);
      expect(state.visible, 'out');
      expect(state.thought, 'inner');
    });

    test('以半个标签结尾的流:finalize 把尾巴按字面文本归还', () {
      feed(<String>['回答正文<thi']);
      final String visible = finalizeStreamState(
        streamStates: states,
        thoughtsByMessageId: thoughts,
        messageId: id,
      );
      expect(visible, '回答正文<thi',
          reason: '流已结束,滞留的半截标签就是字面文本,不能丢');
    });

    test('思考未闭合时结束:finalize 归入 thought', () {
      feed(<String>['<think>被截断的思考']);
      final String visible = finalizeStreamState(
        streamStates: states,
        thoughtsByMessageId: thoughts,
        messageId: id,
      );
      expect(visible, '');
      expect(thoughts[id]!.text, '被截断的思考');
    });
  });

  group('stripThoughtTags(完整文本路径)', () {
    test('剥除成对标签', () {
      expect(stripThoughtTags('<think>a</think>b<thought>c</thought>d'), 'bd');
    });

    test('正文中间提到的标签原样保留(不再吞后文)', () {
      // 判据是「第一个开标签是否贴着开头」。贴在开头的才算思考块；
      // 出现在句子中间的只能是正文里写出来的标签字面量。
      expect(stripThoughtTags('ok<think>hidden'), 'ok<think>hidden');
    });

    test('贴着开头的未闭合标签仍然整段丢弃(历史行为保持)', () {
      expect(stripThoughtTags('<think>hidden'), '');
    });

    test('只有开头空白时仍按思考块处理', () {
      expect(stripThoughtTags('\n\n<think>a</think>正文'), '\n\n正文');
    });
  });

  group('思考标签的位置判据', () {
    test('正文提到 <analysis> 不再吞掉后文', () {
      final state = feed(<String>['我会用<analysis>标签来组织段落。']);
      expect(state.visible, '我会用<analysis>标签来组织段落。');
      expect(state.thought, '');
    });

    test('分块把标签切在半句之后，同样不误判', () {
      // 第一个 chunk 只有正文，第二个 chunk 才出现标签 —— 这正是旧逻辑
      // 会误吞的场景：正文已经开始了，标签就不可能是思考块的开始。
      final state = feed(<String>['我会用', '<analysis>标签组织']);
      expect(state.visible, '我会用<analysis>标签组织');
      expect(state.thought, '');
    });

    test('一旦判定不是思考块，后续标签也全部当正文', () {
      final state = feed(<String>['正文<thought>', '后面的字']);
      expect(state.visible, '正文<thought>后面的字');
      expect(state.thought, '');
    });

    test('贴着开头的 <thought> 仍然是思考块', () {
      final state = feed(<String>['<thought>想', '一想</thought>你好']);
      expect(state.visible, '你好');
      expect(state.thought, '想一想');
    });

    test('多段思考：第一个块在开头，后续块照旧解析', () {
      final state = feed(<String>[
        '<thought>一</thought>正文',
        '<thought>二</thought>尾',
      ]);
      expect(state.visible, '正文尾');
      expect(state.thought, '一二');
    });
  });

  group('<thinking> 长标签(早先漏认，整对泄漏进正文)', () {
    test('闭合的 <thinking> 被识别为思考块', () {
      final state = feed(<String>['<thinking>想一想。</thinking>你好']);
      expect(state.visible, '你好');
      expect(state.thought, '想一想。');
    });

    test('被切开的 <thinking> 不漏标签字符', () {
      final state = feed(<String>['<thin', 'king>想一', '想。</thinking>你好']);
      expect(state.visible, '你好');
      expect(state.thought, '想一想。');
    });

    test('stripThoughtTags 同样认 <thinking>', () {
      expect(stripThoughtTags('<thinking>a</thinking>正文'), '正文');
    });
  });
}

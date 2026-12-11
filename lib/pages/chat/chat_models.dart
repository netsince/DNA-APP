import '../../models/conversation.dart';

class MessageSlice {
  const MessageSlice({required this.messages, required this.includeSummary});

  final List<ConversationMessage> messages;
  final bool includeSummary;
}

class PendingSummary {
  const PendingSummary({
    required this.taskId,
    required this.anchorMessageId,
    required this.sourceText,
    required this.promptMessageId,
  });

  final int taskId;
  final String anchorMessageId;
  final String sourceText;
  final String promptMessageId;
}

class TokenCacheEntry {
  const TokenCacheEntry({required this.text, required this.count});

  final String text;
  final int count;
}

class ThoughtEntry {
  const ThoughtEntry({required this.text});

  final String text;
}

class StreamParseState {
  String buffer = '';
  String visible = '';
  String thought = '';
  bool inThought = false;

  /// 第一个思考块是否已经判定过。
  ///
  /// 只有**第一个**块要求贴着流开头（见 `consumeStreamChunk`）；之后出现的
  /// 开标签仍按原样处理，这样「思考→正文→思考→正文」的多段输出不会被拆坏。
  bool firstBlockResolved = false;

  /// 是否已经有字进过正文。
  ///
  /// 用来判「标签是不是贴在开头」：一旦有过正文，后面再出现的 `<analysis>`
  /// 只能是作者写在文章里的字面量，不是真的思考块（见 [_openIsAtStreamStart]）。
  bool bodyStarted = false;

  /// 一旦判定「这条消息不是在用标签写思考」，后续标签全部当普通文字。
  ///
  /// 不能只在当场放过那一个标签：`我会用<analysis>组织`之后又出现一个
  /// `<thought>` 的话，按老逻辑仍然会吞掉后文。
  bool tagModeDisabled = false;
}

class TagMatch {
  const TagMatch({required this.index, required this.tag});

  final int index;
  final String tag;
}

class ChatSnapshot {
  const ChatSnapshot({
    required this.id,
    required this.name,
    required this.timestamp,
    required this.data,
  });

  final String id;
  final String name;
  final int timestamp;
  final Map<String, dynamic> data;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'timestamp': timestamp,
      'data': data,
    };
  }

  static ChatSnapshot fromJson(Map<String, dynamic> json) {
    return ChatSnapshot(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      timestamp: (json['timestamp'] as int?) ?? 0,
      data: (json['data'] as Map?)?.map((Object? k, Object? v) => MapEntry('$k', v)) ??
          <String, dynamic>{},
    );
  }
}

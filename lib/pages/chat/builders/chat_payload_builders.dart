part of '../../chat_page.dart';

mixin ChatPayloadBuilders on ChatStateMixin {
  // ignore: unused_element
  String _buildSystemPrompt() {
    final String base = ChatSystemPrompt.build(
      ta: _ta,
      world: _world,
      groupPrompt: _conversation.groupPrompt,
      strategy: widget.controller.settings.promptStrategy,
      identity: widget.controller.getIdentityById(_conversation.identityId),
      groupMembers: _isGroup ? _memberTas : null,
    );
    return _withStoryTime(_withPins(base));
  }

  /// 把「记忆钉」拼到系统提示末尾：这些事实必须每轮都在场，
  /// 不依赖摘要压缩（摘要会丢细节，钉子不会）。
  /// 把「剧情内时间」写进系统提示：角色据此知道现在是白天/深夜、星期几，
  /// 不用用户每次手动交代。
  String _withStoryTime(String base) {
    final DateTime t = _conversation.storyTime ?? DateTime.now();
    const List<String> weekdays = <String>[
      '周一', '周二', '周三', '周四', '周五', '周六', '周日',
    ];
    final String weekday = weekdays[(t.weekday - 1).clamp(0, 6)];
    final String period = switch (t.hour) {
      >= 5 && < 8 => '清晨',
      >= 8 && < 11 => '上午',
      >= 11 && < 13 => '中午',
      >= 13 && < 17 => '下午',
      >= 17 && < 19 => '傍晚',
      >= 19 && < 23 => '夜晚',
      _ => '深夜',
    };
    String two(int v) => v.toString().padLeft(2, '0');
    return '$base\n【当前剧情时间】${t.year}年${t.month}月${t.day}日 $weekday '
        '${two(t.hour)}:${two(t.minute)}（$period）。'
        '你的反应要与这个时间点相符（比如深夜更安静、清晨刚醒）；'
        '不要主动复述时间戳，除非剧情需要。';
  }

  String _withPins(String base) {
    final List<String> pins = _conversation.pins
        .map((String p) => p.trim())
        .where((String p) => p.isNotEmpty)
        .toList();
    if (pins.isEmpty) return base;
    final StringBuffer out = StringBuffer(base);
    out.writeln();
    out.writeln('【记忆钉（必须始终遵守/记得的事实）】');
    for (int i = 0; i < pins.length; i++) {
      out.writeln('${i + 1}. ${pins[i]}');
    }
    out.writeln('以上设定与后续对话冲突时，以记忆钉为准。');
    return out.toString();
  }

  // ignore: unused_element
  int _totalTurnCount() {
    int count = 0;
    for (final ConversationMessage message in _conversation.messages) {
      if (message.kind == 'message' && message.role == 'user') {
        count++;
      }
    }
    return count;
  }

  // ignore: unused_element
  String? _lastChatMessageId() {
    for (int i = _conversation.messages.length - 1; i >= 0; i--) {
      final ConversationMessage message = _conversation.messages[i];
      if (message.kind == 'message') {
        return message.id;
      }
    }
    return null;
  }

  // ignore: unused_element
  ConversationSummary? _summaryById(String? id) {
    if (id == null || id.isEmpty) {
      return null;
    }
    for (final ConversationSummary summary in _conversation.summaries) {
      if (summary.id == id) {
        return summary;
      }
    }
    return null;
  }

  // ignore: unused_element
  bool _hasSummaryPrompt() {
    return _conversation.messages.any((ConversationMessage m) => m.kind == 'summary_prompt');
  }

  // ignore: unused_element
  List<ConversationMessage> _recentTurnSlice(int turnCount) {
    if (turnCount <= 0) {
      return <ConversationMessage>[];
    }
    int userTurns = 0;
    int startIndex = 0;
    for (int i = _conversation.messages.length - 1; i >= 0; i--) {
      final ConversationMessage message = _conversation.messages[i];
      if (message.kind != 'message') {
        continue;
      }
      if (message.role == 'user') {
        userTurns++;
        if (userTurns == turnCount) {
          startIndex = i;
          break;
        }
      }
    }
    return _conversation.messages
        .sublist(startIndex)
        .where((ConversationMessage m) => m.kind == 'message')
        .toList();
  }

  String _buildPersonaWorldContext() {
    final TA? ta = _ta;
    final World? world = _world;
    final UserIdentity? identity =
        widget.controller.getIdentityById(_conversation.identityId);
    final StringBuffer buffer = StringBuffer();
    // 用户身份人设优先放入（灵感/总结生成的是用户视角内容，需要用户人设锚定）。
    if (identity != null) {
      if (identity.persona.trim().isNotEmpty) {
        buffer.writeln('用户人设：${identity.persona.trim()}');
      }
      if (identity.intro.trim().isNotEmpty) {
        buffer.writeln('用户介绍：${identity.intro.trim()}');
      }
    }
    if (ta != null) {
      if (ta.persona.trim().isNotEmpty) {
        buffer.writeln('人设：${ta.persona.trim()}');
      }
      if (ta.intro.trim().isNotEmpty) {
        buffer.writeln('介绍：${ta.intro.trim()}');
      }
    }
    if (world != null) {
      if (world.summary.trim().isNotEmpty) {
        buffer.writeln('世界背景：${world.summary.trim()}');
      } else if (world.description.trim().isNotEmpty) {
        buffer.writeln('世界背景：${world.description.trim()}');
      }
      if (world.forbiddenWords.isNotEmpty) {
        buffer.writeln(
          '禁止输出词语：${world.forbiddenWords.join('、')}。即使历史对话或群设定中出现，也必须避免输出，可改写替换。',
        );
      }
    }
    return buffer.toString().trim();
  }

  List<ConversationMessage> _latestMessages(int maxCount) {
    if (maxCount <= 0) {
      return <ConversationMessage>[];
    }
    final List<ConversationMessage> messages = _conversation.messages
        .where((ConversationMessage m) => m.kind == 'message')
        .toList();
    if (messages.length <= maxCount) {
      return messages;
    }
    return messages.sublist(messages.length - maxCount);
  }

  // ignore: unused_element
  List<Map<String, String>> _buildInspirationPayload(String topic) {
    final String context = _buildPersonaWorldContext();
    final ConversationSummary? summary = ChatMessageSlice.latestSummary(_conversation);
    final bool includeSummary = widget.controller.settings.inspirationIncludeSummary &&
        summary != null &&
        summary.text.trim().isNotEmpty;
    final List<ConversationMessage> recent = _latestMessages(40);
    final List<String> recentUser = <String>[];
    final List<String> recentAssistant = <String>[];
    for (int i = recent.length - 1; i >= 0; i--) {
      final ConversationMessage m = recent[i];
      if (m.kind != 'message') {
        continue;
      }
    final String cleaned = stripThoughtTags(m.text).trim();
      if (cleaned.isEmpty) {
        continue;
      }
      if (m.role == 'user') {
        if (recentUser.length < 8) {
          recentUser.add(cleaned);
        }
      } else if (m.role == 'assistant') {
        if (recentAssistant.length < 4) {
          recentAssistant.add(cleaned);
        }
      }
      if (recentUser.length >= 8 && recentAssistant.length >= 4) {
        break;
      }
    }
    final List<String> recentUserOrdered = recentUser.reversed.toList();
    final List<String> recentAssistantOrdered = recentAssistant.reversed.toList();
    final List<Map<String, String>> payload = <Map<String, String>>[
      <String, String>{
        'role': 'system',
        'content': '你是灵感生成助手。你生成的是"用户要说的话"的灵感草稿，不是TA台词。必须使用用户视角、用户语气。不得模仿TA口吻，不得替TA发言。TA与世界背景仅用于理解背景。只输出一句话的灵感建议，不要编号，不要解释。\n\n身份锚定规则（最高优先级，违反即失败）：\n- 你生成的文字 = 用户即将发送的消息 = 用户对TA说的话\n- 必须用第一人称"我"指代用户，用第二人称"你"指代TA\n- 绝对不能以TA的身份说话，不能用TA的口吻、语气或措辞\n- 如果发现生成内容像TA在说话，立即停止并重新生成',
      },
      if (context.isNotEmpty)
        <String, String>{
          'role': 'system',
          'content': '背景设定（仅供理解背景，不得模仿语气）：\n$context',
        },
      if (includeSummary)
        <String, String>{
          'role': 'system',
          'content': '最近摘要：\n${summary.text.trim()}',
        },
      if (recentUserOrdered.isNotEmpty)
        <String, String>{
          'role': 'system',
          'content': '用户最近发言（只用于内容衔接，保持用户视角与语气）：\n${recentUserOrdered.map((String s) => '- $s').join('\n')}',
        },
      if (recentAssistantOrdered.isNotEmpty)
        <String, String>{
          'role': 'system',
          'content': 'TA最近发言（仅供背景，不得模仿语气或措辞）：\n${recentAssistantOrdered.map((String s) => '- $s').join('\n')}',
        },
    ];
    final String safeTopic = topic.trim().isEmpty ? '继续对话' : topic.trim();
    payload.add(<String, String>{'role': 'user', 'content': '用户灵感：$safeTopic'});
    return payload;
  }

}

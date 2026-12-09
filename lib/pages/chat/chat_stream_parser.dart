import 'chat_models.dart';

/// 会被当成「内心独白/思考」的开标签。
///
/// 只认这几个：模型自带的格式五花八门，但真的按标签写思考的，基本不出这几家
/// （` thinking` 是 DeepSeek-R1 / Qwen3 的原生格式；`<thinking>` 是不少上游和
/// 中转服务的写法，早先漏了它，整对标签会原样漏进正文）。
const List<String> kThoughtOpenTags = <String>[
  '<think>',
  '<thinking>',
  '<analysis>',
  '<thought>',
];

const List<String> kThoughtCloseTags = <String>[
  '</think>',
  '</thinking>',
  '</analysis>',
  '</thought>',
];

/// 开标签是否贴在流的开头（前面只允许空白）。
///
/// **这是「正文里提到标签」的判据。** 老逻辑在整条消息里搜开标签，于是
/// `我会用<analysis>来组织段落` 这种正文会把后面全部吞进思考；而模型真的要
/// 写思考时，标签一定在开头——它不可能先写正文再回头补一个思考块。
bool _openIsAtStreamStart(String buffer, TagMatch open) =>
    buffer.substring(0, open.index).trim().isEmpty;

TagMatch? findTag(String buffer, List<String> tags) {
  final String lower = buffer.toLowerCase();
  int bestIndex = -1;
  String? bestTag;
  for (final String tag in tags) {
    final int idx = lower.indexOf(tag);
    if (idx == -1) {
      continue;
    }
    if (bestIndex == -1 || idx < bestIndex) {
      bestIndex = idx;
      bestTag = tag;
    }
  }
  if (bestIndex == -1 || bestTag == null) {
    return null;
  }
  return TagMatch(index: bestIndex, tag: bestTag);
}

/// 返回 [buffer] 的最长后缀,该后缀是 [tags] 中某个标签的**真前缀**
/// (大小写不敏感,与 [findTag] 的匹配口径一致)。
///
/// 流式分块可能恰好把标签切成两半(如 `<thi` | `nk>`):
/// 若把整个 buffer 直接冲进正文,半个标签会泄漏给用户且永远无法回收。
/// 因此无完整标签命中时,必须把这个"可能是半个标签"的尾巴扣在 buffer 里,
/// 等下一个 chunk 拼上来再判定。
String _longestPartialTagTail(String buffer, List<String> tags) {
  final String lower = buffer.toLowerCase();
  int longest = 0;
  for (final String tag in tags) {
    // 尾部长度上限:不超过 buffer 长度,也不等于标签全长(等长即 findTag 已命中)。
    final int maxLen =
        tag.length - 1 < buffer.length ? tag.length - 1 : buffer.length;
    for (int len = maxLen; len > longest; len--) {
      final bool isPrefix =
          tag.startsWith(lower.substring(lower.length - len));
      if (isPrefix) {
        longest = len;
        break;
      }
    }
  }
  return longest == 0 ? '' : buffer.substring(buffer.length - longest);
}

StreamParseState consumeStreamChunk({
  required Map<String, StreamParseState> streamStates,
  required Map<String, ThoughtEntry> thoughtsByMessageId,
  required String messageId,
  required String chunk,
}) {
  final StreamParseState state =
      streamStates.putIfAbsent(messageId, () => StreamParseState());
  state.buffer += chunk;
  const List<String> openTags = kThoughtOpenTags;
  const List<String> closeTags = kThoughtCloseTags;
  while (state.buffer.isNotEmpty) {
    // 已判定「这条消息不是在用标签写思考」:剩下的全是正文,不再扫描标签。
    if (state.tagModeDisabled) {
      state.visible += state.buffer;
      state.bodyStarted = true;
      state.buffer = '';
      break;
    }
    if (!state.inThought) {
      final TagMatch? open = findTag(state.buffer, openTags);
      if (open == null) {
        // 无完整开标签:扣住可能是半个开标签的尾巴,只输出安全前缀。
        final String tail = _longestPartialTagTail(state.buffer, openTags);
        if (tail.length == state.buffer.length) {
          break; // 整个 buffer 都可能是半个标签,等待后续 chunk。
        }
        final String safe =
            state.buffer.substring(0, state.buffer.length - tail.length);
        if (safe.isNotEmpty) {
          state.visible += safe;
          state.bodyStarted = true;
        }
        state.buffer = tail;
        break;
      }
      // 第一个块必须贴着流开头;否则这段是正文里提到的标签字面量。
      if (!state.firstBlockResolved &&
          (state.bodyStarted || !_openIsAtStreamStart(state.buffer, open))) {
        state.tagModeDisabled = true;
        state.visible += state.buffer;
        state.bodyStarted = true;
        state.buffer = '';
        break;
      }
      state.firstBlockResolved = true;
      if (open.index > 0) {
        final String prefix = state.buffer.substring(0, open.index);
        // 开头的空白没有意义,别让气泡顶上莫名多出几个空行。
        if (state.bodyStarted || prefix.trim().isNotEmpty) {
          state.visible += prefix;
          state.bodyStarted = true;
        }
      }
      state.buffer = state.buffer.substring(open.index + open.tag.length);
      state.inThought = true;
    } else {
      final TagMatch? close = findTag(state.buffer, closeTags);
      if (close == null) {
        // 无完整闭标签:同样扣住半个闭标签的尾巴,避免 `</thin` 泄进思考文本。
        final String tail = _longestPartialTagTail(state.buffer, closeTags);
        if (tail.length == state.buffer.length) {
          break;
        }
        state.thought +=
            state.buffer.substring(0, state.buffer.length - tail.length);
        state.buffer = tail;
        break;
      }
      if (close.index > 0) {
        state.thought += state.buffer.substring(0, close.index);
      }
      state.buffer = state.buffer.substring(close.index + close.tag.length);
      state.inThought = false;
    }
  }
  thoughtsByMessageId[messageId] = ThoughtEntry(text: state.thought.trim());
  return state;
}

/// 流结束后调用:把仍滞留在 buffer 里的尾巴按当前状态落位。
///
/// holdback 机制会让半截标签滞留在 buffer 里等待下一 chunk;
/// 若流已结束,不会再有后续数据,这些字节就是字面文本,必须归还:
/// - 不在思考中 → 归还到可见正文;
/// - 思考未闭合 → 归还到思考内容(与旧行为一致:未闭合的思考整体归入 thought)。
///
/// 返回最终可见文本,并同步更新 [thoughtsByMessageId]。
String finalizeStreamState({
  required Map<String, StreamParseState> streamStates,
  required Map<String, ThoughtEntry> thoughtsByMessageId,
  required String messageId,
}) {
  final StreamParseState? state = streamStates[messageId];
  if (state == null) {
    return '';
  }
  if (state.buffer.isNotEmpty) {
    if (state.inThought) {
      state.thought += state.buffer;
    } else {
      state.visible += state.buffer;
    }
    state.buffer = '';
  }
  thoughtsByMessageId[messageId] = ThoughtEntry(text: state.thought.trim());
  return state.visible;
}

String stripThoughtTags(String text) {
  if (text.isEmpty) {
    return text;
  }
  const List<String> openTags = kThoughtOpenTags;
  const List<String> closeTags = kThoughtCloseTags;
  String buffer = text;
  bool inThought = false;
  bool firstResolved = false;
  bool bodyStarted = false;
  final StringBuffer out = StringBuffer();
  while (buffer.isNotEmpty) {
    if (!inThought) {
      final TagMatch? open = findTag(buffer, openTags);
      if (open == null) {
        out.write(buffer);
        break;
      }
      // 与流式解析同一套判据：第一个开标签必须贴着开头，否则这段只是正文在
      // 谈论标签（`我会用<analysis>分段落`）。不这么做的话，发给模型的上文
      // 会被这一段截断——比显示错更难查。
      if (!firstResolved &&
          (bodyStarted || !_openIsAtStreamStart(buffer, open))) {
        return text;
      }
      firstResolved = true;
      if (open.index > 0) {
        out.write(buffer.substring(0, open.index));
        bodyStarted = true;
      }
      buffer = buffer.substring(open.index + open.tag.length);
      inThought = true;
    } else {
      final TagMatch? close = findTag(buffer, closeTags);
      if (close == null) {
        break;
      }
      // 思考内容整体丢弃——历史实现在这里误用 out.write 把内容回吐进正文,
      // 导致发送给模型的上下文混入思考文本。
      buffer = buffer.substring(close.index + close.tag.length);
      inThought = false;
    }
  }
  return out.toString();
}

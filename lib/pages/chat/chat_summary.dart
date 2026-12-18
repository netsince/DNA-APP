part of '../chat_page.dart';

mixin ChatSummaryHelpers on ChatStateMixin {
  bool _hasSummaryPrompt();
  int _totalTurnCount();
  String? _lastChatMessageId();
  List<ConversationMessage> _recentTurnSlice(int turnCount);
  String _buildPersonaWorldContext();
  void _insertMessageAfter(String anchorId, ConversationMessage message);
  void _removeMessageById(String messageId);

  /// 说话人角色名（群聊里用来区分每个成员；由 chat_actions_send 提供实现）。
  String? _speakerNameFor(String? taId);

  /// 摘要文本里逐条标注真实说话人：人类 = 「用户」，AI = 各自的角色名。
  ///
  /// 以前这里一律写「助手」—— 等于把所有 AI 成员糊成同一个人，而模型被教过的约定是
  /// 「assistant = 我自己」，于是摘要里的「助手：」会被读成它自己的台词，别人的话和
  /// 它自己的话互相张冠李戴。群聊尤其明显（见 ChatMessageBuilder.historyEntryFor）。
  String _summaryTranscript(List<ConversationMessage> messages) {
    return ChatMessageBuilder.buildSummaryTranscript(
      messages,
      fallbackAssistantName: _ta?.name,
      speakerNameResolver: _speakerNameFor,
    );
  }

  // ignore: unused_element
  Future<void> _maybePromptSummary() async {
    if (!widget.controller.settings.autoSummaryPrompt) {
      return;
    }
    if (_summaryInProgress || _hasSummaryPrompt()) {
      return;
    }
    final int turnThreshold = widget.controller.settings.summaryTurnInterval;
    final int wordThreshold = widget.controller.settings.summaryWordThreshold;
    final int totalTurns = _totalTurnCount();
    // 触发一：按消息轮数（距上次触发满 turnThreshold 轮）。
    final bool turnTriggered =
        turnThreshold > 0 && totalTurns > 0 && totalTurns % turnThreshold == 0;
    // 触发二：按词数（距上次摘要后新增内容字符数 >= wordThreshold）。
    bool wordTriggered = false;
    if (wordThreshold > 0) {
      final int summaryEnd = ChatMessageSlice.summaryEndIndex(_conversation);
      int totalChars = 0;
      final List<ConversationMessage> msgs = _conversation.messages;
      for (int i = summaryEnd + 1; i < msgs.length; i++) {
        final ConversationMessage m = msgs[i];
        if (m.kind != 'message') {
          continue;
        }
        totalChars += m.text.length;
      }
      wordTriggered = totalChars >= wordThreshold;
    }
    if (!turnTriggered && !wordTriggered) {
      return;
    }
    final String? anchorId = _lastChatMessageId();
    if (anchorId == null) {
      return;
    }
    final ConversationMessage prompt = ConversationMessage(
      id: newId(),
      role: 'system',
      text: '对话已达到摘要阈值，是否生成摘要？',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      kind: 'summary_prompt',
      anchorMessageId: anchorId,
    );
    _insertMessageAfter(anchorId, prompt);
    await widget.controller.upsertConversation(_conversation);
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  Future<void> _forceSummaryPrompt() async {
    if (_summaryInProgress) {
      return;
    }
    if (_hasSummaryPrompt()) {
      return;
    }
    final String? anchorId = _lastChatMessageId();
    if (anchorId == null) {
      return;
    }
    final ConversationMessage prompt = ConversationMessage(
      id: newId(),
      role: 'system',
      text: '已请求摘要，是否现在生成？',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      kind: 'summary_prompt',
      anchorMessageId: anchorId,
    );
    _insertMessageAfter(anchorId, prompt);
    await widget.controller.upsertConversation(_conversation);
    if (!mounted) {
      return;
    }
    setState(() {});
    await _startSummaryFromPrompt(prompt);
  }

  Future<void> _summarizeRecentRange() async {
    if (_rangeSummaryInProgress) {
      return;
    }
    if (!ensureApiReady(context: context, controller: widget.controller)) {
      return;
    }
    final String? value = await showTextInputDialog(
      context: context,
      title: '范围总结',
      hintText: '用户轮数，例如 20',
      initialValue: '20',
      confirmText: '总结',
      keyboardType: TextInputType.number,
    );
    if (!mounted) {
      return;
    }
    if (value == null) {
      return;
    }
    final int? turnCount = int.tryParse(value);
    if (turnCount == null) {
      return;
    }
    final int normalized = turnCount.clamp(1, 200);
    final List<ConversationMessage> slice = _recentTurnSlice(normalized);
    if (slice.isEmpty) {
      showSnack(context, '没有可总结的内容。');
      return;
    }
    final String convo = _summaryTranscript(slice);
    final String personaContext = _buildPersonaWorldContext();
    final World? world = _world;
    final List<Map<String, String>> payload = <Map<String, String>>[
      <String, String>{
        'role': 'system',
        'content':
            '你是对话范围总结助手。请用第三人称客观要点总结最近对话（人类称「用户」，AI 称其角色名），保留关键设定与事实，不要编造，不要使用「我」「你」。',
      },
      if (personaContext.isNotEmpty)
        <String, String>{
          'role': 'system',
          'content': '上下文：\n$personaContext',
        },
      if (world != null && world.forbiddenWords.isNotEmpty)
        <String, String>{
          'role': 'system',
          'content':
              '禁止输出词语：${world.forbiddenWords.join('、')}。即使历史对话或群设定中出现，也必须避免输出，可改写替换。',
        },
      <String, String>{
        'role': 'user',
        'content': '请总结最近 $normalized 轮用户对话：\n${convo.toString()}',
      },
    ];
    setState(() => _rangeSummaryInProgress = true);
    final ChatCompletionResult result =
        await widget.controller.llmProvider.createChatCompletion(
      widget.controller.buildLlmRequest(messages: payload),
    );
    if (!mounted) {
      return;
    }
    setState(() => _rangeSummaryInProgress = false);
    if (!result.success || result.content == null) {
      showSnack(context, result.errorMessage ?? '总结失败。');
      return;
    }
    await showInfoDialog(
      context: context,
      title: '范围总结结果',
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: FitText(result.content!.trim()),
        ),
      ),
    );
  }

  Future<void> _startSummaryFromPrompt(ConversationMessage prompt) async {
    if (_summaryInProgress) {
      return;
    }
    if (!ensureApiReady(context: context, controller: widget.controller)) {
      return;
    }
    final String? anchorId = prompt.anchorMessageId ?? _lastChatMessageId();
    if (anchorId == null) {
      return;
    }
    final int summaryEnd = ChatMessageSlice.summaryEndIndex(_conversation);
    final int anchorIndex =
        _conversation.messages.indexWhere((ConversationMessage m) => m.id == anchorId);
    if (anchorIndex == -1 || anchorIndex <= summaryEnd) {
      showSnack(context, '没有可摘要的新内容。');
      return;
    }
    final List<ConversationMessage> sourceMessages = _conversation.messages
        .sublist(summaryEnd + 1, anchorIndex + 1)
        .where((ConversationMessage m) => m.kind == 'message')
        .toList();
    if (sourceMessages.isEmpty) {
      showSnack(context, '没有可摘要的新内容。');
      return;
    }
    final String sourceText = _summaryTranscript(sourceMessages);
    final ConversationSummary? previous = ChatMessageSlice.latestSummary(_conversation);
    final String personaContext = _buildPersonaWorldContext();
    final World? world = _world;
    final List<Map<String, String>> payload = <Map<String, String>>[
      <String, String>{
        'role': 'system',
        'content': previous != null && previous.text.trim().isNotEmpty
            ? ChatSystemPrompt.summaryInstructionExtend
            : ChatSystemPrompt.summaryInstruction,
      },
      if (personaContext.isNotEmpty)
        <String, String>{
          'role': 'system',
          'content': '上下文：\n$personaContext',
        },
      if (world != null && world.forbiddenWords.isNotEmpty)
        <String, String>{
          'role': 'system',
          'content':
              '禁止输出词语：${world.forbiddenWords.join('、')}。即使历史对话或群设定中出现，也必须避免输出，可改写替换。',
        },
      if (previous != null && previous.text.trim().isNotEmpty)
        <String, String>{'role': 'user', 'content': '已有摘要：\n${previous.text.trim()}'},
      <String, String>{'role': 'user', 'content': '新增对话：\n$sourceText'},
    ];

    _summaryInProgress = true;
    final int taskId = ++_summaryTaskId;
    _cancelledSummaryTaskId = null;
    _pendingSummary = PendingSummary(
      taskId: taskId,
      anchorMessageId: anchorId,
      sourceText: sourceText,
      promptMessageId: prompt.id,
    );
    if (mounted) {
      setState(() {});
    }

    final ChatCompletionResult result =
        await widget.controller.llmProvider.createChatCompletion(
      widget.controller.buildLlmRequest(messages: payload),
    );

    if (!mounted || _pendingSummary?.taskId != taskId || _cancelledSummaryTaskId == taskId) {
      return;
    }

    _summaryInProgress = false;
    _pendingSummary = null;

    if (!result.success || result.content == null) {
      if (mounted) {
        setState(() {});
        showSnack(context, result.errorMessage ?? '摘要失败。');
      }
      return;
    }

    final String summaryText = result.content!.trim();
    if (summaryText.isEmpty || summaryText.length >= sourceText.length) {
      if (mounted) {
        setState(() {});
        showSnack(context, '摘要过长，已自动舍弃。');
      }
      return;
    }

    final ConversationSummary summary = ConversationSummary(
      id: newId(),
      text: summaryText,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      endMessageId: anchorId,
    );

    final ConversationMessage summaryBubble = ConversationMessage(
      id: newId(),
      role: 'system',
      text: '摘要已生成 · 长按查看/删除',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      kind: 'summary',
      summaryId: summary.id,
      anchorMessageId: anchorId,
    );

    _conversation = _conversation.copyWith(
      summaries: <ConversationSummary>[..._conversation.summaries, summary],
    );

    _removeMessageById(prompt.id);
    _insertMessageAfter(anchorId, summaryBubble);
    await widget.controller.upsertConversation(_conversation);

    if (!mounted) {
      return;
    }
    setState(() {});
  }

  /// 超出上下文预算时自动压缩：把「本来会被丢掉」的旧消息压成摘要。
  ///
  /// 预算算法在 ChatMessageSlice.sliceForPayload：从最新往最老累积 token，
  /// 装不下的更早消息会被丢掉。这里把丢掉的那段续写成摘要，
  /// 下一轮它就是「已有摘要」的一部分 —— 长对话既省 token 又不丢剧情。
  bool _compactRunning = false;

  // 由 ChatActionsSend 的抽象声明调用（同一 part 库），这里只看得到"未被直接引用"。
  // ignore: unused_element
  Future<void> _afterTurnHousekeeping() async {
    await _maybePromptSummary();
    await _maybeAutoCompactContext();
    await _maybeExtractMemory();
  }

  Future<void> _maybeAutoCompactContext() async {
    if (!widget.controller.settings.autoCompactContext) {
      return;
    }
    if (_summaryInProgress || _compactRunning || !mounted) {
      return;
    }
    final List<ConversationMessage> dropped = _contextDroppedMessages();
    // 只有真的丢了一批才压：零星几条不值一次模型调用。
    if (dropped.length < 8) {
      return;
    }
    await compactContextNow(silent: true);
  }

  bool _memoryExtracting = false;
  int _memoryExtractCursor = 0;

  /// 长期记忆抽取：每攒够 6 条消息跑一次，让模型从最近对话里摘出
  /// 「以后还有用」的用户事实，写进 MemoryService（按角色分开存）。
  // ignore: unused_element
  Future<void> _maybeExtractMemory() async {
    await MemoryService.instance.ensureLoaded();
    if (!MemoryService.instance.enabled || _memoryExtracting || _isGroup) {
      return;
    }
    final TA? ta = _ta;
    if (ta == null) {
      return;
    }
    final int nowCount = _conversation.messages.length;
    if (nowCount - _memoryExtractCursor < 6) {
      return;
    }
    final List<ConversationMessage> recent = _conversation.messages
        .where((ConversationMessage m) => m.kind == 'message')
        .toList();
    if (recent.length < 4) {
      return;
    }
    final int from = recent.length > 24 ? recent.length - 24 : 0;
    final String transcript = recent
        .sublist(from)
        .map((ConversationMessage m) =>
            '${m.role == 'user' ? '用户' : ta.name}：${m.text}')
        .join('\n');
    _memoryExtracting = true;
    _memoryExtractCursor = nowCount;
    try {
      final List<Map<String, String>> payload = <Map<String, String>>[
        <String, String>{
          'role': 'system',
          'content': '你是记忆整理器。从下面的对话里摘出关于「用户」的、以后还有用的长期事实（偏好、经历、关系、约定、称呼、习惯）。'
              '只输出这类条目，每行一条，以「- 」开头，每条不超过 30 字，最多 5 条。'
              '不要写剧情流水账，不要写一次性的情绪，不要重复已有记忆。没有就只输出「无」。\n\n已有记忆：\n${MemoryService.instance.promptTextFor(ta.id)}',
        },
        <String, String>{'role': 'user', 'content': transcript},
      ];
      final ChatCompletionResult result =
          await widget.controller.llmProvider.createChatCompletion(
        widget.controller.buildLlmRequest(messages: payload),
      );
      if (!result.success || result.content == null) {
        return;
      }
      final List<String> items = result.content!
          .split(RegExp(r'\r?\n'))
          .map((String l) => l.trim())
          .where((String l) =>
              l.startsWith('- ') || l.startsWith('• ') || l.startsWith('· '))
          .map((String l) => l.substring(2).trim())
          .where((String l) => l.isNotEmpty)
          .toList();
      if (items.isNotEmpty) {
        await MemoryService.instance.addMany(ta.id, items);
      }
    } catch (_) {
      // 记忆抽取失败不影响聊天。
    } finally {
      _memoryExtracting = false;
    }
  }


  /// 当前预算下会被丢掉的那段消息（不含摘要锚点之前的、不含非 message 气泡）。
  List<ConversationMessage> _contextDroppedMessages() {
    final ConversationSummary? previous = ChatMessageSlice.latestSummary(_conversation);
    final MessageSlice probe = ChatMessageSlice.sliceForPayload(
      _conversation,
      maxMessages: widget.controller.settings.maxContextMessages,
      maxTokens: widget.controller.settings.maxContextTokens,
      tokenCounter: _tokenCounter,
      tokenModel: widget.controller.settings.selectedModel,
      summaryText: previous?.text,
    );
    final Set<String> keptIds =
        probe.messages.map((ConversationMessage m) => m.id).toSet();
    if (keptIds.isEmpty) {
      return <ConversationMessage>[];
    }
    final int summaryEnd = ChatMessageSlice.summaryEndIndex(_conversation);
    final List<ConversationMessage> out = <ConversationMessage>[];
    for (int i = summaryEnd + 1; i < _conversation.messages.length; i++) {
      final ConversationMessage m = _conversation.messages[i];
      if (m.kind != 'message') {
        continue;
      }
      if (keptIds.contains(m.id)) {
        break;
      }
      out.add(m);
    }
    return out;
  }

  /// 手动「压缩上下文」：边界由预算算出来，不用再选锚点。
  Future<void> compactContextNow({bool silent = false}) async {
    if (_summaryInProgress || _compactRunning) {
      if (!silent) {
        showSnack(context, '正在整理上下文，稍等。');
      }
      return;
    }
    if (!ensureApiReady(context: context, controller: widget.controller)) {
      return;
    }
    final List<ConversationMessage> dropped = _contextDroppedMessages();
    if (dropped.isEmpty) {
      if (!silent) {
        showSnack(context, '上下文还在预算内，不用压缩。');
      }
      return;
    }
    final ConversationSummary? previous = ChatMessageSlice.latestSummary(_conversation);
    final String sourceText = _summaryTranscript(dropped);
    if (sourceText.trim().isEmpty) {
      if (!silent) {
        showSnack(context, '这段没有可压缩的文字内容。');
      }
      return;
    }
    final String personaContext = _buildPersonaWorldContext();
    final World? world = _world;
    final List<Map<String, String>> payload = <Map<String, String>>[
      <String, String>{
        'role': 'system',
        'content': previous != null && previous.text.trim().isNotEmpty
            ? ChatSystemPrompt.summaryInstructionExtend
            : ChatSystemPrompt.summaryInstruction,
      },
      if (personaContext.isNotEmpty)
        <String, String>{'role': 'system', 'content': '上下文：\n$personaContext'},
      if (world != null && world.forbiddenWords.isNotEmpty)
        <String, String>{
          'role': 'system',
          'content':
              '禁止输出词语：${world.forbiddenWords.join('、')}。即使历史对话或群设定中出现，也必须避免输出，可改写替换。',
        },
      if (previous != null && previous.text.trim().isNotEmpty)
        <String, String>{
          'role': 'user',
          'content': '已有摘要：\n${previous.text.trim()}',
        },
      <String, String>{'role': 'user', 'content': '新增对话：\n$sourceText'},
    ];
    _compactRunning = true;
    if (mounted) {
      setState(() {});
    }
    try {
      final ChatCompletionResult result =
          await widget.controller.llmProvider.createChatCompletion(
        widget.controller.buildLlmRequest(messages: payload),
      );
      if (!mounted) {
        return;
      }
      if (!result.success || result.content == null) {
        if (!silent) {
          showSnack(context, result.errorMessage ?? '压缩失败。');
        }
        return;
      }
      final String summaryText = result.content!.trim();
      if (summaryText.isEmpty || summaryText.length >= sourceText.length) {
        if (!silent) {
          showSnack(context, '压缩没变短，已放弃这一轮。');
        }
        return;
      }
      final String anchorId = dropped.last.id;
      final ConversationSummary summary = ConversationSummary(
        id: newId(),
        text: summaryText,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        endMessageId: anchorId,
      );
      _conversation = _conversation.copyWith(
        summaries: <ConversationSummary>[..._conversation.summaries, summary],
      );
      _insertMessageAfter(
        anchorId,
        ConversationMessage(
          id: newId(),
          role: 'system',
          text: '上下文已压缩 ${dropped.length} 条 · 长按查看/删除',
          timestamp: DateTime.now().millisecondsSinceEpoch,
          kind: 'summary',
          summaryId: summary.id,
          anchorMessageId: anchorId,
        ),
      );
      await widget.controller.upsertConversation(_conversation);
      if (!mounted) {
        return;
      }
      setState(() {});
      if (!silent) {
        showSnack(context, '已把 ${dropped.length} 条历史压成摘要');
      }
    } finally {
      _compactRunning = false;
      if (mounted) {
        setState(() {});
      }
    }
  }

  void _cancelSummary() {
    if (!_summaryInProgress || _pendingSummary == null) {
      return;
    }
    _cancelledSummaryTaskId = _pendingSummary!.taskId;
    _summaryInProgress = false;
    _pendingSummary = null;
    setState(() {});
    showSnack(context, '已停止本次摘要。');
  }

  Future<void> _dismissSummaryPrompt(String promptId) async {
    _removeMessageById(promptId);
    await widget.controller.upsertConversation(_conversation);
    if (!mounted) {
      return;
    }
    setState(() {});
  }
}

part of 'chat_surface.dart';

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
        if (m.kindEnum != MessageKind.message) {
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
      kind: MessageKind.summaryPrompt.value,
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
      kind: MessageKind.summaryPrompt.value,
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
    final List<Map<String, dynamic>> payload = <Map<String, String>>[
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
    // 这次「总结结果」是从思考里捞回来的，不是真正的正文：把思考腔的东西当成
    // 摘要会让整段分析跑偏，宁可让用户重来一次。
    if (result.usedReasoning) {
      showSnack(context, '模型只输出了思考，没有正文，请重试。');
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
        .where((ConversationMessage m) => m.kindEnum == MessageKind.message)
        .toList();
    if (sourceMessages.isEmpty) {
      showSnack(context, '没有可摘要的新内容。');
      return;
    }
    final String sourceText = _summaryTranscript(sourceMessages);
    final ConversationSummary? previous = ChatMessageSlice.latestSummary(_conversation);
    final String personaContext = _buildPersonaWorldContext();
    final World? world = _world;
    final List<Map<String, dynamic>> payload = <Map<String, String>>[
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
    // 同范围总结：思考不能当摘要素材。
    if (result.usedReasoning) {
      if (mounted) {
        setState(() {});
        showSnack(context, '模型只输出了思考，没有正文，请重试。');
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
      kind: MessageKind.summary.value,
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

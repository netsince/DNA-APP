part of '../../chat_page.dart';

mixin ChatActionsSend on ChatStateMixin {
  Future<bool> _streamAssistantResponse({
    required List<Map<String, String>> payload,
    required String assistantId,
    required ConversationMessage assistantMessage,
  });
  /// 一轮回复之后的收尾：按间隔提示摘要 + 超预算时自动压缩上下文。
  Future<void> _afterTurnHousekeeping();
  Future<void> _showRetryPicker(int index);

  Future<void> _setActiveTa(String taId) async {
    if (!_isGroup) {
      return;
    }
    if (_activeTaId == taId) {
      return;
    }
    final List<String> members = _memberTaIds.contains(taId)
        ? _memberTaIds
        : <String>[..._memberTaIds, taId];
    _conversation = _conversation.copyWith(
      memberTaIds: members,
      activeTaId: taId,
    );
    await widget.controller.upsertGroupConversation(_conversation);
    if (!mounted) {
      return;
    }
    setState(() {});
    await _loadAccent();
  }

  TA? _taForMessage(ConversationMessage message) {
    final String? taId = message.speakerTaId;
    if (taId != null && taId.isNotEmpty) {
      return widget.controller.getTaById(taId);
    }
    return _ta;
  }

  /// 群聊历史身份标注：根据消息的 speakerTaId 解析说话者名字。
  String? _speakerNameFor(String? taId) {
    if (taId == null || taId.isEmpty) {
      return null;
    }
    return widget.controller.getTaById(taId)?.name;
  }

  /// 当前对话使用的作者注释：仅来自角色卡（TA）绑定。
  /// 全局不再提供作者注释，未设置则不注入。
  String? _effectiveAuthorNote(TA? ta) {
    if (ta != null && ta.authorNote != null && ta.authorNote!.trim().isNotEmpty) {
      return ta.authorNote;
    }
    return null;
  }

  int _effectiveAuthorNoteInterval(TA? ta) {
    if (ta != null && ta.authorNote != null && ta.authorNote!.trim().isNotEmpty) {
      return ta.authorNoteInterval;
    }
    return 0;
  }

  /// Lorebook 跨轮状态：记录词条 sticky / 冷却 / 延迟的剩余轮数。
  final LorebookState _loreState = LorebookState();

  /// 记录上一次溢出告警的时间，避免连续发送时反复弹提示。
  int _lastLoreOverflowNotifyAt = 0;

  /// 收集当前对话文本中命中的世界词条（Lorebook 动态激活）。
  /// 支持高级匹配（正则/全词/大小写/递归）、冷却/延迟、sticky 持续保留，以及预算裁剪。
  List<WorldEntry> _activeLoreEntries(List<ConversationMessage> messages) {
    final World? world = _world;
    if (world == null || world.entries.isEmpty) {
      return <WorldEntry>[];
    }
    final StringBuffer sb = StringBuffer();
    for (final ConversationMessage m in messages) {
      if (m.kind != 'message') {
        continue;
      }
      final String t = stripThoughtTags(m.text).trim();
      if (t.isEmpty) {
        continue;
      }
      sb.write(t);
      sb.write(' ');
    }
    final settings = widget.controller.settings;
    final LoreMatchResult result = WorldLorebook.match(
      world,
      sb.toString(),
      state: _loreState,
      stickyRounds: settings.loreStickyRounds,
      maxEntries: settings.loreMaxEntries,
      maxTokens: settings.loreBudgetTokens,
      tokenCounter: (String desc) => desc.isEmpty
          ? 0
          : _tokenCounter.countTokens(
              model: settings.selectedModel,
              messageId: 'lore-budget',
              text: desc,
            ),
    );
    // 预算溢出告警：最多每 10 秒提示一次，避免刷屏。
    if (result.overflow) {
      final int now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastLoreOverflowNotifyAt > 10000) {
        _lastLoreOverflowNotifyAt = now;
        if (mounted) {
          showSnack(
            context,
            '世界知识超出预算，已自动裁剪部分词条（可在设置中调整条数/token 上限）',
          );
        }
      }
    }
    return result.entries;
  }

  /// 生成当前对话的 Lorebook 尾部 system 文本（空串表示无激活词条）。
  /// 缓存友好：词条作为独立 system 消息追加在历史之后，不污染前缀。
  String _loreTextFor(List<ConversationMessage> messages) {
    // 常驻词条（势力 / 地理 / 时代）不靠关键词，永远排在前面。
    final List<WorldEntry> always = (_world?.entries ?? <WorldEntry>[])
        .where((WorldEntry e) => e.alwaysOn && e.description.trim().isNotEmpty)
        .toList();
    final List<WorldEntry> matched = _activeLoreEntries(messages);
    final List<WorldEntry> entries = <WorldEntry>[
      ...always,
      ...matched.where((WorldEntry e) => !always.any((WorldEntry a) => a.id == e.id)),
    ];
    if (entries.isEmpty) {
      return '';
    }
    return WorldLorebook.format(world: _world, entries: entries);
  }

  /// 处理快速回复：把宏替换成实际值后填充输入框并发送。
  void _handleQuickReply(QuickReply qr) {
    if (_sending) {
      return;
    }
    final UserIdentity? identity =
        widget.controller.getIdentityById(_conversation.identityId);
    // 开启命令宏时展开占位符；关闭时保持原样发送。
    String resolved = qr.message;
    if (widget.controller.settings.enableCommandMacros) {
      resolved = expandCommandMacros(
        resolved,
        charName: _ta?.name ?? '',
        userName: identity?.name ?? '',
      );
    }
    _inputController.text = resolved;
    _inputController.selection =
        TextSelection.collapsed(offset: resolved.length);
    _send();
  }

  Future<void> _send() async {
    String text = _inputController.text.trim();
    if (text.isEmpty || _sending) {
      return;
    }
    // 发送前按「命令宏 + 正则替换」处理用户输入。
    final UserIdentity? identity =
        widget.controller.getIdentityById(_conversation.identityId);
    if (widget.controller.settings.enableCommandMacros) {
      text = expandCommandMacros(
        text,
        charName: _ta?.name ?? '',
        userName: identity?.name ?? '',
      );
    }
    if (widget.controller.settings.enableRegexReplacement) {
      text = applyRegexRules(
        text,
        widget.controller.settings.regexRules,
      ).trim();
    }
    if (text.isEmpty) {
      return;
    }
    final TA? ta = _ta;
    final ConversationMessage userMessage = ConversationMessage(
      id: newId(),
      role: 'user',
      text: text,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );
    _inputController.clear();
    final List<ConversationMessage> updated = <ConversationMessage>[
      ..._conversation.messages,
      userMessage,
    ];
    // 剧情时间：每说一轮，故事里也往前走一点（按字数估算，1~30 分钟）。
    DateTime? advanced = _conversation.storyTime;
    if (advanced != null) {
      final int minutes = (1 + text.length ~/ 40).clamp(1, 30);
      advanced = advanced.add(Duration(minutes: minutes));
    }
    _conversation = _conversation.copyWith(
      messages: updated,
      storyTime: advanced,
    );
    if (_isGroup) {
      await widget.controller.upsertGroupConversation(_conversation);
    } else {
      await widget.controller.upsertConversation(_conversation);
    }
    if (!mounted) {
      return;
    }
    setState(() {});
    _scrollToBottom();
    if (_isGroup) {
      // 群聊：@ 到谁就让谁回；没 @ 到人就维持原样（用户点成员条触发）。
      final List<TA> mentioned = _mentionedTas(text);
      for (final TA target in mentioned) {
        if (!mounted || _sending) {
          break;
        }
        await _triggerTaReply(target);
      }
      return;
    }
    if (ta == null) {
      showSnack(context, 'TA不存在，请重新创建会话。');
      return;
    }
    if (!ensureApiReady(context: context, controller: widget.controller)) {
      return;
    }
    setState(() => _sending = true);
    final String assistantId = newId();
    ConversationMessage assistantMessage = ConversationMessage(
      id: assistantId,
      role: 'assistant',
      text: '',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      speakerTaId: ta.id,
    );
    _conversation = _conversation.copyWith(
      messages: <ConversationMessage>[..._conversation.messages, assistantMessage],
      activeTaId: ta.id,
    );
    await widget.controller.upsertConversation(_conversation);
    if (!mounted) {
      return;
    }
    setState(() {});
    _scrollToBottom();
    final ConversationSummary? latestSummary = ChatMessageSlice.latestSummary(_conversation);
    final MessageSlice slice = ChatMessageSlice.sliceForPayload(
      _conversation,
      maxMessages: widget.controller.settings.maxContextMessages,
      maxTokens: widget.controller.settings.maxContextTokens,
      tokenCounter: _tokenCounter,
      tokenModel: widget.controller.settings.selectedModel,
      summaryText: latestSummary?.text,
    );
    final ConversationSummary? summary = slice.includeSummary ? latestSummary : null;
    final List<Map<String, String>> payload = ChatMessageBuilder.buildMessagesFrom(
      systemPrompt: ChatSystemPrompt.build(
        ta: ta,
        world: _world,
        groupPrompt: _conversation.groupPrompt,
        strategy: widget.controller.settings.promptStrategy,
        identity: widget.controller.getIdentityById(_conversation.identityId),
        groupMembers: _isGroup ? _memberTas : null,
      ),
      messages: slice.messages,
      summaryText: summary?.text,
      summaryPrefix: ChatMessageBuilder.summarySystemPrefix,
      groupPerspective: _isGroup,
      perspectiveTaId: ta.id,
      speakerNameResolver: _speakerNameFor,
      authorNote: _effectiveAuthorNote(ta),
      authorNoteInterval: _effectiveAuthorNoteInterval(ta),
      loreText: _loreTextFor(slice.messages),
      memoryText: MemoryService.instance.promptTextFor(ta.id),
    );
    final bool streamed = await _streamAssistantResponse(
      payload: payload,
      assistantId: assistantId,
      assistantMessage: assistantMessage,
    );
    if (!streamed) {
      return;
    }
    setState(() => _sending = false);
    await _afterTurnHousekeeping();
  }

  // ignore: unused_element
  Future<void> _continueFromContext() async {
    if (_sending) {
      return;
    }
    final int lastAssistantIndex = _conversation.messages.lastIndexWhere(
      (ConversationMessage m) => m.kind == 'message' && m.role == 'assistant',
    );
    // 还没有任何 AI 发言时（比如第一条就是用户发的图），回退到当前角色。
    final TA? ta = lastAssistantIndex == -1
        ? _ta
        : _taForMessage(_conversation.messages[lastAssistantIndex]);
    if (ta == null) {
      return;
    }
    if (!ensureApiReady(context: context, controller: widget.controller)) {
      return;
    }
    setState(() => _sending = true);
    final String assistantId = newId();
    ConversationMessage assistantMessage = ConversationMessage(
      id: assistantId,
      role: 'assistant',
      text: '',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      speakerTaId: ta.id,
    );
    _conversation = _conversation.copyWith(
      messages: <ConversationMessage>[..._conversation.messages, assistantMessage],
      activeTaId: ta.id,
    );
    await widget.controller.upsertConversation(_conversation);
    if (!mounted) {
      return;
    }
    setState(() {});
    _scrollToBottom();
    final ConversationSummary? latestSummary = ChatMessageSlice.latestSummary(_conversation);
    final MessageSlice slice = ChatMessageSlice.sliceForPayload(
      _conversation,
      excludeIds: <String>{assistantId},
      maxMessages: widget.controller.settings.maxContextMessages,
      maxTokens: widget.controller.settings.maxContextTokens,
      tokenCounter: _tokenCounter,
      tokenModel: widget.controller.settings.selectedModel,
      summaryText: latestSummary?.text,
    );
    final List<Map<String, String>> payload = <Map<String, String>>[];
    final String sys = ChatSystemPrompt.build(
      ta: ta,
      world: _world,
      groupPrompt: _conversation.groupPrompt,
      strategy: widget.controller.settings.promptStrategy,
      identity: widget.controller.getIdentityById(_conversation.identityId),
      groupMembers: _isGroup ? _memberTas : null,
    );
    if (sys.isNotEmpty) {
      payload.add(<String, String>{'role': 'system', 'content': sys});
    }
    if (slice.includeSummary &&
        latestSummary != null &&
        latestSummary.text.trim().isNotEmpty) {
      payload.add(<String, String>{
        'role': 'system',
        'content': '对话摘要：\n${latestSummary.text.trim()}',
      });
    }
    // 历史（追加式，保持前缀稳定）。群聊走角色通道映射(v2)。
    for (final ConversationMessage m in slice.messages) {
      if (m.kind != 'message') {
        continue;
      }
      payload.add(ChatMessageBuilder.historyEntryFor(
        message: m,
        groupPerspective: _isGroup,
        perspectiveTaId: ta.id,
        speakerNameResolver: _speakerNameFor,
      ));
    }
    if (_isGroup) {
      ChatMessageBuilder.mergeAdjacentSameRole(payload);
    }
    // 动态尾部：Lorebook 激活词条。
    final Map<String, String>? lore = ChatMessageBuilder.loreSystemMessage(
      _loreTextFor(slice.messages),
    );
    if (lore != null) {
      payload.add(lore);
    }
    final String memory = MemoryService.instance.promptTextFor(ta.id);
    if (memory.isNotEmpty) {
      payload.add(<String, String>{'role': 'system', 'content': memory});
    }
    // 动态尾部：作者注释 Author's Note（固定位置，不深度注入）。
    final String? authorNote = _effectiveAuthorNote(ta);
    if (authorNote != null &&
        authorNote.trim().isNotEmpty &&
        _effectiveAuthorNoteInterval(ta) > 0) {
      payload.add(<String, String>{'role': 'system', 'content': authorNote.trim()});
    }
    payload.add(<String, String>{
      'role': 'system',
      'content': '请继续上一条助手回复，延续语气，不要重复已说内容，不要引入新话题。',
    });
    final bool streamed = await _streamAssistantResponse(
      payload: payload,
      assistantId: assistantId,
      assistantMessage: assistantMessage,
    );
    if (!streamed) {
      return;
    }
    setState(() => _sending = false);
    await _afterTurnHousekeeping();
  }

  // ignore: unused_element
  Future<void> _retryAssistantAt(int index) async {
    if (_sending) {
      return;
    }
    final ConversationMessage target = _conversation.messages[index];
    if (target.role != 'assistant') {
      return;
    }
    if (_taForMessage(target) == null) {
      return;
    }
    if (!ensureApiReady(context: context, controller: widget.controller)) {
      return;
    }
    setState(() => _sending = true);
    final List<String> results = await _generateRetryCandidates(index);
    if (!mounted) {
      return;
    }
    setState(() => _sending = false);
    if (results.isEmpty) {
      _retryDisabled.add(target.id);
      showSnack(context, '重试失败，已暂时禁用。');
      return;
    }
    _retryAlternatives.putIfAbsent(target.id, () => <String>[]);
    _retryAlternatives[target.id]!.addAll(results);
    await _showRetryPicker(index);
  }

  /// 生成一批「重说」候选文本（默认 3 条），不涉及任何 UI。
  /// 供首次重说与弹框内「再试」内联复用。
  Future<List<String>> _generateRetryCandidates(int index) async {
    if (index < 0 || index >= _conversation.messages.length) {
      return <String>[];
    }
    final ConversationMessage target = _conversation.messages[index];
    if (target.role != 'assistant') {
      return <String>[];
    }
    final TA? ta = _taForMessage(target);
    if (ta == null) {
      return <String>[];
    }
    final ConversationSummary? latestSummary = ChatMessageSlice.latestSummary(_conversation);
    final MessageSlice slice = ChatMessageSlice.sliceForPayload(
      _conversation,
      endExclusive: index,
      maxMessages: widget.controller.settings.maxContextMessages,
      maxTokens: widget.controller.settings.maxContextTokens,
      tokenCounter: _tokenCounter,
      tokenModel: widget.controller.settings.selectedModel,
      summaryText: latestSummary?.text,
    );
    final ConversationSummary? summary = slice.includeSummary ? latestSummary : null;
    final List<Map<String, String>> payload = ChatMessageBuilder.buildMessagesFrom(
      systemPrompt: ChatSystemPrompt.build(
        ta: ta,
        world: _world,
        groupPrompt: _conversation.groupPrompt,
        strategy: widget.controller.settings.promptStrategy,
        identity: widget.controller.getIdentityById(_conversation.identityId),
        groupMembers: _isGroup ? _memberTas : null,
      ),
      messages: slice.messages,
      summaryText: summary?.text,
      summaryPrefix: ChatMessageBuilder.summarySystemPrefix,
      groupPerspective: _isGroup,
      perspectiveTaId: ta.id,
      speakerNameResolver: _speakerNameFor,
      authorNote: _effectiveAuthorNote(ta),
      authorNoteInterval: _effectiveAuthorNoteInterval(ta),
      loreText: _loreTextFor(slice.messages),
      memoryText: MemoryService.instance.promptTextFor(ta.id),
    );
    // 群聊输出防线:剥掉模型自带「自己名字：」前缀(全/半角冒号),
    // 避免候选文本入库后与历史前缀叠成「名字：名字：」。
    final List<String> candidates = widget.controller.settings.retrySequential
        ? await _generateRetriesSequential(payload)
        : await _generateRetries(payload);
    return candidates
        .map((String c) => ChatMessageBuilder.stripOwnSpeakerPrefix(c, ta.name))
        .where((String c) => c.trim().isNotEmpty)
        .toList();
  }

  /// 并发生成一批「重说」候选(默认 3 条),不涉及任何 UI。
  /// 请求间加入错峰延迟,降低同时并发触发限流的概率。
  Future<List<String>> _generateRetries(
    List<Map<String, String>> payload,
  ) async {
    try {
      final List<Future<String?>> tasks =
          List<Future<String?>>.generate(3, (int i) async {
        if (i > 0) {
          await Future<void>.delayed(Duration(milliseconds: 300 * i));
        }
        final ChatCompletionResult result =
            await widget.controller.llmProvider.createChatCompletion(
          widget.controller.buildLlmRequest(messages: payload),
        );
        if (!result.success || result.content == null) {
          return null;
        }
        return result.content!;
      });
      final List<String?> settled = await Future.wait(tasks);
      return settled
          .whereType<String>()
          .where((String s) => s.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return <String>[];
    }
  }

  Future<List<String>> _generateRetriesSequential(
    List<Map<String, String>> payload,
  ) async {
    final List<String> results = <String>[];
    for (int i = 0; i < 3; i++) {
      try {
        final ChatCompletionResult result =
            await widget.controller.llmProvider.createChatCompletion(
          widget.controller.buildLlmRequest(messages: payload),
        );
        if (result.success &&
            result.content != null &&
            result.content!.trim().isNotEmpty) {
          results.add(result.content!);
        }
      } catch (_) {
        // Ignore.
      }
    }
    return results;
  }

  /// 群聊里 @ 到的成员（@名字，或 @全部 / @全体 / @所有人）。
  List<TA> _mentionedTas(String text) {
    final List<TA> members = _memberTas;
    if (members.isEmpty || !text.contains('@')) {
      return <TA>[];
    }
    if (text.contains('@全部') ||
        text.contains('@全体') ||
        text.contains('@所有人')) {
      return members;
    }
    final List<TA> hits = <TA>[];
    for (final TA t in members) {
      final String n = t.name.trim();
      if (n.isNotEmpty &&
          text.contains('@$n') &&
          !hits.any((TA x) => x.id == t.id)) {
        hits.add(t);
      }
    }
    return hits;
  }

  Future<void> _triggerTaReply(TA ta) async {
    if (_sending) {
      return;
    }
    if (!ensureApiReady(context: context, controller: widget.controller)) {
      return;
    }
    await _setActiveTa(ta.id);
    setState(() => _sending = true);
    final String assistantId = newId();
    ConversationMessage assistantMessage = ConversationMessage(
      id: assistantId,
      role: 'assistant',
      text: '',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      speakerTaId: ta.id,
    );
    _conversation = _conversation.copyWith(
      messages: <ConversationMessage>[..._conversation.messages, assistantMessage],
      activeTaId: ta.id,
    );
    await widget.controller.upsertGroupConversation(_conversation);
    if (!mounted) {
      return;
    }
    setState(() {});
    _scrollToBottom();
    final ConversationSummary? latestSummary = ChatMessageSlice.latestSummary(_conversation);
    final MessageSlice slice = ChatMessageSlice.sliceForPayload(
      _conversation,
      excludeIds: <String>{assistantId},
      maxMessages: widget.controller.settings.maxContextMessages,
      maxTokens: widget.controller.settings.maxContextTokens,
      tokenCounter: _tokenCounter,
      tokenModel: widget.controller.settings.selectedModel,
      summaryText: latestSummary?.text,
    );
    final ConversationSummary? summary = slice.includeSummary ? latestSummary : null;
    final List<Map<String, String>> payload = ChatMessageBuilder.buildMessagesFrom(
      systemPrompt: ChatSystemPrompt.build(
        ta: ta,
        world: _world,
        groupPrompt: _conversation.groupPrompt,
        strategy: widget.controller.settings.promptStrategy,
        identity: widget.controller.getIdentityById(_conversation.identityId),
        groupMembers: _isGroup ? _memberTas : null,
      ),
      messages: slice.messages,
      summaryText: summary?.text,
      summaryPrefix: ChatMessageBuilder.summarySystemPrefix,
      groupPerspective: _isGroup,
      perspectiveTaId: ta.id,
      speakerNameResolver: _speakerNameFor,
      authorNote: _effectiveAuthorNote(ta),
      authorNoteInterval: _effectiveAuthorNoteInterval(ta),
      loreText: _loreTextFor(slice.messages),
      memoryText: MemoryService.instance.promptTextFor(ta.id),
    );
    final bool streamed = await _streamAssistantResponse(
      payload: payload,
      assistantId: assistantId,
      assistantMessage: assistantMessage,
    );
    if (!streamed) {
      return;
    }
    setState(() => _sending = false);
    await _afterTurnHousekeeping();
  }
}

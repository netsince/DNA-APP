part of '../../chat_page.dart';

/// 媒体与导出动作：发图、引入事件、多版本切换、三种导出。
///
/// 从 `chat_page.dart` 里拆出来的（原先散在 1000~1250 行）：这些动作只依赖
/// [ChatStateMixin] 暴露的会话状态与 controller，放进独立 mixin 后主文件只管
/// 页面骨架与手势。
mixin ChatActionsMedia on ChatStateMixin {
  /// 由 [ChatActionsSend] 提供：接着上文再生成一段。
  Future<void> _continueFromContext();

  /// 左右滑切换多版本：把选中的那版设为当前文本，并落盘。
  Future<void> _cycleVariant(ConversationMessage message, int delta) async {
    if (message.variantCount <= 1) return;
    final ConversationMessage next =
        message.withVariantIndex(message.activeVariant + delta);
    final int index =
        _conversation.messages.indexWhere((ConversationMessage m) => m.id == message.id);
    if (index < 0) return;
    final List<ConversationMessage> updated = <ConversationMessage>[
      ..._conversation.messages.sublist(0, index),
      next,
      ..._conversation.messages.sublist(index + 1),
    ];
    _conversation = _conversation.copyWith(messages: updated);
    await widget.controller.upsertConversation(_conversation);
    if (!mounted) return;
    setState(() {});
  }

  /// 引入事件：插一条旁白式指令，让角色把场景从「两人对坐」推出去。
  ///
  /// 做成一条可见的旁白消息（而不是偷偷改提示词），是因为它属于剧情的一部分：
  /// 用户看得见、能撤回、也能在导出里留下痕迹。
  Future<void> _introduceEvent() async {
    const List<String> pool = <String>[
      '（旁白：外面突然下起雨，雨点打在窗上，声音大到说话都得提高嗓门。）',
      '（旁白：有人敲门，敲得很急，一下比一下重。）',
      '（旁白：停电了，屋子一下子黑下来，只剩手机屏幕的一点光。）',
      '（旁白：楼下传来争吵声，隔着地板也能听清几句。）',
      '（旁白：手机响了，屏幕上是一个不该在这时候出现的人名。）',
      '（旁白：一阵风把窗户吹开，桌上的纸散了一地。）',
      '（旁白：隔壁房间传来东西掉落的闷响，随后是脚步声。）',
      '（旁白：门缝里塞进来一张纸，没人说话，脚步声很快走远。）',
    ];
    final String line = pool[DateTime.now().microsecond % pool.length];
    final ConversationMessage event = ConversationMessage(
      id: newId(),
      role: 'user',
      text: line,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );
    _conversation = _conversation.copyWith(
      messages: <ConversationMessage>[..._conversation.messages, event],
    );
    if (_isGroup) {
      await widget.controller.upsertGroupConversation(_conversation);
    } else {
      await widget.controller.upsertConversation(_conversation);
    }
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    if (!_isGroup) {
      unawaited(_continueFromContext());
    }
  }

  /// 选一张图作为图片消息发出去。
  ///
  /// 说明：模型看不到像素，所以发给它的是「[用户发来一张图片]」这个占位，
  /// 角色会按上下文回应；图片本身只用于聊天记录展示。
  Future<void> _pickAndSendImage() async {
    try {
      final ImagePicker picker = ImagePicker();
      // 多选：一次最多 4 张，按选择顺序依次发出。
      final List<XFile> picked = await picker.pickMultiImage(
        maxWidth: 1600,
        imageQuality: 88,
        limit: 4,
      );
      if (picked.isEmpty) return;
      final List<String> refs = <String>[];
      final List<Uint8List> blobs = <Uint8List>[];
      final List<String> mimes = <String>[];
      for (final XFile f in picked) {
        final Uint8List bytes = await f.readAsBytes();
        if (bytes.isEmpty) continue;
        refs.add(await ImageStorage.instance.saveBytes(
          taId: _conversation.taId.isEmpty ? 'chat' : _conversation.taId,
          slot: 'chat',
          bytes: bytes,
          ext: f.path.contains('.') ? '.${f.path.split('.').last}' : '.jpg',
        ));
        blobs.add(bytes);
        mimes.add(f.mimeType ?? 'image/jpeg');
      }
      if (refs.isEmpty) return;
      // 若配置了图片理解，先让视觉模型看一眼，把描述一起存下来。
      // 多张图时把所有图一起交给视觉模型，让它给一段合并的描述。
      final List<String?> captions = List<String?>.filled(refs.length, null);
      // 聊天模型本身能看图时，就不必再走「先描述」那一步。
      final bool directVision = ChatVision.activeForModel;
      if (!directVision && VisionCaptionService.instance.ready) {
        captions[0] = await VisionCaptionService.instance.describe(
          blobs.first,
          mime: mimes.first,
          more: blobs.skip(1).toList(growable: false),
        );
      }
      final int now = DateTime.now().millisecondsSinceEpoch;
      final List<ConversationMessage> images = <ConversationMessage>[
        for (int i = 0; i < refs.length; i++)
          ConversationMessage(
            id: newId(),
            role: 'user',
            text: refs[i],
            kind: 'image',
            caption: captions[i],
            timestamp: now + i,
          ),
      ];
      _conversation = _conversation.copyWith(
        messages: <ConversationMessage>[..._conversation.messages, ...images],
      );
      if (_isGroup) {
        await widget.controller.upsertGroupConversation(_conversation);
      } else {
        await widget.controller.upsertConversation(_conversation);
      }
      if (!mounted) return;
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      // 单聊：发完图直接让角色接话（群聊等地手动触发）。
      if (!_isGroup) {
        unawaited(_continueFromContext());
      }
    } catch (e) {
      if (!mounted) return;
      showSnack(context, '发送图片失败：$e');
    }
  }

  /// 导出当前会话为人类可读的 Markdown。
  /// 导出当前会话为 EPUB 电子书（按 40 条切章）。
  Future<void> _exportCurrentConversationEpub() async {
    final Map<String, String> names = <String, String>{
      for (final TA t in widget.controller.tas)
        if (t.name.trim().isNotEmpty) t.id: t.name.trim(),
    };
    final String title = _isGroup
        ? (_conversation.groupName.trim().isNotEmpty
            ? _conversation.groupName.trim()
            : '群聊')
        : (names[_conversation.taId] ?? '对话');
    try {
      final String? path = await ConversationMarkdownExport.exportEpub(
        conversation: _conversation,
        taNames: names,
        title: title,
      );
      if (!mounted) return;
      showSnack(context, path == null ? '已取消导出' : '已导出 EPUB');
    } catch (e) {
      if (!mounted) return;
      showSnack(context, '导出失败：$e');
    }
  }

  Future<void> _exportCurrentConversationMarkdown() async {
    final Map<String, String> names = <String, String>{
      for (final TA t in widget.controller.tas)
        if (t.name.trim().isNotEmpty) t.id: t.name.trim(),
    };
    final String title = _isGroup
        ? (_conversation.groupName.trim().isNotEmpty
            ? _conversation.groupName.trim()
            : '群聊')
        : (names[_conversation.taId] ?? '对话');
    try {
      final String? path = await ConversationMarkdownExport.exportMarkdown(
        conversation: _conversation,
        taNames: names,
        title: title,
      );
      if (!mounted) return;
      showSnack(context, path == null ? '已取消导出' : '已导出 Markdown');
    } catch (e) {
      if (!mounted) return;
      showSnack(context, '导出失败：$e');
    }
  }

  Future<void> _exportCurrentConversation() async {
    final ExportOptions? options = await showExportOptionsDialog(
      context: context,
      accentColor: _accent,
    );
    if (options == null || !mounted) {
      return;
    }
    final ExportImportResult<ConversationExportResult> result = await widget
        .controller
        .exportConversationsById(
          <String>[_conversation.id],
          includeCharacterCards: options.includeCharacterCards,
          format: options.format,
        );
    if (!mounted) {
      return;
    }
    if (!result.success || result.data == null) {
      showSnack(context, result.message ?? '导出失败');
      return;
    }
    await handleExportResult(context, result.data!);
  }
}

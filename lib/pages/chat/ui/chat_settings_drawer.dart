part of '../../chat_page.dart';

/// 聊天页右侧的「角色速调」抽屉。
///
/// 为什么是抽屉而不是又一页设置:改人设、换音色这类事是**边聊边调**的 ——
/// 要看着对话改,改完下一句立刻听效果。跳出去再回来会丢语境,所以做成
/// 抽屉,盖在聊天之上,关掉就回到原处。
///
/// 存盘全部走 `controller.upsertTa`:聊天发送时 `_ta` 是**每次现取**的
/// (见 chat_state_mixin `get _ta`),所以这里改完,下一轮提示词就变了,
/// 不用重进会话。文字字段有 700ms 防抖,免得每敲一个字写一次库。
class ChatSettingsDrawer extends StatefulWidget {
  const ChatSettingsDrawer({
    super.key,
    required this.controller,
    required this.conversationId,
  });

  final AppController controller;
  final String conversationId;

  @override
  State<ChatSettingsDrawer> createState() => _ChatSettingsDrawerState();
}

class _ChatSettingsDrawerState extends State<ChatSettingsDrawer> {
  final TextEditingController _personaCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();

  /// 防抖:连续敲字只写一次库。
  Timer? _debounce;

  /// 已经灌进输入框的那个角色 id(换会话/换角色要重灌)。
  String _loadedTaId = '';
  int _noteInterval = 0;
  bool _speaking = false;

  @override
  void initState() {
    super.initState();
    _syncFromTa();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    // 关抽屉时把还没落盘的改动补写一次,别让用户最后几个字丢了。
    unawaited(_flush());
    _personaCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Conversation? get _conversation {
    for (final Conversation c in widget.controller.conversations) {
      if (c.id == widget.conversationId) {
        return c;
      }
    }
    return null;
  }

  /// 群聊里取「当前发言的那位」,单聊就是会话主角。
  TA? get _ta {
    final Conversation? c = _conversation;
    if (c == null) {
      return null;
    }
    if (c.isGroup) {
      final String activeId = c.activeTaId ?? '';
      if (activeId.isNotEmpty) {
        final TA? active = widget.controller.getTaById(activeId);
        if (active != null) {
          return active;
        }
      }
      if (c.memberTaIds.isNotEmpty) {
        return widget.controller.getTaById(c.memberTaIds.first);
      }
      return null;
    }
    return widget.controller.getTaById(c.taId);
  }

  void _syncFromTa() {
    final TA? ta = _ta;
    if (ta == null || ta.id == _loadedTaId) {
      return;
    }
    _loadedTaId = ta.id;
    _personaCtrl.text = ta.persona;
    _noteCtrl.text = ta.authorNote ?? '';
    _noteInterval = ta.authorNoteInterval;
  }

  void _scheduleSave() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), () {
      unawaited(_flush());
    });
  }

  Future<void> _flush() async {
    _debounce?.cancel();
    final TA? ta = _ta;
    if (ta == null) {
      return;
    }
    final String persona = _personaCtrl.text.trimRight();
    final String note = _noteCtrl.text.trim();
    if (persona == ta.persona &&
        note == (ta.authorNote ?? '') &&
        _noteInterval == ta.authorNoteInterval) {
      return;
    }
    await widget.controller.upsertTa(
      ta.copyWith(
        persona: persona,
        authorNote: note.isEmpty ? null : note,
        clearAuthorNote: note.isEmpty,
        authorNoteInterval: _noteInterval,
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openEditor() async {
    final TA? ta = _ta;
    if (ta == null) {
      return;
    }
    await _flush();
    if (!mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext _) => TaEditorPage(
          controller: widget.controller,
          ta: ta,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    // 编辑器里可能改过名字/头像/人设:回来重新灌一遍。
    setState(() {
      _loadedTaId = '';
      _syncFromTa();
    });
  }

  /// 导出当前对话：长图 PNG 或 PDF，导出后拉起系统分享。
  Future<void> _exportChat() async {
    final Conversation? conv = _conversation;
    if (conv == null) {
      return;
    }
    final String? kind = await showModalBottomSheet<String>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const FitText('长图 PNG'),
              onTap: () => Navigator.of(ctx).pop('png'),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const FitText('PDF'),
              onTap: () => Navigator.of(ctx).pop('pdf'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (kind == null || !mounted) {
      return;
    }
    final TA? ta = _ta;
    final List<ChatExportLine> lines = <ChatExportLine>[];
    for (final ConversationMessage m in conv.messages) {
      if (m.kind != 'message' || m.text.trim().isEmpty) {
        continue;
      }
      lines.add(ChatExportLine(
        m.role == 'user' ? '我' : (ta?.name ?? '角色'),
        m.text.trim(),
        isUser: m.role == 'user',
      ));
    }
    if (lines.isEmpty) {
      showSnack(context, '这条对话还没有可导出的消息');
      return;
    }
    final String title = ta?.name ?? (conv.isGroup ? conv.groupName : '聊天');
    showSnack(context, '正在导出…');
    final String? path =
        await ChatExportService.exportAndShare(title, lines, pdf: kind == 'pdf');
    if (!mounted) {
      return;
    }
    if (path == null) {
      showSnack(context, '导出失败');
    }
  }

  Future<void> _preview() async {
    final TA? ta = _ta;
    if (_speaking) {
      await CloudTtsService.instance.stopPlayback();
      if (mounted) {
        setState(() => _speaking = false);
      }
      return;
    }
    setState(() => _speaking = true);
    try {
      await CloudTtsService.instance.speakAndPlay(
        '你好，我在。',
        characterName: ta?.name,
      );
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: FitText('试听失败：$error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _speaking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppSettings settings = widget.controller.settings;
    final Conversation? conv = _conversation;
    if (conv == null) {
      return const SizedBox.shrink();
    }
    _syncFromTa();
    final TA? ta = _ta;
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final PromptStrategy strategy = settings.promptStrategy;
    final double width =
        (MediaQuery.sizeOf(context).width * 0.86).clamp(280.0, 400.0);
    return Drawer(
      width: width,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(20)),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: dark
              ? AppSurfaces.canvasDark.withValues(alpha: 0.94)
              : AppSurfaces.canvasLight.withValues(alpha: 0.96),
          borderRadius: const BorderRadius.horizontal(left: Radius.circular(20)),
          border: Border.all(color: AppSurfaces.glassBorderSoft),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: <Widget>[
              Row(
                children: <Widget>[
                  if (ta != null) TaAvatar(ta: ta, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        FitText(
                          ta?.name ?? (conv.isGroup ? '群聊' : '聊天'),
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: AppWeight.medium,
                          ),
                        ),
                        FitText(
                          conv.isGroup ? '改动对当前发言者生效' : '改动下一句就生效',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              if (ta != null) ...<Widget>[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _openEditor,
                    icon: const Icon(Icons.badge_outlined, size: AppSize.iconInline),
                    label: const FitText('完整角色卡'),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (BuildContext _) => MemoryPage(
                          taId: ta.id,
                          taName: ta.name,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.psychology_alt_outlined, size: AppSize.iconInline),
                    label: const FitText('长期记忆'),
                  ),
                ),
                _sectionTitle(context, '人设'),
                TextField(
                  controller: _personaCtrl,
                  minLines: 4,
                  maxLines: 10,
                  onChanged: (_) => _scheduleSave(),
                  decoration: const InputDecoration(
                    hintText: '她是谁、经历过什么、怎么说话',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  style: textTheme.bodyMedium?.copyWith(
                    height: AppLineHeight.body,
                  ),
                ),
                const SizedBox(height: 12),
                _sectionTitle(context, '作者注'),
                TextField(
                  controller: _noteCtrl,
                  minLines: 1,
                  maxLines: 4,
                  onChanged: (_) => _scheduleSave(),
                  decoration: const InputDecoration(
                    hintText: '每隔几条提醒模型一次（留空则不注入）',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  style: textTheme.bodyMedium?.copyWith(
                    height: AppLineHeight.body,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    FitText(
                      '注入间隔',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        children: <Widget>[
                          for (final int n in <int>[0, 1, 2, 3, 5])
                            ChoiceChip(
                              label: FitText(n == 0 ? '关闭' : '每 $n 条'),
                              selected: _noteInterval == n,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) {
                                setState(() => _noteInterval = n);
                                unawaited(_flush());
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
              _sectionTitle(context, '语音合成'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const FitText('朗读回复'),
                subtitle: const FitText('云端合成，按角色音色念出来'),
                value: settings.ttsEnabled,
                onChanged: (bool v) => widget.controller.saveTtsEnabled(v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const FitText('只念引号里的台词'),
                value: settings.ttsQuoteOnly,
                onChanged: (bool v) => widget.controller.saveTtsQuoteOnly(v),
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _preview,
                      icon: Icon(
                        _speaking ? Icons.stop : Icons.play_arrow,
                        size: AppSize.iconInline,
                      ),
                      label: FitText(_speaking ? '停止' : '试听'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (BuildContext _) =>
                              TtsSettingsPage(controller: widget.controller),
                        ),
                      ),
                      icon: const Icon(Icons.tune, size: AppSize.iconInline),
                      label: const FitText('音色与引擎'),
                    ),
                  ),
                ],
              ),
              _sectionTitle(context, '回复'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const FitText('角色思考'),
                subtitle: const FitText('先说心里话，再说出口的话'),
                value: strategy.characterThinking,
                onChanged: (bool v) => widget.controller.savePromptStrategy(
                  strategy.copyWith(characterThinking: v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const FitText('主动私聊'),
                subtitle: const FitText('你 3 小时没回，角色会自己开口找你（应用开着时）'),
                value: ProactiveChatService.instance.enabled,
                onChanged: (bool v) async {
                  await ProactiveChatService.instance.setEnabled(v);
                  if (mounted) {
                    setState(() {});
                  }
                },
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _exportChat,
                  icon: const Icon(Icons.ios_share, size: AppSize.iconInline),
                  label: const FitText('导出聊天记录（图片 / PDF）'),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (BuildContext _) =>
                          PromptStrategyPage(controller: widget.controller),
                    ),
                  ),
                  icon: const Icon(
                    Icons.auto_awesome_outlined,
                    size: AppSize.iconInline,
                  ),
                  label: const FitText('提示词策略'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: FitText(
        title,
        style: textTheme.labelMedium?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: AppWeight.medium,
        ),
      ),
    );
  }
}
part of '../chat_surface.dart';

mixin ChatStateMixin on State<ChatSurface>, WidgetsBindingObserver {
  final TextEditingController _inputController = TextEditingController();

  /// 待发送附件草稿（输入区加/删，回溯时回填；发送后清空）。
  final AttachmentDraft _attachmentDraft = AttachmentDraft();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  // 记录上一次键盘是否处于展开状态，用于检测「键盘被收起」的时刻
  bool _keyboardWasOpen = false;
  final TextEditingController _searchController = TextEditingController();
  final ChatState _state = ChatState();
  late final ChatController _chatController;
  late Conversation _conversation;
  Color? _accent;
  String? _lastAccentMode;
  int? _lastCustomAccentColor;
  

  // 缓存图片 provider 避免重复创建
  final Map<String, ImageProvider> _imageCache = <String, ImageProvider>{};

  bool get _sending => _state.sending;
  set _sending(bool value) => _state.sending = value;
  bool get _generationStopRequested => _state.generationStopRequested;
  set _generationStopRequested(bool value) => _state.generationStopRequested = value;

  /// 输入条「停止」按钮回调:请求中断当前流式生成。
  /// 实际中断发生在消费循环的下一次迭代(break 取消订阅,连接随之终止)。
  void requestStopGeneration() => _generationStopRequested = true;
  bool get _searching => _state.searching;
  set _searching(bool value) => _state.searching = value;
  bool get _showTokenCounts => _state.showTokenCounts;
  set _showTokenCounts(bool value) => _state.showTokenCounts = value;
  int get _searchMatchIndex => _state.searchMatchIndex;
  set _searchMatchIndex(int value) => _state.searchMatchIndex = value;
  Map<String, GlobalKey> get _messageKeys => _state.messageKeys;
  final ChatTokenCounter _tokenCounter = ChatTokenCounter();
  final ChatSnapshotStore _snapshotStore = ChatSnapshotStore();
  bool get _summaryInProgress => _state.summaryInProgress;
  set _summaryInProgress(bool value) => _state.summaryInProgress = value;
  int get _summaryTaskId => _state.summaryTaskId;
  set _summaryTaskId(int value) => _state.summaryTaskId = value;
  int? get _cancelledSummaryTaskId => _state.cancelledSummaryTaskId;
  set _cancelledSummaryTaskId(int? value) => _state.cancelledSummaryTaskId = value;
  PendingSummary? get _pendingSummary => _state.pendingSummary;
  set _pendingSummary(PendingSummary? value) => _state.pendingSummary = value;
  bool get _rangeSummaryInProgress => _state.rangeSummaryInProgress;
  set _rangeSummaryInProgress(bool value) => _state.rangeSummaryInProgress = value;
  bool get _inspirationInProgress => _state.inspirationInProgress;
  set _inspirationInProgress(bool value) => _state.inspirationInProgress = value;
  String get _inspirationPrompt => _state.inspirationPrompt;
  set _inspirationPrompt(String value) => _state.inspirationPrompt = value;
  List<String> get _inspirationOptions => _state.inspirationOptions;
  Map<String, ThoughtEntry> get _thoughtsByMessageId => _state.thoughtsByMessageId;
  Map<String, StreamParseState> get _streamParseStates => _state.streamParseStates;
  Map<String, List<String>> get _retryAlternatives => _state.retryAlternatives;
  Set<String> get _retryDisabled => _state.retryDisabled;
  // ignore: unused_element
  Set<String> get _visibleThoughtMessageIds => _state.visibleThoughtMessageIds;

  bool get _isGroup => _conversation.isGroup || widget.isGroup;
  
  String get _activeTaId {
    final String? active = _conversation.activeTaId;
    if (active != null && active.isNotEmpty) {
      return active;
    }
    return _conversation.taId;
  }
  
  TA? get _activeTa => widget.controller.getTaById(_activeTaId);
  
  List<String> get _memberTaIds =>
      _conversation.memberTaIds.isNotEmpty ? _conversation.memberTaIds : <String>[_conversation.taId];
  
  List<TA> get _memberTas => _memberTaIds
      .map(widget.controller.getTaById)
      .whereType<TA>()
      .toList();
      
  TA? get _ta => _isGroup ? _activeTa : widget.controller.getTaById(_conversation.taId);
  
  World? get _world => widget.controller.getWorldById(_conversation.worldId);

  /// 剧情时间是否生效：会话级覆盖优先，没覆盖就跟随设置里的全局开关。
  bool get _storyTimeEnabled => storyTimeEffective(
        conversationOverride: _conversation.storyTimeEnabled,
        globalSetting: widget.controller.settings.storyTimeEnabled,
      );

  Future<void> _ensureOpeningMessage();
  Future<void> _loadAccent();
  void _scrollToBottom();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _chatController = ChatController(scrollController: _scrollController);

    // 记录当前 accent 设置，用于检测设置页切换后实时刷新聊天页取色。
    _lastAccentMode = widget.controller.settings.accentMode;
    _lastCustomAccentColor = widget.controller.settings.customAccentColor;
    widget.controller.settingsChanges.addListener(_onSettingsChanged);
    // 单聊与群聊一起查：会话类型由数据说了算，不由调用方传进来的 isGroup 猜。
    // 之前只在 widget.isGroup 为真时才查群聊列表，于是「搜索页点进群聊」
    // （不传 isGroup）会查不到，落到下面那个空壳 Conversation 上 —— 而空壳的
    // isGroup 是 false，后续任何一次写回都会把真实群聊覆盖成单聊。
    final Conversation? existing =
        widget.controller.getConversationById(widget.conversationId);
    _conversation = existing ??
        Conversation(
          id: widget.conversationId,
          taId: '',
          worldId: null,
          note: '',
          messages: const <ConversationMessage>[],
          backgroundMode: 'none',
          summaries: const <ConversationSummary>[],
          archived: false,
          isGroup: widget.isGroup,
          groupName: '',
          groupPrompt: '',
          memberTaIds: const <String>[],
          activeTaId: null,
        );
    _hydrateThoughtsFromConversation();
    _ensureGroupDefaults();
    _ensureOpeningMessage();

    // 进入聊天页：同步背景音乐音量并启动角色背景音乐（仅单聊、开启时）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ensureBgm();
    });

    // 延迟加载 accent 避免阻塞 initState
    Future<void>.delayed(const Duration(milliseconds: 100), () {
      if (mounted) {
        _loadAccent();
      }
    });

    // 确保页面加载后滚动到底部
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToBottom();
    });
    // 延迟再次滚动，确保消息列表渲染完成后滚动到底部
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        _scrollToBottom();
      }
    });
  }

  /// 把库里存的思考回填到内存表。
  ///
  /// 进聊天页 / 恢复快照时调用一次。以前思考只活在 `_thoughtsByMessageId` 里，
  /// 离开页面即丢，「查看思考」对历史消息永远不出现；落库之后历史消息也点得开。
  ///
  /// **只在初始化时清空重建**：流式生成中途调它会把正在累计的思考冲掉。
  void _hydrateThoughtsFromConversation() {
    _thoughtsByMessageId.clear();
    for (final ConversationMessage m in _conversation.messages) {
      final String thought = m.thought.trim();
      if (thought.isEmpty) continue;
      _thoughtsByMessageId[m.id] = ThoughtEntry(text: thought);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.settingsChanges.removeListener(_onSettingsChanged);
    _attachmentDraft.dispose();
    _inputController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _imageCache.clear();
    // 离开聊天页停止背景音乐，避免残留播放
    _stopBgm();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    // 键盘弹出/收起会逐帧改变视口高度（viewInsets）。键盘动画进行中滚动会滚到
    // 过时的底部位置，落下几个像素；改为在每帧布局完成后再滚动，待键盘稳定时
    // 即滚到真正的底部。仅在键盘展开（聚焦输入）时滚动，避免打断历史浏览。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final bool keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
      if (keyboardOpen) {
        _keyboardWasOpen = true;
        _scrollToBottom();
      } else {
        // 键盘从展开变为收起（含使用键盘自带收起按钮的情况）。此时 Flutter 不会
        // 自动清除输入框焦点，需主动收焦，避免焦点残留导致后续行为异常。
        if (_keyboardWasOpen && _inputFocusNode.hasFocus) {
          FocusManager.instance.primaryFocus?.unfocus();
        }
        _keyboardWasOpen = false;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // 策略（失焦即暂停 / 回前台恢复）由 bgmActionForLifecycle 单一处决定，
    // 这里只做分发 —— 不要在调用点自行判断状态，那条路已经被改错过两次。
    switch (bgmActionForLifecycle(state)) {
      case BgmLifecycleAction.pause:
        BgmPlayer.instance.pause();
      case BgmLifecycleAction.resume:
        if (_bgmEnabled && !_isGroup) {
          final String? musicPath = _ta?.musicPath;
          if (musicPath != null && musicPath.isNotEmpty) {
            BgmPlayer.instance.resume();
          }
        }
      case BgmLifecycleAction.nothing:
        break;
    }
  }

  /// 是否播放当前角色背景音乐（三点菜单切换）。默认开启。
  bool _bgmEnabled = true;

  /// 同步背景音乐音量，并在满足条件时启动当前角色的音乐。
  Future<void> _ensureBgm() async {
    final AppSettings s = widget.controller.settings;
    BgmPlayer.instance.setBaseVolume(s.bgmVolume / 100.0);
    if (_bgmEnabled && !_isGroup) {
      final String? musicPath = _ta?.musicPath;
      if (musicPath != null && musicPath.isNotEmpty) {
        await BgmPlayer.instance.play(musicPath);
      }
    }
  }

  /// 停止背景音乐（离开聊天页 / 切到群聊）。
  void _stopBgm() {
    BgmPlayer.instance.stop();
  }

  /// 三点菜单：切换是否播放背景音乐。
  Future<void> _toggleBgm() async {
    _bgmEnabled = !_bgmEnabled;
    if (!mounted) return;
    setState(() {});
    if (_bgmEnabled) {
      await _ensureBgm();
    } else {
      BgmPlayer.instance.stop();
    }
  }

  /// 当前单聊背景是否为 GIF 动图（是才显示「动态背景」暂停/继续菜单项）。
  bool get _bgmIsGif {
    if (_isGroup) return false;
    final bool useLandscape = MediaQuery.sizeOf(context).width >=
        MediaQuery.sizeOf(context).height;
    final String? bgPath = useLandscape
        ? _ta?.images['landscape']
        : _ta?.images['portrait'];
    if (bgPath == null || bgPath.isEmpty) return false;
    return bgPath.toLowerCase().endsWith('.gif');
  }

  /// 三点菜单：切换当前会话的动态背景动画（暂停第一帧 / 继续播放）。
  /// 状态跟随当前会话持久化，默认暂停第一帧。
  Future<void> _toggleBgmAnimation() async {
    _conversation = _conversation.copyWith(
      bgmAnimated: !_conversation.bgmAnimated,
    );
    await widget.controller.upsertConversation(_conversation);
    if (!mounted) return;
    setState(() {});
  }

  // 设置页切换 accent 模式/颜色后，实时刷新聊天页取色
  void _onSettingsChanged() {
    if (!mounted) {
      return;
    }
    final AppSettings s = widget.controller.settings;
    if (s.accentMode != _lastAccentMode || s.customAccentColor != _lastCustomAccentColor) {
      _lastAccentMode = s.accentMode;
      _lastCustomAccentColor = s.customAccentColor;
      _loadAccent();
    }
  }

  // 把 colorScheme.primary 系列替换为当前角色取色（_accent），供底部输入栏与
  // 子页面弹框使用；无取色时回退到默认主题。
  ThemeData get _accentTheme {
    final ThemeData base = Theme.of(context);
    final Color? accent = _accent;
    if (accent == null) {
      return base;
    }
    final Color onAccent =
        ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
            ? Colors.white
            : Colors.black;
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: accent,
        onPrimary: onAccent,
        primaryContainer:
            Color.alphaBlend(accent.withValues(alpha: AppAlpha.a16), base.colorScheme.surface),
        onPrimaryContainer: accent,
      ),
    );
  }

  // 缓存图片 provider（跨平台：IO 走文件，Web 走 IndexedDB）
  ImageProvider? _getCachedImage(String path) {
    if (!_imageCache.containsKey(path)) {
      final ImageProvider? provider =
          ImageStorage.instance.providerForRef(path);
      if (provider == null) {
        return null;
      }
      _imageCache[path] = _limitDecodeSize(provider);
    }
    return _imageCache[path];
  }

  /// 限制图片解码尺寸：立绘/头像原图动辄 2000px 以上，按原尺寸解码会吃掉
  /// 几十 MB 内存与显存。这里按「与屏幕同向的那条边」解码 —— 屏幕外的图再大，
  /// 也只按显示需要的尺寸解一次。
  ///
  /// 只限一条边是硬要求：两边都给会把**解码结果拉伸**成那个矩形，背景里的人脸
  /// 会被横向压扁（看着像裁剪坏了）。细节见 utils/image_decode.dart。
  ImageProvider _limitDecodeSize(ImageProvider provider) {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) {
      return provider;
    }
    final view = views.first;
    final double dpr = view.devicePixelRatio;
    if (dpr <= 0) {
      return provider;
    }
    return limitDecode(provider, view.physicalSize / dpr);
  }

  Future<void> _ensureGroupDefaults() async {
    if (!_isGroup) {
      return;
    }
    final List<String> uniqueMembers = <String>[
      if (_conversation.taId.isNotEmpty) _conversation.taId,
      ..._conversation.memberTaIds.where((String id) => id != _conversation.taId),
    ];
    String? active = _conversation.activeTaId;
    if (active == null || active.isEmpty) {
      active = uniqueMembers.isNotEmpty ? uniqueMembers.first : _conversation.taId;
    } else if (uniqueMembers.isNotEmpty && !uniqueMembers.contains(active)) {
      active = uniqueMembers.first;
    }
    _conversation = _conversation.copyWith(
      isGroup: true,
      memberTaIds: uniqueMembers,
      activeTaId: active,
    );
    await widget.controller.upsertGroupConversation(_conversation);
    if (!mounted) {
      return;
    }
    setState(() {});
  }
}
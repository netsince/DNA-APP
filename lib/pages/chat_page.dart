import '../widgets/glass_quality.dart';
import '../widgets/tutorial_sheet.dart';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:share_plus/share_plus.dart';
import '../utils/conversation_labels.dart';
import '../utils/id_utils.dart';
import '../utils/fork_utils.dart';
import '../utils/message_processor.dart';
import '../utils/api_guard.dart';
import '../utils/dialogs.dart';
import '../utils/ui_feedback.dart';
import '../widgets/app_content_frame.dart';
import 'chat/widgets/pins_sheet.dart';
import 'chat/widgets/story_time_sheet.dart';
import '../models/conversation.dart';
import '../models/app_settings.dart';
import '../services/cloud_tts_service.dart';
import '../services/memory_service.dart';
import '../services/proactive_chat_service.dart';
import '../services/chat_export_service.dart';
import '../models/prompt_strategy.dart';
import '../models/quick_reply.dart';
import '../models/ta.dart';
import '../models/user_identity.dart';
import '../models/service_results.dart';
import '../models/world.dart';
import '../services/conversation_export_import_service.dart';
import '../services/chat_vision.dart';
import '../widgets/liquid_glass.dart';
import '../services/conversation_markdown_export.dart';
import '../services/bgm_player.dart';
import '../services/image_storage.dart';
import '../services/vision_caption_service.dart';
import '../services/llm_request.dart';
import '../services/llm_stream_chunk.dart';
import '../services/resume_service.dart';
import '../services/ta_export_import_service.dart';
import '../state/app_controller.dart';
import '../widgets/conversation_export_import_dialogs.dart';
import '../widgets/group_avatar.dart';
import 'chat/chat_models.dart';
import 'chat/chat_snapshot_store.dart';
import 'chat/chat_stream_parser.dart';
import 'chat/chat_token_counter.dart';
import 'chat/chat_message_slice.dart';
import 'chat/chat_message_builder.dart';
import 'chat/chat_system_prompt.dart';
import 'chat/world_lorebook.dart';
import 'chat/state/chat_state.dart';
import 'chat/state/chat_controller.dart';
import 'chat/ui/widgets/chat_app_bar.dart';
import 'settings/tts_settings_page.dart';
import 'settings/conversation_prompt_strategy_page.dart';
import 'ta_editor_page.dart';
import 'memory_page.dart';
import 'chat/ui/widgets/animated_background.dart';
import 'chat/ui/widgets/chat_input_bar.dart';
import 'chat/ui/widgets/chat_message_list.dart';
import 'package:dna/widgets/fit_text.dart';
import '../theme/tokens.dart';
import '../widgets/ta_avatar.dart';

part 'chat/state/chat_state_mixin.dart';
part 'chat/ui/chat_quick_sidebar.dart';
part 'chat/ui/chat_settings_drawer.dart';
part 'chat/ui/chat_ui_helpers.dart';
part 'chat/ui/chat_search.dart';
part 'chat/builders/chat_payload_builders.dart';
part 'chat/chat_summary.dart';
part 'chat/builders/chat_stream_handlers.dart';
part 'chat/actions/chat_actions.dart';
part 'chat/actions/chat_actions_send.dart';
part 'chat/actions/chat_actions_inspiration.dart';
part 'chat/actions/chat_actions_snapshots.dart';
part 'chat/actions/chat_actions_summary_ui.dart';
part 'chat/actions/chat_actions_media.dart';

/// 聊天页。
///
/// 横屏、窗口够宽且设置里开启时,左侧带一条**快速切换侧栏**
/// (左列角色 1:1 头像 → 右列该角色的聊天);窄窗口/竖屏只有会话视图,
/// 与改造前完全一致。
///
/// ## 「原地换会话」是怎么做到的
///
/// 侧栏切换只改 [_conversationId],会话视图带 `ValueKey(会话 id)`:
/// id 一变,旧 State 走正常 dispose、新 State 正常 init —— **不新增
/// 路由、没有页面转场动画**,视觉上就是消息区顺滑换掉。
///
/// 这样切换时需要重置的东西(消息键、强调色重新取色、滚动位置、
/// 搜索状态、在途摘要、TTS 播放)全部沿用既有的 init/dispose 逻辑,
/// 不必另写一套"重新初始化",也就不会漏字段。代价是旧 State 被销毁:
/// 输入框草稿会丢、在途生成会被取消(与"退出聊天页再进来"一致)。
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.controller,
    required this.conversationId,
    this.isGroup = false,
  });

  final AppController controller;
  final String conversationId;
  final bool isGroup;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

/// 左右滑动退场方式。
enum _OutgoingMode {
  /// 跟手翻页:旧页按手指方向滑出去。
  slide,

  /// 侧栏/列表切换:旧页淡出。
  fade,
}

/// 左右滑动的目标:角色 + 该角色"固定"的那个会话。
class _SwipeTarget {
  const _SwipeTarget({required this.ta, required this.conversationId});

  final TA ta;
  final String conversationId;
}

class _ChatPageState extends State<ChatPage>
    with SingleTickerProviderStateMixin {
  /// 当前展示的会话。
  late String _conversationId = widget.conversationId;

  /// 每个角色「固定」在哪个会话上:左右滑动切角色时用它,而不是每次
  /// 都跳"最近活跃" —— 否则你正在看某个旧会话,滑走再滑回来会被
  /// 传送到别的会话去。当前会话一变就更新它。
  final Map<String, String> _fixedConversationByTa = <String, String>{};

  /// 会话视图的 GlobalKey:退场时旧视图要**换位置**(从当前槽位挪到
  /// 退场层)但仍然保留 State —— 否则滑出去的途中会闪成空白。
  final Map<String, GlobalKey> _viewKeys = <String, GlobalKey>{};

  /// 侧栏收起状态:初值取自设置(**记住上次的折叠/展开**),
  /// 切换会话时不丢,点把手时写回设置。
  late bool _sidebarCollapsed =
      widget.controller.settings.chatQuickSidebarCollapsed;

  /// 最近一次布局算出的侧栏宽度(构建退场视图时需要)。
  double _lastInset = 0;

  // ---- 左右滑动(跟手翻页)----

  /// 手指拖动中的实时位移(负 = 向左滑 = 下一个角色)。
  double _dragDx = 0;

  /// 拖动位移单独走 ValueNotifier：跟手阶段只更新「平移」这一层。
  ///
  /// 以前每次拖动都 setState，整页(消息列表、侧栏磨砂、标题栏)每帧重建一遍，
  /// 拖动 24 个 move 事件就是 24 次全页 build —— 这是切换动画发卡的第二个来源。
  final ValueNotifier<double> _dragNotifier = ValueNotifier<double>(0);

  /// 拖动中露出的"下一页"预览(为空表示不显示)。
  _SwipeTarget? _peekTarget;

  /// 预览视图缓存：方向不变时复用同一个 Widget 实例。
  Widget? _peekView;
  String? _peekViewId;
  bool? _peekViewFromRight;

  /// 提交切换时:旧会话视图留在上层做退场动画。
  Widget? _outgoingView;
  _OutgoingMode _outgoingMode = _OutgoingMode.slide;

  /// 退场/回弹动画。
  late final AnimationController _settleAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  double _animFrom = 0;
  double _animTo = 0;

  @override
  void initState() {
    super.initState();
    _rememberCurrentConversation();
    // 长期记忆要先加载，promptTextFor 才是同步可读的缓存。
    unawaited(MemoryService.instance.ensureLoaded());
  }

  @override
  void dispose() {
    _settleAnim.dispose();
    _dragNotifier.dispose();
    super.dispose();
  }

  void _toggleSidebar() {
    setState(() => _sidebarCollapsed = !_sidebarCollapsed);
    widget.controller.saveChatQuickSidebarCollapsed(_sidebarCollapsed);
  }

  @override
  void didUpdateWidget(ChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) {
      _conversationId = widget.conversationId;
      _rememberCurrentConversation();
    }
  }

  GlobalKey _viewKey(String conversationId) => _viewKeys.putIfAbsent(
    conversationId,
    () => GlobalKey(debugLabel: 'chat-view-$conversationId'),
  );

  /// 侧栏/列表点进来的切换:旧页淡出。
  void _openConversation(String id) {
    _switchConversation(id, mode: _OutgoingMode.fade);
  }

  /// 切换会话:新会话立刻在下面就位,旧会话留在上层做退场动画。
  void _switchConversation(
    String id, {
    required _OutgoingMode mode,
    double from = 0,
    double? to,
  }) {
    if (id == _conversationId) {
      return;
    }
    final Widget outgoing = _buildView(_conversationId, _lastInset);
    final double width = MediaQuery.sizeOf(context).width;
    setState(() {
      _outgoingView = outgoing;
      _outgoingMode = mode;
      _conversationId = id;
      _rememberCurrentConversation();
      _peekTarget = null;
    });
    _settle(
      from: mode == _OutgoingMode.fade ? 0 : from,
      to: to ?? (mode == _OutgoingMode.fade ? 1 : -width),
      onDone: () => setState(() {
        _outgoingView = null;
        _dragDx = 0;
        _dragNotifier.value = 0;
      }),
    );
  }

  void _settle({
    required double from,
    required double to,
    required VoidCallback onDone,
  }) {
    _animFrom = from;
    _animTo = to;
    _settleAnim.forward(from: 0).whenComplete(() {
      if (mounted) {
        onDone();
      }
    });
  }

  /// 当前动画进度(0~1,已缓动)。
  double get _settleT => Curves.easeOutCubic.transform(_settleAnim.value);

  bool get _swipeEnabled => widget.controller.settings.chatSwipeSwitch;

  // ---- 滑动回调(由聊天视图的消息区转发过来)----

  void _onSwipeStart() {
    if (!_swipeEnabled) {
      return;
    }
    _settleAnim.stop();
    _dragDx = 0;
    _dragNotifier.value = 0;
    setState(() {
      _peekTarget = null;
      _peekView = null;
      _peekViewId = null;
      _peekViewFromRight = null;
    });
  }

  void _onSwipeUpdate(double dx) {
    if (!_swipeEnabled) {
      return;
    }
    _dragDx += dx;
    _dragNotifier.value = _dragDx;
    // 拖动中就露出"下一页"是谁,松手前心里有数。
    // 方向与目标没变时不触发整页 setState —— 只是平移在动。
    final _SwipeTarget? next = _swipeTarget(dx < 0 ? 1 : -1);
    if (next?.conversationId != _peekTarget?.conversationId) {
      setState(() {
        _peekTarget = next;
        _peekView = null;
        _peekViewId = null;
        _peekViewFromRight = null;
      });
    }
  }

  void _onSwipeEnd() {
    if (!_swipeEnabled) {
      return;
    }
    const double threshold = 64;
    final double dx = _dragDx;
    final int direction = dx <= -threshold ? 1 : (dx >= threshold ? -1 : 0);
    final _SwipeTarget? target = direction == 0
        ? null
        : _swipeTarget(direction);
    if (target == null) {
      // 不够阈值(或没有可切的角色):弹回原位。
      _settle(
        from: dx,
        to: 0,
        onDone: () => setState(() {
          _dragDx = 0;
          _dragNotifier.value = 0;
          _peekTarget = null;
          _peekView = null;
          _peekViewId = null;
          _peekViewFromRight = null;
        }),
      );
      return;
    }
    final double width = MediaQuery.sizeOf(context).width;
    _switchConversation(
      target.conversationId,
      mode: _OutgoingMode.slide,
      from: dx,
      to: direction > 0 ? -width : width,
    );
  }

  // ---- 数据 ----

  /// 以会话为准判断是不是群聊:侧栏只能切到 1:1,若沿用打开时的
  /// isGroup 会带着"群聊"标记渲染 1:1 会话。
  bool _isGroupOf(String conversationId) =>
      _conversationById(conversationId)?.isGroup ??
      (conversationId == widget.conversationId && widget.isGroup);

  void _rememberCurrentConversation() {
    // 「上次聊天」指针的**唯一写入点**：打开聊天页、页内切换会话都经过这里
    // （见 ResumeService 的类注释）。群聊也记 —— 续玩要能回到群聊，不只是 1:1。
    unawaited(ResumeService.instance.rememberOpened(_conversationId));

    final Conversation? current = _conversationById(_conversationId);
    if (current != null && !current.isGroup) {
      _fixedConversationByTa[current.taId] = current.id;
    }
  }

  Conversation? _conversationById(String id) {
    for (final Conversation conversation in widget.controller.conversations) {
      if (conversation.id == id) {
        return conversation;
      }
    }
    return null;
  }

  /// 参与左右滑动的角色:与桌面侧栏左列同构 —— 按「我家」顺序,
  /// 只保留有非归档 1:1 会话的角色(群聊不参与)。
  List<TA> _swipeCharacters() {
    final Set<String> withChats = <String>{
      for (final Conversation conversation in widget.controller.conversations)
        if (!conversation.isGroup && !conversation.archived) conversation.taId,
    };
    return <TA>[
      for (final TA ta in widget.controller.tas)
        if (withChats.contains(ta.id)) ta,
    ];
  }

  /// 该角色最近活跃的非归档 1:1 会话(只作兜底:没有"固定会话"时用)。
  ///
  /// 消息时间用的是真实发送时刻(毫秒);老数据可能缺这个字段而被
  /// 反序列化成 0,所以这里取"最大值",全为 0 时退化成列表顺序。
  Conversation? _mostRecentConversationOf(String taId) {
    Conversation? best;
    int bestAt = -1;
    for (final Conversation conversation in widget.controller.conversations) {
      if (conversation.isGroup ||
          conversation.archived ||
          conversation.taId != taId) {
        continue;
      }
      final int at = conversation.messages.isEmpty
          ? 0
          : conversation.messages.last.timestamp;
      if (at > bestAt) {
        bestAt = at;
        best = conversation;
      }
    }
    return best;
  }

  /// 该角色"固定"在哪个会话:优先用记住的那个(会话还在且没被归档),
  /// 否则回退到最近活跃的那个。
  String? _conversationForCharacter(String taId) {
    final String? fixed = _fixedConversationByTa[taId];
    if (fixed != null) {
      final Conversation? conversation = _conversationById(fixed);
      if (conversation != null && !conversation.archived) {
        return fixed;
      }
    }
    return _mostRecentConversationOf(taId)?.id;
  }

  /// 相对当前角色偏移 [direction] 的目标(1 下一个 / -1 上一个,到头绕回)。
  ///
  /// 群聊不参与(在群聊里滑动拿不到目标 ⇒ 无动作);只有一个角色时
  /// 也没什么可切。
  _SwipeTarget? _swipeTarget(int direction) {
    final Conversation? current = _conversationById(_conversationId);
    if (current == null || current.isGroup) {
      return null;
    }
    final List<TA> characters = _swipeCharacters();
    if (characters.length < 2) {
      return null;
    }
    final int index = characters.indexWhere((TA ta) => ta.id == current.taId);
    if (index < 0) {
      return null;
    }
    final int count = characters.length;
    final int at = ((index + direction) % count + count) % count;
    final String? id = _conversationForCharacter(characters[at].id);
    if (id == null) {
      return null;
    }
    return _SwipeTarget(ta: characters[at], conversationId: id);
  }

  // ---- 渲染 ----

  /// 缓存中的会话视图（与动画无关，见 [_viewFor]）。
  Widget? _cachedView;
  String? _cachedViewConversationId;
  double _cachedViewInset = double.nan;
  bool _cachedViewSwipe = true;

  /// 取当前会话视图：**同一个 Widget 实例**重复使用。
  ///
  /// 切换/滑动的动画帧只该重建外面的 Transform/Opacity 外壳；如果每帧都
  /// 重新构造 ChatConversationView，整棵消息列表都会被 build 一遍，
  /// 240ms 里 14 帧就把大列表的布局全做一遍 —— 这就是滑动卡顿的来源。
  /// Flutter 在 updateChild 里对「同一个 Widget 实例」有快速路径，
  /// 只要实例不变，这棵子树直接跳过 build。
  Widget _viewFor(String conversationId, double inset) {
    final bool swipe = _swipeEnabled;
    final Widget? cached = _cachedView;
    if (cached != null &&
        _cachedViewConversationId == conversationId &&
        _cachedViewSwipe == swipe &&
        (_cachedViewInset - inset).abs() < 0.01) {
      return cached;
    }
    final Widget view = _buildView(conversationId, inset);
    _cachedView = view;
    _cachedViewConversationId = conversationId;
    _cachedViewInset = inset;
    _cachedViewSwipe = swipe;
    return view;
  }

  Widget _buildView(String conversationId, double inset) {
    return ChatConversationView(
      key: _viewKey(conversationId),
      controller: widget.controller,
      conversationId: conversationId,
      isGroup: _isGroupOf(conversationId),
      contentLeftInset: inset,
      onSwipeStart: _swipeEnabled ? _onSwipeStart : null,
      onSwipeUpdate: _swipeEnabled ? _onSwipeUpdate : null,
      onSwipeEnd: _swipeEnabled ? _onSwipeEnd : null,
    );
  }

  /// 拖动预览视图：目标与方向不变时复用同一个实例。
  Widget? _peekFor(BuildContext context, {required double offset}) {
    final _SwipeTarget? target = _peekTarget;
    if (target == null) {
      return null;
    }
    final bool fromRight = offset < 0;
    if (_peekView != null &&
        _peekViewId == target.conversationId &&
        _peekViewFromRight == fromRight) {
      return _peekView;
    }
    final Widget view = _buildSwipePeek(context, target, fromRight);
    _peekView = view;
    _peekViewId = target.conversationId;
    _peekViewFromRight = fromRight;
    return view;
  }

  /// 拖动时露出的"下一页"预览:一张中性底 + 目标角色的头像与名字,
  /// 让人在松手前就知道要切到谁。
  Widget _buildSwipePeek(
    BuildContext context,
    _SwipeTarget target,
    bool fromRight,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    // 向左滑 ⇒ 下一页从右侧露出,内容也靠右排,顺着手指方向。
    return ColoredBox(
      color: cs.surface,
      child: Align(
        alignment: fromRight ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TaAvatar(ta: target.ta, size: 64, borderRadius: 16),
              const SizedBox(height: 12),
              FitText(
                target.ta.name.trim().isEmpty ? '未命名TA' : target.ta.name,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Icon(
                fromRight ? Icons.chevron_left : Icons.chevron_right,
                size: 18,
                color: cs.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final bool wideEnough =
        MediaQuery.sizeOf(context).width >= AppSize.chatSidebarMinWidth;
    final bool showSidebar =
        landscape && wideEnough && widget.controller.settings.chatQuickSidebar;

    // 收起/展开是**一条动画**驱动的:它同时决定侧栏浮层的宽度与聊天
    // 内容的内缩量,所以两列是滑出去/滑进来的,内容也跟着让位。
    final double targetInset = !showSidebar
        ? 0
        : (_sidebarCollapsed
              ? AppSize.chatSidebarHandle
              : kChatSidebarFullWidth);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: targetInset),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (BuildContext context, double inset, Widget? _) {
        _lastInset = inset;
        // 视图实例在这里取一次，动画帧里不再重新构造（见 [_viewFor]）。
        final Widget currentView = _viewFor(_conversationId, inset);
        return AnimatedBuilder(
          animation: _settleAnim,
          builder: (BuildContext context, Widget? _) {
            // 跟手位移只穿透这一层：外壳(Stack/Transform)每帧更新即可，
            // 视图实例来自 [_viewFor]，预览来自 [_peekFor]，两者都不重建。
            return ValueListenableBuilder<double>(
              valueListenable: _dragNotifier,
              builder: (BuildContext context, double dragDx, Widget? __) {
                final bool committing = _outgoingView != null;
                // 弹回时没有退场层，当前视图自己跟着 settle 曲线回去；
                // 提交切换时新视图直接归位(0)，旧视图滑出。
                final bool bouncing =
                    !committing && _settleAnim.isAnimating && _animTo == 0;
                final double viewDx = committing
                    ? 0
                    : (bouncing
                          ? _animFrom + (_animTo - _animFrom) * _settleT
                          : dragDx);
                final Widget? peek = committing
                    ? null
                    : _peekFor(context, offset: dragDx);
                return Stack(
                  children: <Widget>[
                    // 拖动中露出的"下一页"预览(提交后由新会话视图接管)。
                    if (peek != null)
                      Positioned.fill(
                        child: RepaintBoundary(child: peek),
                      ),
                    // 当前会话(拖动时跟手平移)。RepaintBoundary 让平移只动图层，
                    // 不重画整页内容。
                    Positioned.fill(
                      child: Transform.translate(
                        offset: Offset(viewDx, 0),
                        child: RepaintBoundary(child: currentView),
                      ),
                    ),
                    // 退场中的旧会话:滑出或淡出,期间不接收点击。
                    if (_outgoingView != null)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Opacity(
                            opacity: _outgoingMode == _OutgoingMode.fade
                                ? 1 - _settleT
                                : 1,
                            child: Transform.translate(
                              offset: Offset(
                                _outgoingMode == _OutgoingMode.slide
                                    ? _animFrom + (_animTo - _animFrom) * _settleT
                                    : 0,
                                0,
                              ),
                              child: RepaintBoundary(child: _outgoingView!),
                            ),
                          ),
                        ),
                      ),
                    if (showSidebar)
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        child: RepaintBoundary(
                          child: ChatQuickSidebar(
                            controller: widget.controller,
                            currentConversationId: _conversationId,
                            onSelectConversation: _openConversation,
                            width: inset,
                            collapsed: _sidebarCollapsed,
                            onToggleCollapsed: _toggleSidebar,
                          ),
                        ),
                      ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}
/// 只在**横向明显占优**时才接受拖动的手势识别器。
///
/// Flutter 自带的 [HorizontalDragGestureRecognizer] 只看横向位移:手指
/// 上下滚动列表时,只要横向漂移超过命中容差,它就会把手势抢走 ——
/// 于是"上下滑动有时会触发左右切换"。这里先比方向:
/// * 横向位移 ≥ 纵向的 [_dominance] 倍 ⇒ 判定为横滑,交给父类竞争;
/// * 纵向已经超过命中容差 ⇒ 直接退出,把手势让给列表滚动。
///
/// 未判定前不参与(不把位移喂给父类),避免它在方向未明时就接受。
class _HorizontalDominantDragRecognizer
    extends HorizontalDragGestureRecognizer {
  _HorizontalDominantDragRecognizer({super.debugOwner});

  /// 横向位移要达到纵向的多少倍才算横滑。
  static const double _dominance = 1.6;

  Offset _origin = Offset.zero;
  bool _decided = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _origin = event.position;
    _decided = false;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (!_decided && event is PointerMoveEvent) {
      final Offset delta = event.position - _origin;
      if (delta.dx.abs() >= delta.dy.abs() * _dominance) {
        _decided = true; // 判定为横滑:开始交给父类累积并竞争
      } else if (delta.dy.abs() > kTouchSlop) {
        _decided = true; // 纵向已明确:退出,让列表滚
        resolve(GestureDisposition.rejected);
        return;
      } else {
        return; // 方向未明:先不参与
      }
    }
    super.handleEvent(event);
  }
}
class ChatConversationView extends StatefulWidget {
  const ChatConversationView({
    super.key,
    required this.controller,
    required this.conversationId,
    this.isGroup = false,
    this.contentLeftInset = 0,
    this.onSwipeStart,
    this.onSwipeUpdate,
    this.onSwipeEnd,
  });

  final AppController controller;
  final String conversationId;
  final bool isGroup;

  /// 左侧留给「快速切换侧栏」的宽度:标题栏与聊天内容整体右移这么多,
  /// 但**背景立绘仍然铺满整宽** —— 于是侧栏浮层底下也是这张立绘,
  /// 磨砂透出来就与聊天区连成一片。
  final double contentLeftInset;

  /// 消息区横向拖动开始(为空表示不启用左右滑动)。
  ///
  /// 手势**只覆盖消息区**:标题栏与输入框不参与 —— 否则在输入框里
  /// 横向拖动选字会被误判成"切换角色"。
  final VoidCallback? onSwipeStart;

  /// 横向拖动中:转发本次的横向位移(跟手平移与预览由外层决定)。
  final ValueChanged<double>? onSwipeUpdate;

  /// 横向拖动结束(松手):由外层决定提交切换还是弹回原位。
  final VoidCallback? onSwipeEnd;

  @override
  State<ChatConversationView> createState() => _ChatConversationViewState();
}

class _ChatConversationViewState extends State<ChatConversationView>
    with
        WidgetsBindingObserver,
        ChatStateMixin,
        ChatUiHelpers,
        ChatSearchHelpers,
        ChatPayloadBuilders,
        ChatSummaryHelpers,
        ChatStreamHandlers,
        ChatActions,
        ChatActionsSend,
        ChatActionsInspiration,
        ChatActionsSnapshots,
        ChatActionsMedia,
        ChatActionsSummaryUi {
  /// 右侧「角色速调」抽屉的 Scaffold 把手（顶栏按钮要靠它 openEndDrawer）。
  final GlobalKey<ScaffoldState> _settingsDrawerKey = GlobalKey<ScaffoldState>();

  // 沉浸模式：隐藏顶栏与底部输入岛，纯享全屏立绘与对话
  bool _immersiveUiHidden = false;

  // 动态自适应滚动：向上翻看历史记录时临时展开为全屏
  bool _dynamicIsFullScreen = false;

  // 缓存回调函数避免重建
  late final _TokenCountCallback _tokenCountCallback = _TokenCountCallback(
    counter: _tokenCounter,
    getModel: () => widget.controller.settings.selectedModel,
  );

  @override
  Future<void> _ensureOpeningMessage() async {
    if (_isGroup) {
      return;
    }
    if (_conversation.messages.isNotEmpty) {
      return;
    }
    final TA? ta = _ta;
    if (ta == null || ta.opening.trim().isEmpty) {
      return;
    }
    final ConversationMessage opening = ConversationMessage(
      id: newId(),
      role: 'assistant',
      text: ta.opening.trim(),
      timestamp: DateTime.now().millisecondsSinceEpoch,
      speakerTaId: ta.id,
    );
    _conversation = _conversation.copyWith(
      messages: <ConversationMessage>[opening],
    );
    await widget.controller.upsertConversation(_conversation);
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  @override
  Future<void> _loadAccent() async {
    final s = widget.controller.settings;
    // 自定义模式：直接使用用户指定颜色，跳过角色卡取色。
    if (s.accentMode == 'custom' && s.customAccentColor != null) {
      if (mounted) {
        setState(() => _accent = Color(s.customAccentColor!));
      }
      return;
    }

    final TA? ta = _ta;
    // 自动模式下强调色跟随角色卡图片：优先用当前显示的背景图，否则依次回退到
    // 方形头像 / 竖屏图 / 横屏图，取第一张存在的图片，确保只要有角色卡图片就能取色。
    final bool useLandscape =
        MediaQuery.of(context).size.width >= MediaQuery.of(context).size.height;
    final String customBgRef = widget.controller.settings.chatBackgroundRef;
    final List<String?> candidates = <String?>[
      if (customBgRef.isNotEmpty) customBgRef,
      if (_conversation.backgroundMode == 'image')
        ta?.images[useLandscape ? 'landscape' : 'portrait'],
      ta?.images['square'],
      ta?.images['portrait'],
      ta?.images['landscape'],
    ];
    String? ref;
    for (final String? candidate in candidates) {
      if (candidate != null &&
          candidate.isNotEmpty &&
          await ImageStorage.instance.readBytes(candidate) != null) {
        ref = candidate;
        break;
      }
    }
    if (ref == null) {
      if (mounted) {
        setState(() => _accent = null);
      }
      return;
    }

    try {
      // 提取图片主色调（用 dart:ui 按 64x64 解码，避免在后台 isolate 里
      // 走 ImageProvider 触发 PaintingBinding 未初始化的问题）
      final Color? dominantColor = await _extractDominantColor(ref);

      if (!mounted || dominantColor == null) {
        return;
      }
      setState(() {
        _accent = dominantColor;
      });
    } catch (e) {
      debugPrint('Failed to load accent color: $e');
    }
  }

  @override
  void _scrollToBottom() {
    if (_dynamicIsFullScreen) {
      setState(() => _dynamicIsFullScreen = false);
    }
    _chatController.scrollToBottom();
  }

  /// 统计当前上下文（所有消息型气泡）占用的 token 总数。
  /// 仅当仪表盘开启时调用；[ChatTokenCounter] 自带缓存，文本不变时不重复编码。
  int _countContextTokens() {
    final String model = widget.controller.settings.selectedModel;
    int total = 0;
    for (final ConversationMessage m in _conversation.messages) {
      if (m.kind != 'message') {
        continue;
      }
      total += _tokenCounter.countTokens(
        model: model,
        messageId: m.id,
        text: m.text,
      );
    }
    return total;
  }

  TA? _lastAssistantSpeaker() {
    for (int i = _conversation.messages.length - 1; i >= 0; i--) {
      final ConversationMessage message = _conversation.messages[i];
      if (message.kind != 'message' || message.role != 'assistant') {
        continue;
      }
      final String? taId = message.speakerTaId;
      if (taId != null && taId.isNotEmpty) {
        return widget.controller.getTaById(taId);
      }
      return _activeTa;
    }
    return null;
  }

  Widget _buildGroupBackground(bool useLandscape) {
    final TA? speaker = _lastAssistantSpeaker();
    final String? path = useLandscape
        ? speaker?.images['landscape']
        : speaker?.images['portrait'];
    final ImageProvider? image = path != null ? _getCachedImage(path) : null;
    final bool hasImage = image != null;

    final Widget child = hasImage
        ? Image(
            image: image,
            key: ValueKey<String>('ta:$path'),
            fit: BoxFit.cover,
          )
        : LayoutBuilder(
            key: const ValueKey<String>('group-avatar'),
            builder: (BuildContext context, BoxConstraints constraints) {
              final double size = constraints.maxWidth < constraints.maxHeight
                  ? constraints.maxWidth
                  : constraints.maxHeight;
              return Center(
                child: GroupAvatar(
                  tas: _memberTas,
                  size: size * 0.72,
                  radius: 18,
                ),
              );
            },
          );
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: child,
    );
  }

  Future<void> _showMemberPicker() async {
    if (!_isGroup) {
      return;
    }
    final List<TA> allTas = widget.controller.activeTas;
    final List<TA> candidates = allTas
        .where((TA t) => !_memberTaIds.contains(t.id))
        .toList();
    if (candidates.isEmpty) {
      if (!mounted) {
        return;
      }
      showSnack(context, '没有可添加的TA了。');
      return;
    }
    final Set<String> selected = <String>{};
    final List<String>? updated = await showDialog<List<String>>(
      context: context,
      builder: (BuildContext context) {
        return Theme(
          data: _accentTheme,
          child: StatefulBuilder(
            builder:
                (
                  BuildContext context,
                  void Function(void Function()) setDialogState,
                ) {
                  return AlertDialog(
                    title: const FitText('添加群成员'),
                    content: SizedBox(
                      width: double.maxFinite,
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: candidates.length,
                        itemBuilder: (BuildContext context, int index) {
                          final TA ta = candidates[index];
                          final bool checked = selected.contains(ta.id);
                          return CheckboxListTile(
                            value: checked,
                            onChanged: (bool? value) {
                              setDialogState(() {
                                if (value == true) {
                                  selected.add(ta.id);
                                } else {
                                  selected.remove(ta.id);
                                }
                              });
                            },
                            title: FitText(ta.name.isEmpty ? '未命名TA' : ta.name),
                          );
                        },
                      ),
                    ),
                    actions: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const FitText('取消'),
                      ),
                      FilledButton(
                        onPressed: selected.isEmpty
                            ? null
                            : () =>
                                  Navigator.of(context).pop(selected.toList()),
                        child: const FitText('添加'),
                      ),
                    ],
                  );
                },
          ),
        );
      },
    );
    if (updated == null || updated.isEmpty) {
      return;
    }
    final List<String> merged = <String>[
      ..._memberTaIds,
      ...updated.where((String id) => !_memberTaIds.contains(id)),
    ];
    _conversation = _conversation.copyWith(memberTaIds: merged);
    await widget.controller.upsertGroupConversation(_conversation);
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  /// 「剧情时间」面板：设定故事里现在几点，或快速前后跳。
  Future<void> _openStoryTimeSheet() async {
    final DateTime current = _conversation.storyTime ?? DateTime.now();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) => StoryTimeSheet(
        initial: current,
        onApply: (DateTime next) async {
          _conversation = _conversation.copyWith(storyTime: next);
          await widget.controller.upsertConversation(_conversation);
        },
      ),
    );
    if (mounted) setState(() {});
  }
  /// 记忆钉管理：这些事实每轮都会附在系统提示末尾。
  Future<void> _openPinsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
        ),
        child: PinsSheet(
          initial: _conversation.pins,
          onChange: (List<String> next) async {
            _conversation = _conversation.copyWith(pins: next);
            await widget.controller.upsertConversation(_conversation);
            if (mounted) setState(() {});
          },
        ),
      ),
    );
  }

  ImageProvider? _avatarForTa(TA ta) {
    final String? path = ta.images['square'];
    if (path == null || path.isEmpty) {
      return null;
    }
    return _getCachedImage(path);
  }

  /// 根据 speakerTaId 解析消息气泡头像（群聊/单聊通用，无头像返回 null）。
  ImageProvider? _avatarForSpeakerTa(String? taId) {
    final TA? ta = widget.controller.getTaById(taId ?? '');
    return ta == null ? null : _avatarForTa(ta);
  }


  /// 顶栏副标题：世界名 · 剧情时间（没设过剧情时间就用真实时间）。
  String _appBarSubtitle() {
    final List<String> parts = <String>[];
    final String world = (_world?.name ?? '').trim();
    if (world.isNotEmpty) parts.add(world);
    final DateTime t = _conversation.storyTime ?? DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    parts.add('${two(t.hour)}:${two(t.minute)}');
    return parts.join(' · ');
  }

  Widget _buildSpeakerBar(
    Color primaryContainer,
    Color surfaceContainerHighest,
    TextTheme textTheme,
  ) {
    if (!_isGroup) {
      return const SizedBox.shrink();
    }
    final List<TA> tas = _memberTas;
    if (tas.isEmpty) {
      return const SizedBox.shrink();
    }
    // 群聊发言条：和输入栏同一套玻璃语言，别再是平面色块。
    return LiquidGlass(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      borderRadius: BorderRadius.zero,
      tint: Theme.of(context).colorScheme.primary,
      intensity: 0.9,
      fill: surfaceContainerHighest.withValues(alpha: 0.88),
      child: Row(
        children: <Widget>[
          const FitText('发言控制'),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 56,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: tas.length,
                separatorBuilder: (_, int index) => const SizedBox(width: 8),
                itemBuilder: (BuildContext context, int index) {
                  final TA ta = tas[index];
                  final bool active = ta.id == _activeTaId;
                  final ImageProvider? avatar = _avatarForTa(ta);
                  return GestureDetector(
                    onTap: () => _triggerTaReply(ta),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: active
                              ? primaryContainer
                              : surfaceContainerHighest,
                          foregroundImage: avatar,
                          child: avatar == null
                              ? FitText(
                                  ta.name.isNotEmpty ? ta.name[0] : '?',
                                  style: textTheme.labelMedium,
                                )
                              : null,
                        ),
                        const SizedBox(height: 2),
                        SizedBox(
                          width: 56,
                          child: FitText(
                            ta.name.isEmpty ? '未命名' : ta.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: textTheme.labelSmall,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          IconButton(
            onPressed: _showMemberPicker,
            tooltip: '添加成员',
            icon: const Icon(Icons.person_add_alt_1_outlined),
          ),
        ],
      ),
    );
  }

  // 横向拖动只做"转发":跟手平移、下一页预览、提交还是弹回,都由外层
  // (聊天页壳)决定 —— 只有它知道"下一个角色是谁、固定在哪个会话"。
  void _onSwipeStart(DragStartDetails details) => widget.onSwipeStart?.call();

  void _onSwipeUpdate(DragUpdateDetails details) =>
      widget.onSwipeUpdate?.call(details.delta.dx);

  void _onSwipeEnd(DragEndDetails details) => widget.onSwipeEnd?.call();

  /// 只有背景图 / 半屏聊天才需要把消息列表上下边缘淡出（露出后面的立绘）。
  ///
  /// 纯色背景时套 ShaderMask 是无谓开销：它会让整块列表走离屏合成，
  /// 滚动时每帧都要重跑一次遮罩，是长列表滚动发涩的常见来源。
  Widget _maybeMaskedList({
    required bool mask,
    required bool halfScreen,
    required Widget child,
  }) {
    if (!mask) {
      return child;
    }
    return ShaderMask(
      shaderCallback: (Rect bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const <Color>[
          Colors.transparent,
          Colors.black,
          Colors.black,
          Colors.transparent,
        ],
        stops: halfScreen
            ? const <double>[0.0, 0.05, 0.97, 1.0]
            : const <double>[0.0, 0.03, 0.97, 1.0],
      ).createShader(bounds),
      blendMode: BlendMode.dstIn,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    // 缓存 Theme 数据避免重复查找
    final ThemeData theme = Theme.of(context);
    final ColorScheme colorScheme = theme.colorScheme;
    final TextTheme textTheme = theme.textTheme;
    final Size screenSize = MediaQuery.sizeOf(context);

    final TA? ta = _ta;
    final Color schemeColor = _accent ?? colorScheme.primary;
    // 对话框透明度：0~100，乘入用户/助手气泡的 alpha，实现气泡透出背景。
    final double bubbleOpacity =
        widget.controller.settings.chatBubbleOpacity.clamp(0, 100) / 100;
    // 用户气泡保持偏淡层次（基准 0.5），并随滑块线性变化，0 时完全透明。
    final Color userBubble = schemeColor.withValues(alpha: 0.34 * bubbleOpacity);
    // 助手气泡：玻璃化——不再用不透明的 surfaceContainerHighest，
    // 改成「深色画布 + 一点白」的磨砂底，配合 1px 玻璃描边，
    // 与全局玻璃语言一致，同时仍能压住背后的背景图保证可读性。
    final Color assistantBubble = Color.lerp(
      AppSurfaces.canvasDark,
      const Color(0xFFFFFFFF),
      0.055,
    )!.withValues(alpha: 0.58 * bubbleOpacity);
    // 半屏聊天：聊天记录只显示在页面下半部分，上半部分留空查看背景。
    final bool halfScreenChat = widget.controller.settings.halfScreenChat;
    final bool dynamicHalfScreen =
        halfScreenChat && widget.controller.settings.dynamicHalfScreen;
    // 当开启自适应滚动且正在向上查看历史记录时，动态变为全屏模式
    final bool isHalfScreenActive =
        halfScreenChat && (!dynamicHalfScreen || !_dynamicIsFullScreen);

    final bool useLandscape = screenSize.width >= screenSize.height;
    // 图源：聊天页永远是「这张卡自己的立绘」（横屏 landscape / 竖屏 portrait）。
    // 设置里的应用背景图只给其他页面当画布 —— 它由 AppBackdrop 铺在最底层，
    // 不进聊天页来盖掉角色卡。只有这张卡一张立绘都没有时，才拿它兜底，
    // 免得聊天页空着。
    final String? taBgRef =
        useLandscape ? ta?.images['landscape'] : ta?.images['portrait'];
    final bool hasTaBg = taBgRef != null && taBgRef.isNotEmpty;
    final String customBgRef = widget.controller.settings.chatBackgroundRef;
    final bool useCustomBg = !hasTaBg && customBgRef.isNotEmpty;
    final String? bgPath = hasTaBg ? taBgRef : (useCustomBg ? customBgRef : null);
    final bool useImageBg =
        _conversation.backgroundMode == 'image' &&
        (hasTaBg || useCustomBg || (_isGroup));
    final String searchQuery = _searchController.text.trim();
    final List<int> searchMatches = _searching && searchQuery.isNotEmpty
        ? _computeSearchMatches(searchQuery)
        : <int>[];

    final bool isExtendBehind = useImageBg || halfScreenChat;

    // 背景层与前景分开:背景铺满整宽(侧栏浮层底下也要有角色立绘),
    // 而 Scaffold 整体按侧栏宽度内缩 —— 于是它的所有"家具"(底部提示条、
    // 悬浮按钮、底部弹层)都跟着让位,不会被侧栏压住。
    return Stack(
      children: <Widget>[
        // 应用背景（MaterialApp.builder 里的 AppBackdrop）已经垫在最底下，这里
        // 只压暗一点保证正文对比度；压成全不透明就等于把背景图挡住了。
        Positioned.fill(
          child: ColoredBox(color: colorScheme.surface.withValues(alpha: 0.42)),
        ),
        if (useImageBg)
          Positioned.fill(
            child: (_isGroup && !hasTaBg && !useCustomBg)
                ? _buildGroupBackground(useLandscape)
                : (() {
                    final String bg = bgPath!;
                    final ImageProvider? image = _getCachedImage(bg);
                    if (image == null) return const SizedBox.shrink();
                    // GIF 动态背景：支持暂停第一帧 / 继续播放（状态随会话）。
                    // 静态立绘走普通 Image。
                    return AnimatedBackground(
                      image: image,
                      path: bg,
                      animate: _conversation.bgmAnimated,
                    );
                  })(),
          ),
        if (useImageBg)
          Positioned.fill(
            child: Builder(
              builder: (BuildContext context) {
                final double baseAlpha =
                    widget.controller.settings.chatMaskStrength / 100.0;
                final Color maskColor = colorScheme.surface.withValues(
                  alpha: baseAlpha,
                );
                final Color softMaskColor = colorScheme.surface.withValues(
                  alpha: baseAlpha * 0.20,
                );
                final Color halfMaskColor = colorScheme.surface.withValues(
                  alpha: baseAlpha * 0.60,
                );
                final Color clearColor = colorScheme.surface.withValues(
                  alpha: 0.0,
                );

                return AnimatedContainer(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeInOutCubic,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isHalfScreenActive
                          ? <Color>[
                              clearColor,
                              clearColor,
                              softMaskColor,
                              halfMaskColor,
                              maskColor,
                            ]
                          : <Color>[
                              maskColor,
                              maskColor,
                              maskColor,
                              maskColor,
                              maskColor,
                            ],
                      stops: const <double>[0.0, 0.32, 0.44, 0.60, 1.0],
                    ),
                  ),
                );
              },
            ),
          ),
        Positioned.fill(
          left: widget.contentLeftInset,
          child: Scaffold(
            key: _settingsDrawerKey,
            // 右侧「角色速调」：改人设、换音色、切思考，都不离开这段对话。
            // 禁用边缘拖拽 —— 聊天区已经有左右滑动切角色，再加边缘手势会抢。
            endDrawerEnableOpenDragGesture: false,
            endDrawer: ChatSettingsDrawer(
              controller: widget.controller,
              conversationId: _conversation.id,
            ),
            backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: isExtendBehind,
      appBar: PreferredSize(
        preferredSize: _immersiveUiHidden
            ? Size.zero
            : const Size.fromHeight(kToolbarHeight),
        child: AnimatedOpacity(
          opacity: _immersiveUiHidden ? 0.0 : 1.0,
          duration: const Duration(milliseconds: 200),
          child: _immersiveUiHidden
              ? const SizedBox.shrink()
              : ChatAppBar(
                  transparentBackground: isExtendBehind,
                  subtitle: _appBarSubtitle(),
                  searching: _searching,
                  searchController: _searchController,
                  searchMatchIndex: _searchMatchIndex,
                  searchMatchesCount: searchMatches.length,
                  onSearchChanged: _updateSearch,
                  onNavigateMatch: _navigateMatch,
                  onToggleSearch: _toggleSearch,
                  onScrollToBottom: _scrollToBottom,
                  onOpenSettings: () =>
                      _settingsDrawerKey.currentState?.openEndDrawer(),
                  onToggleBackground: _toggleBackground,
                  onToggleBgm: _toggleBgm,
                  bgmEnabled: _bgmEnabled,
                  showBgmOption:
                      !_isGroup && (_ta?.musicPath?.isNotEmpty ?? false),
                  onToggleBgmAnimation: _toggleBgmAnimation,
                  bgmAnimated: _conversation.bgmAnimated,
                  showBgmAnimationOption: _bgmIsGif,
                  rangeSummaryInProgress: _rangeSummaryInProgress,
                  summaryInProgress: _summaryInProgress,
                  showTokenCounts: _showTokenCounts,
                  onRangeSummary: _summarizeRecentRange,
                  onForceSummary: _forceSummaryPrompt,
      onCompactContext: () => compactContextNow(),
                  onToggleTokens: () =>
                      setState(() => _showTokenCounts = !_showTokenCounts),
                  onManageSnapshots: _manageSnapshots,
                  onExport: _exportCurrentConversation,
                  onExportMarkdown: _exportCurrentConversationMarkdown,
                  onExportEpub: _exportCurrentConversationEpub,
                  onOpenStoryTime: _openStoryTimeSheet,
                  onIntroduceEvent: _introduceEvent,
                  onOpenPins: _openPinsSheet,
                  backgroundMode: _conversation.backgroundMode,
                  ta: ta,
                  titleOverride: _isGroup
                      ? (_conversation.groupName.trim().isNotEmpty
                            ? _conversation.groupName.trim()
                            : '群聊')
                      : null,
                ),
        ),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          if (_immersiveUiHidden) {
            setState(() => _immersiveUiHidden = false);
          } else {
            FocusManager.instance.primaryFocus?.unfocus();
          }
        },
        child: Stack(
          children: <Widget>[
            TutorialFirstRun(
              topic: widget.isGroup ? TutorialService.group : TutorialService.chat,
            ),
            SafeArea(
              top: isExtendBehind && !_immersiveUiHidden,
              bottom: false,
              child: Column(
                children: <Widget>[
                  if (!_immersiveUiHidden)
                    _buildSpeakerBar(
                      colorScheme.primaryContainer,
                      colorScheme.surfaceContainerHighest,
                      textTheme,
                    ),
                  Expanded(
                    // 用自定义识别器而不是 GestureDetector:必须"横向明显
                    // 占优"才接管手势,否则上下滚动会被误判成左右切换。
                    // deferToChild:只有落在消息区(列表)上的拖动才算。
                    child: RawGestureDetector(
                      behavior: HitTestBehavior.deferToChild,
                      gestures: <Type, GestureRecognizerFactory>{
                        _HorizontalDominantDragRecognizer:
                            GestureRecognizerFactoryWithHandlers<
                              _HorizontalDominantDragRecognizer
                            >(
                              () => _HorizontalDominantDragRecognizer(
                                debugOwner: this,
                              ),
                              (_HorizontalDominantDragRecognizer instance) {
                                instance
                                  ..onStart = widget.onSwipeStart == null
                                      ? null
                                      : _onSwipeStart
                                  ..onUpdate = widget.onSwipeUpdate == null
                                      ? null
                                      : _onSwipeUpdate
                                  ..onEnd = widget.onSwipeEnd == null
                                      ? null
                                      : _onSwipeEnd;
                              },
                            ),
                      },
                      child: Listener(
                        onPointerSignal: (PointerSignalEvent event) {
                        if (!dynamicHalfScreen) {
                          return;
                        }
                        if (event is PointerScrollEvent) {
                          // 鼠标滚轮向上滚动（dy < -3，向上翻看历史记录）：展开为全屏
                          if (event.scrollDelta.dy < -3) {
                            if (!_dynamicIsFullScreen) {
                              setState(() => _dynamicIsFullScreen = true);
                            }
                          } else if (event.scrollDelta.dy > 3) {
                            // 鼠标滚轮向下滚动（dy > 3，向最新消息方向回滚）：中途即刻收敛为半屏
                            if (_dynamicIsFullScreen) {
                              setState(() => _dynamicIsFullScreen = false);
                            }
                          }
                        }
                      },
                      child: Column(
                        children: <Widget>[
                          if (halfScreenChat)
                            AnimatedCrossFade(
                              firstChild: SizedBox(
                                height:
                                    (screenSize.height - kToolbarHeight - 120) *
                                    0.45,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    setState(() {
                                      _immersiveUiHidden = !_immersiveUiHidden;
                                      if (_immersiveUiHidden) {
                                        FocusManager.instance.primaryFocus
                                            ?.unfocus();
                                      }
                                    });
                                  },
                                  child: Container(color: Colors.transparent),
                                ),
                              ),
                              secondChild: const SizedBox.shrink(),
                              crossFadeState: isHalfScreenActive
                                  ? CrossFadeState.showFirst
                                  : CrossFadeState.showSecond,
                              duration: const Duration(milliseconds: 320),
                              sizeCurve: Curves.easeInOutCubic,
                            ),
                          Expanded(
                            child: NotificationListener<ScrollNotification>(
                              onNotification:
                                  (ScrollNotification notification) {
                                    if (!dynamicHalfScreen) {
                                      return false;
                                    }
                                    final ScrollMetrics metrics =
                                        notification.metrics;
                                    final bool isNearBottom =
                                        metrics.pixels >=
                                        metrics.maxScrollExtent - 24;

                                    if (isNearBottom) {
                                      // 滚动到达底部：自动收敛为半屏
                                      if (_dynamicIsFullScreen) {
                                        setState(
                                          () => _dynamicIsFullScreen = false,
                                        );
                                      }
                                    } else if (notification
                                        is ScrollUpdateNotification) {
                                      final double? delta =
                                          notification.scrollDelta;
                                      if (delta != null) {
                                        if (delta < -3) {
                                          // 向上滚动（翻看上方历史记录，含鼠标滚轮与手势）：自动展开为全屏
                                          if (!_dynamicIsFullScreen &&
                                              metrics.pixels > 16) {
                                            setState(
                                              () => _dynamicIsFullScreen = true,
                                            );
                                          }
                                        } else if (delta > 3) {
                                          // 向下滚动（向最新消息方向回滚）：中途即刻收敛为半屏
                                          if (_dynamicIsFullScreen) {
                                            setState(
                                              () =>
                                                  _dynamicIsFullScreen = false,
                                            );
                                          }
                                        }
                                      }
                                    } else if (notification
                                        is UserScrollNotification) {
                                      if (notification.direction ==
                                          ScrollDirection.forward) {
                                        // 触摸手势从上往下滑动（向上翻看历史记录）：自动展开为全屏
                                        if (!_dynamicIsFullScreen &&
                                            metrics.pixels > 16) {
                                          setState(
                                            () => _dynamicIsFullScreen = true,
                                          );
                                        }
                                      } else if (notification.direction ==
                                          ScrollDirection.reverse) {
                                        // 触摸手势从下往上滑动（向最新消息方向回滚）：中途即刻收敛为半屏
                                        if (_dynamicIsFullScreen) {
                                          setState(
                                            () => _dynamicIsFullScreen = false,
                                          );
                                        }
                                      }
                                    }
                                    return false;
                                  },
                              child: _maybeMaskedList(
                                mask: isExtendBehind,
                                halfScreen: isHalfScreenActive,
                                child: AppContentFrame(
                                  child: ChatMessageList(
                                    conversation: _conversation,
                                    scrollController: _scrollController,
                                    messageKeys: _messageKeys,
                                    userBubble: userBubble,
                                    assistantBubble: assistantBubble,
                                    showTokenCounts: _showTokenCounts,
                                    searchQuery: searchQuery,
                                    thoughtsByMessageId: _thoughtsByMessageId,
                                    tokenCountForMessage:
                                        _tokenCountCallback.call,
                                    summaryById: _summaryById,
                                    onStartSummary: _startSummaryFromPrompt,
                                    onDismissSummary: _dismissSummaryPrompt,
                                    onShowMessageMenu: _showMessageMenu,
                                    summaryInProgress: _summaryInProgress,
                                    showSpeakerLabels: _isGroup,
                                    taNameForId: (String? id) => widget
                                        .controller
                                        .getTaById(id ?? '')
                                        ?.name,
                                    visibleThoughtMessageIds:
                                        _visibleThoughtMessageIds,
                                    ttsEnabled:
                                        widget.controller.settings.ttsEnabled ||
                                            CloudTtsService.instance.enabled ||
                                            CloudTtsService.instance.directMode,
                                    ttsGlobalSeed: widget
                                        .controller
                                        .settings
                                        .ttsGlobalSeed,
                                    voiceSeedForTa: (String? id) => widget
                                        .controller
                                        .getTaById(id ?? '')
                                        ?.voiceSeed,
                                    ttsQuoteOnly:
                                        widget.controller.settings.ttsQuoteOnly,
                                    showMessageAvatar: widget
                                        .controller
                                        .settings
                                        .showMessageAvatar,
                                    showMessageRetry: widget
                                        .controller
                                        .settings
                                        .showMessageRetry,
                                    showMessageCopy: widget
                                        .controller
                                        .settings
                                        .showMessageCopy,
                                    showMessageContinue: widget
                                        .controller
                                        .settings
                                        .showMessageContinue,
                                    avatarForMessage: _avatarForSpeakerTa,
                                    onRetryMessage: _retryLastAssistant,
                                    onCycleVariant: _cycleVariant,
                                    onCopyMessage: (String text) {
                                      Clipboard.setData(
                                        ClipboardData(text: text),
                                      );
                                      if (mounted) {
                                        showSnack(
                                          context,
                                          '已复制到剪贴板',
                                          behavior: SnackBarBehavior.floating,
                                        );
                                      }
                                    },
                                    onContinueMessage: _continueFromContext,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      ),
                    ),
                  ),
                  if (_sending)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: assistantBubble,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const FitText('对方正在输入...'),
                        ),
                      ),
                    ),
                  if (_summaryInProgress)
                    AppContentFrame(
                      child: _SummaryProgressBar(
                        onCancel: _cancelSummary,
                        color: colorScheme.surfaceContainerHigh,
                        borderColor: colorScheme.outlineVariant,
                      ),
                    ),
                  AppContentFrame(
                    child: AnimatedCrossFade(
                      firstChild: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (widget.controller.settings.showTokenDashboard)
                            _TokenDashboard(
                              usedTokens: _countContextTokens(),
                              budgetTokens:
                                  widget.controller.settings.maxContextTokens,
                              accent: schemeColor,
                            ),
                          Theme(
                            data: _accentTheme,
                            child: ChatInputBar(
                              controller: widget.controller,
                              inputController: _inputController,
                              inputFocusNode: _inputFocusNode,
                              sending: _sending,
                              inspirationInProgress: _inspirationInProgress,
                              onSend: _send,
                              onStopGeneration: requestStopGeneration,
                              onPickImage: _pickAndSendImage,
              onStartInspiration: _startInspiration,
                              quickReplies:
                                  widget.controller.settings.quickReplies,
                              onQuickReply: _handleQuickReply,
                              halfScreen: isExtendBehind,
                              groupMembers: _isGroup ? _memberTas : const <TA>[],
                            ),
                          ),
                        ],
                      ),
                      secondChild: const SizedBox.shrink(),
                      crossFadeState: _immersiveUiHidden
                          ? CrossFadeState.showSecond
                          : CrossFadeState.showFirst,
                      duration: const Duration(milliseconds: 200),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
          ),
        ),
      ],
    );
  }
}

// 提取图片主色调。使用 dart:ui 的 instantiateImageCodec 按 64x64 解码并交给
// PaletteGenerator.fromImage 计算，避免像 fromImageProvider 那样依赖
// PaintingBinding（在后台 isolate 里会报「Binding has not yet been initialized」）。
Future<Color?> _extractDominantColor(String ref) async {
  try {
    final Uint8List? bytes = await ImageStorage.instance.readBytes(ref);
    if (bytes == null) {
      return null;
    }
    // 解码时直接缩放到 64x64，既快又不阻塞 UI（单帧、小尺寸）。
    final ui.Codec codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 64,
      targetHeight: 64,
    );
    final ui.FrameInfo frame = await codec.getNextFrame();
    final ui.Image image = frame.image;
    final PaletteGenerator palette = await PaletteGenerator.fromImage(
      image,
      maximumColorCount: 4, // 减少颜色数量
    );
    final Color? color = palette.dominantColor?.color;
    image.dispose();
    codec.dispose();
    return color;
  } catch (e) {
    return null;
  }
}

// 缓存 token 计数回调
class _TokenCountCallback {
  _TokenCountCallback({required this.counter, required this.getModel});

  final ChatTokenCounter counter;
  final String Function() getModel;

  int call(String messageId, String text) {
    return counter.countTokens(
      model: getModel(),
      messageId: messageId,
      text: text,
    );
  }
}

// 上下文 Token 实时仪表盘：显示当前上下文占用与预算。
class _TokenDashboard extends StatelessWidget {
  const _TokenDashboard({
    required this.usedTokens,
    required this.budgetTokens,
    required this.accent,
  });

  final int usedTokens;
  final int budgetTokens;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final double? ratio = budgetTokens > 0 ? usedTokens / budgetTokens : null;
    final bool over = ratio != null && ratio > 1.0;
    final Color barColor = over ? cs.error : accent;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                over ? Icons.warning_amber_rounded : Icons.data_usage,
                size: 14,
                color: over ? cs.error : cs.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: FitText(
                  budgetTokens > 0
                      ? '上下文 $usedTokens / $budgetTokens Tokens'
                      : '上下文 $usedTokens Tokens（未设预算）',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
          if (ratio != null) ...[
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: ratio.clamp(0.0, 1.0),
                minHeight: 4,
                color: barColor,
                backgroundColor: cs.surfaceContainerHighest,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// 独立的摘要进度条组件
class _SummaryProgressBar extends StatelessWidget {
  const _SummaryProgressBar({
    required this.onCancel,
    required this.color,
    required this.borderColor,
  });

  final VoidCallback onCancel;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Align(
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.auto_awesome, size: 16),
              const SizedBox(width: 4),
              const FitText('正在生成摘要...'),
              const SizedBox(width: 8),
              TextButton(onPressed: onCancel, child: const FitText('停止')),
            ],
          ),
        ),
      ),
    );
  }
}

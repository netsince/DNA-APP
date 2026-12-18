import 'dart:async';

import 'package:flutter/material.dart';

import 'package:dna/theme/tokens.dart';
import 'package:dna/widgets/shader_glass.dart';
import 'package:dna/services/feature_flags.dart';
import 'package:flutter/services.dart';

import '../../../../models/quick_reply.dart';
import '../../../../models/ta.dart';
import '../../../../services/speech_to_text_service.dart';
import '../../../../state/app_controller.dart';
import '../../../../utils/platform_capabilities.dart';
import '../../../../utils/ui_feedback.dart';
import 'package:dna/widgets/fit_text.dart';

class ChatInputBar extends StatefulWidget {
  const ChatInputBar({
    super.key,
    required this.controller,
    required this.inputController,
    required this.inputFocusNode,
    required this.sending,
    required this.inspirationInProgress,
    required this.onSend,
    required this.onStartInspiration,
    this.onPickImage,
    this.quickReplies = const <QuickReply>[],
    this.onQuickReply,
    this.onTap,
    this.onStopGeneration,
    this.halfScreen = false,
    this.groupMembers = const <TA>[],
  });

  final AppController controller;
  final TextEditingController inputController;
  final FocusNode inputFocusNode;
  final bool sending;
  final bool inspirationInProgress;
  final VoidCallback onSend;

  /// 「停止生成」回调。非空且 [sending] 为 true 时,发送按钮变为可点的停止按钮;
  /// 为 null 时保持旧行为(生成中仅显示转圈、不可点)。
  final VoidCallback? onStopGeneration;
  final Future<void> Function() onStartInspiration;

  /// 选图并发送（为空时不显示图片按钮）。
  final Future<void> Function()? onPickImage;

  /// 快速回复按钮列表（显示在输入栏上方）。
  final List<QuickReply> quickReplies;

  /// 点击某个快速回复按钮（尚未做宏替换，由上层处理并发送）。
  final ValueChanged<QuickReply>? onQuickReply;
  final VoidCallback? onTap;
  final bool halfScreen;

  /// 群聊成员：非空时显示 @ 按钮，选谁就 @ 谁（发送后只有被叫到的人回）。
  final List<TA> groupMembers;

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

/// 左括号 -> 右括号 映射，用于自动补全。
const Map<String, String> _openToClose = <String, String>{
  '(': ')',
  '[': ']',
  '{': '}',
  '「': '」',
  '【': '】',
  '『': '』',
  '"': '"',
  "'": "'",
};

/// 右括号 -> 左括号 映射，用于跳过已存在的右括号。
final Map<String, String> _closeToOpen =
    _openToClose.map((String k, String v) => MapEntry<String, String>(v, k));

class _ChatInputBarState extends State<ChatInputBar> {
  bool _hasInput = false;

  /// 最近一次点击「停止生成」的时刻,用于吞掉停止后同一手势跨重建
  /// 误触到发送键的竞态(见 [_sendSafe] 与 [_buildSendOrStopButton])。
  DateTime? _lastStopAt;

  /// 上一次文本与光标，用于推断本次插入的字符。
  String _prevText = '';
  TextSelection _prevSelection = const TextSelection.collapsed(offset: 0);

  /// 防止程序化修改文本时递归触发自动补全。
  bool _isAdjusting = false;

  /// 是否处于「语音输入模式」（隐藏普通输入栏，显示语音条）。
  bool _voiceMode = false;

  /// 是否正在聆听。
  bool _voiceListening = false;

  /// 点击停止后进入「待确认」状态：长条裂变为 修改 / 发送 / 取消。
  bool _voiceReview = false;

  /// 本次聆听是否由「长按」触发：
  /// 长按松开 = 直接发送；点击 = 再点一次停止并进入待确认。
  bool _enteredByLongPress = false;

  /// start() 正在进行中（防止重复触发导致并发 start）。
  bool _starting = false;

  /// 长按松开发生在 start() 完成之前时标记：start 完成后立即停止并发送。
  bool _pendingSend = false;

  /// 长按被系统中断且 start() 未完成时标记：start 完成后立即取消。
  bool _pendingCancel = false;

  /// 按下计时器：用于区分长按（>=180ms）与点击。
  Timer? _longPressTimer;

  /// 当前是否有指针按下未抬起。
  bool _pressActive = false;

  /// 本次按下是否已触发长按（计时器到点）。
  bool _longPressFired = false;

  /// 语音模式下的实时识别文本。
  String _transcript = '';

  /// 进入语音模式前输入框里已有的文字，发送时拼接到识别结果前。
  String _preRecordText = '';

  StreamSubscription<String>? _partialSub;

  @override
  void initState() {
    super.initState();
    _prevText = widget.inputController.text;
    _prevSelection = widget.inputController.selection;
    widget.inputController.addListener(_onInputChanged);
    // Web 端不支持离线语音输入：不初始化语音服务，避免触发原生调用。
    if (PlatformCapabilities.voiceInputSupported) {
      _partialSub = SpeechToTextService.instance.partial.listen(_onPartial);
    }
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    widget.inputController.removeListener(_onInputChanged);
    _partialSub?.cancel();
    super.dispose();
  }

  /// 当前选中的模型是否已下载就绪。
  bool get _voiceReady {
    // Android 用系统语音识别，不需要下载模型。
    if (PlatformCapabilities.voiceInputSupported) {
      return widget.controller.settings.voiceInputEnabled;
    }
    final String? p = widget.controller.settings.sherpaModelPath;
    return widget.controller.settings.sherpaModelReady &&
        p != null &&
        p.endsWith(widget.controller.settings.selectedVoiceModelId);
  }

  void _onInputChanged() {
    final bool hasText = widget.inputController.text.trim().isNotEmpty;
    if (hasText != _hasInput) {
      setState(() {
        _hasInput = hasText;
      });
    }
  }

  /// 语音识别实时结果：聆听中同步到语音条的识别文本。
  void _onPartial(String text) {
    if (!_voiceListening) {
      return;
    }
    if (mounted) {
      setState(() => _transcript = text);
    }
  }

  /// 自动补全括号：输入左括号时补上右括号并把光标置于中间；
  /// 输入右括号且其后已存在相同右括号时，直接跳过而不重复插入。
  void _onChanged(String value) {
    if (_isAdjusting) {
      _prevText = value;
      _prevSelection = widget.inputController.selection;
      return;
    }

    final TextEditingController controller = widget.inputController;
    final TextSelection prevSel = _prevSelection;
    final TextSelection curSel = controller.selection;

    // 仅处理「光标未选中、仅插入 1 个字符」的简单场景。
    if (prevSel.isCollapsed && value.length == _prevText.length + 1) {
      final int insertPos = prevSel.start;
      if (insertPos >= 0 && insertPos < value.length && curSel.isValid) {
        final String inserted = value[insertPos];

        final String? close = _openToClose[inserted];
        if (close != null) {
          _isAdjusting = true;
          final String newText = value.substring(0, curSel.start) +
              close +
              value.substring(curSel.start);
          controller.value = controller.value.copyWith(
            text: newText,
            selection: TextSelection.collapsed(offset: curSel.start),
          );
          _isAdjusting = false;
          _prevText = newText;
          _prevSelection = controller.selection;
          return;
        }

        final String? openFor = _closeToOpen[inserted];
        if (openFor != null &&
            curSel.start < value.length &&
            value[curSel.start] == inserted) {
          _isAdjusting = true;
          controller.value = controller.value.copyWith(
            selection: TextSelection.collapsed(offset: curSel.start + 1),
          );
          _isAdjusting = false;
          _prevText = value;
          _prevSelection = controller.selection;
          return;
        }
      }
    }

    _prevText = value;
    _prevSelection = curSel;
  }

  /// 回车键行为。true = 回车发送、Shift+回车换行；false = 回车换行、Shift+回车发送。
  bool get _enterToSend => widget.controller.settings.enterToSend;

  /// 处理回车键：根据 [enterToSend] 决定发送还是换行。
  ///
  /// `enter` 表示是否按下了 Shift（即 Enter 是否带 Shift 修饰）。
  void _handleEnter({required bool shift}) {
    final bool send = _enterToSend ? !shift : shift;
    if (send) {
      widget.onSend();
    } else {
      _insertNewline();
    }
  }

  /// 在光标处插入换行（回车换行模式用）。
  void _insertNewline() {
    final TextEditingController controller = widget.inputController;
    final TextSelection sel = controller.selection;
    if (!sel.isValid) return;
    final String text = controller.text;
    final int start = sel.start;
    final int end = sel.end;
    final String newText = text.replaceRange(start, end, '\n');
    controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + 1),
    );
    // 同步自动补全追踪，避免后续输入被误判。
    _prevText = newText;
    _prevSelection = controller.selection;
  }

  /// 文本输入框：通过 Shortcuts/Actions 处理回车与换行的键盘策略。
  ///
  /// [capsule] 为真：去掉描边与自定内边距，外观交给外层胶囊容器（输入岛）；
  /// 为假：什么都不指定，走当时的「默认输入框」样式（下划线、无填充），
  /// 即 0.2.0 的旧样式（由 [_buildClassicBar] 摘掉全局输入框样式后生效）。
  Widget _buildTextField({required bool capsule}) {
    return Shortcuts(
      shortcuts: <ShortcutActivator, Intent>{
        // 回车 / 小键盘回车（区分是否带 Shift）
        const SingleActivator(LogicalKeyboardKey.enter):
            const _EnterIntent(shift: false),
        const SingleActivator(LogicalKeyboardKey.numpadEnter):
            const _EnterIntent(shift: false),
        const SingleActivator(LogicalKeyboardKey.enter, shift: true):
            const _EnterIntent(shift: true),
        const SingleActivator(LogicalKeyboardKey.numpadEnter, shift: true):
            const _EnterIntent(shift: true),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _EnterIntent: CallbackAction<_EnterIntent>(
            onInvoke: (Intent intent) {
              final _EnterIntent e = intent as _EnterIntent;
              _handleEnter(shift: e.shift);
              // 返回非 null 表示已消费该事件，避免 TextField 再默认处理回车。
              return true;
            },
          ),
        },
        child: TextField(
          controller: widget.inputController,
          focusNode: widget.inputFocusNode,
          minLines: 1,
          maxLines: 4,
          onChanged: _onChanged,
          decoration: capsule
              ? const InputDecoration(
                  hintText: '输入消息...',
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                )
              : const InputDecoration(hintText: '输入消息...'),
          onTap: widget.onTap,
          textInputAction:
              _enterToSend ? TextInputAction.send : TextInputAction.newline,
        ),
      ),
    );
  }

  /// 在输入框末尾追加一对全角括号（），并把光标置于括号中间。
  void _insertParens() {
    final TextEditingController controller = widget.inputController;
    final String text = controller.text;
    final String newText = '$text（）';
    controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: text.length + 1),
    );
    // 同步自动补全的追踪状态，避免后续手动输入被误判为「插入左括号」而再次补全。
    _prevText = newText;
    _prevSelection = controller.selection;
    widget.inputFocusNode.requestFocus();
  }

  /// 添加括号按钮：始终显示（不受输入内容影响），由设置控制是否展示。
  Widget _buildParenButton(ColorScheme cs) {
    return IconButton(
      tooltip: '添加括号',
      color: cs.onSurfaceVariant,
      onPressed: _insertParens,
      icon: const Text(
        '（）',
        style: TextStyle(fontSize: AppFontSize.subtitle, fontWeight: AppWeight.medium),
      ),
    );
  }

  /// 点击麦克风：进入语音输入模式（隐藏普通输入框，显示语音条）。
  void _enterVoiceMode() {
    if (!_voiceReady) {
      showSnack(context, '请先在「设置 → 语音输入」中下载模型');
      return;
    }
    if (mounted) {
      setState(() {
        _voiceMode = true;
        _voiceListening = false;
        _voiceReview = false;
        _enteredByLongPress = false;
        _transcript = '';
        _preRecordText = widget.inputController.text;
      });
    }
    // 预热识别器：进入语音模式时即开始构建，按下长按/点击时 start() 几乎无延迟。
    // 失败忽略：真正按下时 _startListening 会再次初始化并提示错误。
    final String p = widget.controller.settings.sherpaModelPath ?? '';
    SpeechToTextService.instance.ensureInitialized(p).catchError((Object _) {});
  }

  /// 退出语音模式，回到普通文本输入。
  void _exitVoiceMode() {
    if (_voiceListening) {
      SpeechToTextService.instance.cancel();
    }
    if (mounted) {
      setState(() {
        _voiceMode = false;
        _voiceListening = false;
        _voiceReview = false;
        _enteredByLongPress = false;
        _transcript = '';
      });
    }
  }

  Future<void> _startListening() async {
    if (_voiceListening || _starting) {
      return;
    }
    _starting = true;
    try {
      final String? p = widget.controller.settings.sherpaModelPath;
      await SpeechToTextService.instance.ensureInitialized(p ?? '');
      final bool ok = await SpeechToTextService.instance.start();
      if (!ok) {
        if (mounted) {
          showSnack(context, '无法使用麦克风，请检查系统麦克风权限');
        }
        return;
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _voiceListening = true;
        _transcript = '';
      });
      // 松手/中断发生在 start() 完成之前：现在按当时的意图处理。
      if (_pendingSend) {
        _pendingSend = false;
        _stopAndSend();
      } else if (_pendingCancel) {
        _pendingCancel = false;
        _cancelToListenIdle();
      }
    } catch (e) {
      // 任何初始化/启动异常都复位状态，避免卡在「聆听中」。
      _pendingSend = false;
      _pendingCancel = false;
      _enteredByLongPress = false;
      if (mounted) {
        showSnack(context, '语音启动失败：$e');
      }
    } finally {
      _starting = false;
    }
  }

  /// 长按松开：停止并直接发送；若没识别到内容则回到未聆听语音模式以便重试。
  /// 任何异常都会复位状态，避免卡在「聆听中」。
  Future<void> _stopAndSend() async {
    if (!_voiceListening) {
      return;
    }
    String text;
    try {
      text = await SpeechToTextService.instance.stop();
    } catch (e) {
      if (mounted) {
        showSnack(context, '停止录音失败：$e');
        setState(() {
          _voiceListening = false;
          _enteredByLongPress = false;
          _transcript = '';
        });
      }
      return;
    }
    if (!mounted) {
      return;
    }
    final String t = text.trim();
    if (t.isEmpty) {
      // 没识别到内容：不发送，回到未聆听的语音模式。
      setState(() {
        _voiceListening = false;
        _enteredByLongPress = false;
        _transcript = '';
      });
      return;
    }
    setState(() {
      _voiceListening = false;
      _transcript = text;
    });
    _commitAndExit(text);
  }

  /// 点击停止：进入待确认状态（长条裂变为 修改 / 发送 / 取消）。
  Future<void> _stopAndReview() async {
    if (!_voiceListening) {
      return;
    }
    String text;
    try {
      text = await SpeechToTextService.instance.stop();
    } catch (e) {
      if (mounted) {
        showSnack(context, '停止录音失败：$e');
        setState(() {
          _voiceListening = false;
          _enteredByLongPress = false;
          _transcript = '';
        });
      }
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _voiceListening = false;
      _voiceReview = true;
      _transcript = text;
    });
  }

  /// 长按被系统中断：取消聆听，回到未聆听的语音模式。
  Future<void> _cancelToListenIdle() async {
    try {
      await SpeechToTextService.instance.cancel();
    } catch (e) {
      if (mounted) {
        showSnack(context, '停止录音失败：$e');
      }
    }
    if (mounted) {
      setState(() {
        _voiceListening = false;
        _transcript = '';
      });
    }
  }

  /// 待确认 → 修改：回到文本模式，输入框带上识别结果。
  void _editTranscript() {
    final String t = _transcript.trim();
    final String base = _preRecordText;
    final String msg = base.isEmpty
        ? t
        : (base.endsWith(' ') || t.isEmpty ? '$base$t' : '$base $t');
    widget.inputController.text = msg;
    widget.inputController.selection =
        TextSelection.collapsed(offset: msg.length);
    _exitVoiceMode();
  }

  /// 待确认 → 发送。
  void _sendFromReview() {
    _commitAndExit(_transcript);
  }

  /// 待确认 → 取消：回到未聆听的语音模式（丢弃本次识别）。
  void _discardReview() {
    if (mounted) {
      setState(() {
        _voiceReview = false;
        _transcript = '';
      });
    }
  }

  /// 把识别文字拼上进入前已有文字，写入输入框并发送，退出语音模式。
  void _commitAndExit(String transcript) {
    final String t = transcript.trim();
    if (t.isEmpty) {
      _exitVoiceMode();
      return;
    }
    final String base = _preRecordText;
    final String msg = base.isEmpty
        ? t
        : (base.endsWith(' ') ? '$base$t' : '$base $t');
    widget.inputController.text = msg;
    _exitVoiceMode();
    widget.onSend();
  }

  /// 普通文本模式下的麦克风按钮：点击进入语音输入模式。
  /// Web 端不支持离线语音输入，置灰禁用。
  Widget _buildMic() {
    return IconButton(
      tooltip: PlatformCapabilities.voiceInputSupported
          ? (_voiceReady ? '语音输入' : '语音输入（需先下载模型）')
          : '语音输入（当前平台不可用）',
      onPressed: PlatformCapabilities.voiceInputSupported
          ? (_voiceReady
              ? _enterVoiceMode
              : () =>
                  showSnack(context, '请先在「设置 → 语音输入」中下载语音模型'))
          : null,
      icon: Icon(_voiceReady ? Icons.mic : Icons.mic_none_outlined),
    );
  }

  /// 语音输入模式面板：根据 聆听 / 待确认 / 未聆听 三态切换布局。
  Widget _buildVoicePanel() {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final bool hasText = _transcript.trim().isNotEmpty;

    // 待确认：长条裂变为 修改 / 取消 / 发送
    if (_voiceReview) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildBackRow(cs),
              const SizedBox(height: 8),
              _buildTranscriptArea(theme, cs, hasText, '识别完成'),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _editTranscript,
                      icon: const Icon(Icons.edit_outlined),
                      label: const FitText('修改'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _discardReview,
                      icon: const Icon(Icons.close),
                      label: const FitText('取消'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _sendFromReview,
                      icon: const Icon(Icons.send),
                      label: const FitText('发送'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    // 聆听中：返回按钮隐藏，大长条占满底部
    if (_voiceListening) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildTranscriptArea(theme, cs, hasText, '聆听中…'),
              const SizedBox(height: 8),
              SizedBox(
                height: 120,
                child: _buildBigVoiceButton(cs, listening: true),
              ),
            ],
          ),
        ),
      );
    }

    // 未聆听：返回按钮 + 小区域 + 大长条
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildBackRow(cs),
            const SizedBox(height: 8),
            _buildTranscriptArea(theme, cs, hasText, '长按或点击下方按钮说话'),
            const SizedBox(height: 8),
            _buildBigVoiceButton(cs, listening: false),
          ],
        ),
      ),
    );
  }

  /// 语音模式顶部返回按钮：退出语音模式，回到文本输入。
  Widget _buildBackRow(ColorScheme cs) {
    return Align(
      alignment: Alignment.centerLeft,
      child: IconButton(
        tooltip: '返回',
        onPressed: _exitVoiceMode,
        icon: const Icon(Icons.arrow_back),
      ),
    );
  }

  /// 上方小区域：显示实时识别文本或占位提示。
  Widget _buildTranscriptArea(
      ThemeData theme, ColorScheme cs, bool hasText, String placeholder) {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(12),
        color: _voiceListening
            ? cs.errorContainer.withValues(alpha: 0.12)
            : cs.surfaceContainerHighest,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FitText(
          hasText ? _transcript : placeholder,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: hasText ? cs.onSurface : cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  /// 大长条语音按钮：用 Listener + Timer 自己判定长按/点击，避免手势识别器竞态。
  /// - 按住 >=180ms = 长按：聆听，松开直接发送；
  /// - 快速点击：开始聆听，再点一次停止并进入待确认。
  Widget _buildBigVoiceButton(ColorScheme cs, {required bool listening}) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          color: listening ? cs.error : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            listening ? Icons.mic : Icons.mic_none,
            color: listening ? cs.onError : cs.onSurfaceVariant,
            size: 28,
          ),
        ],
      ),
      ),
    );
  }

  void _onPointerDown(PointerDownEvent event) {
    _pressActive = true;
    _longPressFired = false;
    _longPressTimer?.cancel();
    _longPressTimer = Timer(const Duration(milliseconds: 180), () {
      _longPressFired = true;
      _enteredByLongPress = true;
      _startListening(); // 长按到点：开始聆听
    });
  }

  void _onPointerUp(PointerUpEvent event) {
    if (!_pressActive) {
      return;
    }
    _pressActive = false;
    _longPressTimer?.cancel();
    _longPressTimer = null;
    if (_longPressFired) {
      // 长按下抬起：直接发送（长按语义）
      if (_voiceListening) {
        _stopAndSend();
      } else {
        _pendingSend = true; // start 未完成，待其完成后发送
      }
    } else {
      // 快速点击抬起：点击语义
      _enteredByLongPress = false;
      if (!_voiceListening) {
        _startListening();
      } else if (!_enteredByLongPress) {
        _stopAndReview();
      } else {
        _stopAndSend(); // 兜底
      }
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (!_pressActive) {
      return;
    }
    _pressActive = false;
    _longPressTimer?.cancel();
    _longPressTimer = null;
    if (_longPressFired) {
      // 长按被系统中断
      if (_voiceListening) {
        _cancelToListenIdle();
      } else {
        _pendingCancel = true; // start 未完成，待其完成后取消
      }
    } else {
      _enteredByLongPress = false;
    }
  }

  /// 快速回复按钮行：横向滚动的精致卡片胶囊，点击立即发送对应内容。
  Widget _buildQuickReplies() {
    if (widget.quickReplies.isEmpty) {
      return const SizedBox.shrink();
    }
    final ColorScheme cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        itemCount: widget.quickReplies.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int index) {
          final QuickReply qr = widget.quickReplies[index];
          return Material(
            color: cs.surfaceContainerHighest.withValues(
              alpha: widget.halfScreen ? 0.65 : 0.85,
            ),
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: widget.onQuickReply == null
                  ? null
                  : () => widget.onQuickReply!(qr),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(
                      alpha: widget.halfScreen ? 0.4 : 0.55,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 13,
                      color: cs.primary.withValues(alpha: 0.85),
                    ),
                    const SizedBox(width: 4),
                    FitText(
                      qr.label.isEmpty ? '回复' : qr.label,
                      style: TextStyle(
                        fontSize: AppFontSize.caption,
                        fontWeight: AppWeight.medium,
                        color: cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_voiceMode) {
      return _buildVoicePanel();
    }
    final ColorScheme cs = Theme.of(context).colorScheme;
    // 输入栏样式：'capsule'（默认，胶囊输入岛）/ 'classic'（0.2.0 旧样式）。
    // 两种都在「设置 → 界面与显示 → 聊天输入栏」里可选，功能完全一致。
    final bool capsule =
        widget.controller.settings.chatInputStyle != 'classic';
    return SafeArea(
      top: false,
      child: Padding(
        padding: capsule
            ? const EdgeInsets.fromLTRB(12, 4, 12, 10)
            : const EdgeInsets.fromLTRB(12, 6, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _buildQuickReplies(),
            SizedBox(height: capsule ? 4 : 6),
            if (capsule) _buildCapsuleBar(cs) else _buildClassicBar(cs),
          ],
        ),
      ),
    );
  }

  /// 胶囊样式（默认）：输入框与所有按钮装在同一个圆角容器里（悬浮输入岛）。
  Widget _buildCapsuleBar(ColorScheme cs) {
    return ShaderGlass(
      padding: const EdgeInsets.fromLTRB(12, 3, 6, 3),
      borderRadius: BorderRadius.circular(999),
      tint: cs.primary,
      tintAlpha: 0.05,
      bevel: 10,
      amount: 7,
      dispersion: 0.55,
      specular: 0.85,
      // 通透版：实心感交给 shader 的边缘光，填充降到 55%（半屏 42%），
      // 让背后的光斑能透进输入岛，玻璃才有「薄」的感觉。
      fill: cs.surfaceContainerHigh.withValues(
        alpha: widget.halfScreen ? 0.20 : 0.30,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(child: _buildTextField(capsule: true)),
          _buildTrailingActions(cs, capsule: true),
        ],
      ),
    );
  }

  /// 旧样式（0.2.0）：**下划线输入框 + 框外各自独立的图标按钮**。
  ///
  /// 0.2.0 的输入框用的就是 Flutter 的默认输入框（下划线、无填充），因为
  /// 那时主项目还没有全局的 `inputDecorationTheme`。后来全局配上了「描边
  /// 圆角 + 填充」的输入框样式，所以这里要把全局样式**临时摘掉**，否则
  /// 这一栏会长成一个描边方框 —— 那就不是 0.2.0 的样子了。
  ///
  /// 与胶囊样式的区别只有「外观」：回车/换行策略、语音、灵感、发送与停止
  /// 的行为完全一致（旧版本没有「停止生成」，这里保留）。
  Widget _buildClassicBar(ColorScheme cs) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Expanded(
          child: Theme(
            data: Theme.of(context).copyWith(
              inputDecorationTheme: const InputDecorationThemeData(
                filled: false,
              ),
            ),
            child: _buildTextField(capsule: false),
          ),
        ),
        _buildTrailingActions(cs, capsule: false),
      ],
    );
  }

  /// 输入框右侧的动作区：括号 / 语音 / 灵感 / 发送（或停止）。
  ///
  /// [capsule] 只影响间距与发送键的形态：胶囊里发送键是实心圆钮，
  /// 旧样式里是与其它按钮同款的普通图标按钮（含发送图标）。
  Widget _buildTrailingActions(ColorScheme cs, {required bool capsule}) {
    final Widget gap = SizedBox(width: capsule ? 2 : 8);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // 群聊 @ 指定成员发言
        if (widget.groupMembers.isNotEmpty) ...<Widget>[
          IconButton(
            tooltip: '指定谁发言',
            color: cs.onSurfaceVariant,
            onPressed: _showMentionPicker,
            icon: const Text(
              '@',
              style: TextStyle(
                fontSize: AppFontSize.subtitle,
                fontWeight: AppWeight.medium,
              ),
            ),
          ),
          gap,
        ],
        // 发图片
        if (widget.onPickImage != null) ...<Widget>[
          IconButton(
            tooltip: '发图片',
            color: cs.onSurfaceVariant,
            onPressed: widget.onPickImage,
            icon: const Icon(Icons.image_outlined),
          ),
          gap,
        ],
        // 添加括号按钮
        if (widget.controller.settings.showParenButton) ...<Widget>[
          _buildParenButton(cs),
          gap,
        ],
        // 生成中:整区恒定显示「停止生成」(不依赖 _hasInput——
        // 发送即清空输入,若按文字条件渲染会让停止按钮直接消失)。
        if (widget.sending) ...<Widget>[
          if (capsule)
            _buildSendOrStopButton(cs)
          else
            _buildClassicSendOrStopButton(cs),
          gap,
        ] else if (!_hasInput) ...<Widget>[
          // 语音输入按钮（默认隐藏：见 services/feature_flags.dart）
          if (kVoiceInputEntryEnabled &&
              widget.controller.settings.voiceInputEnabled) ...<Widget>[
            _buildMic(),
            gap,
          ],
          // 灵感按钮
          IconButton(
            tooltip: '灵感',
            color: cs.onSurfaceVariant,
            onPressed: widget.inspirationInProgress
                ? null
                : () => widget.onStartInspiration(),
            icon: widget.inspirationInProgress
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome_outlined),
          ),
        ] else ...<Widget>[
          // 发送按钮(动态高亮悬浮胶囊状态)
          if (capsule)
            _buildSendOrStopButton(cs)
          else
            _buildClassicSendOrStopButton(cs),
          gap,
        ],
      ],
    );
  }

  /// 旧样式的发送/停止键：与其它按钮同款的普通图标按钮。
  ///
  /// 生成中且可以停止时显示停止方块；生成中但上层没给停止回调时，
  /// 退回旧版本的「转圈且不可点」。
  Widget _buildClassicSendOrStopButton(ColorScheme cs) {
    final bool canStop = widget.sending && widget.onStopGeneration != null;
    if (widget.sending && !canStop) {
      return const IconButton(
        tooltip: '发送中...',
        onPressed: null,
        icon: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return IconButton(
      tooltip: canStop ? '停止生成' : '发送',
      color: cs.onSurfaceVariant,
      onPressed: canStop
          ? () {
              _lastStopAt = DateTime.now();
              widget.onStopGeneration!();
            }
          : _sendSafe,
      icon: Icon(canStop ? Icons.stop_rounded : Icons.send),
    );
  }

  /// 发送/停止按钮:空闲=发送箭头;生成中=停止方块。
  ///
  /// 停止按钮在 [widget.sending] 为真时恒定显示(独立于输入是否有字);
  /// [ChatInputBar.onStopGeneration] 为空时退回旧行为(仅转圈、不可点)。
  ///
  /// 竞态说明:点停止后 `_sending` 会异步翻为 false,按钮随即重建为发送键;
  /// 若用户此刻仍在抬手,同一个手势的 up 事件会落在新的发送键上,把残留
  /// 文字误发出去。这里给停止后的发送加冷却,吞掉该同一手势的误触。
  Widget _buildSendOrStopButton(ColorScheme cs) {
    final bool canStop = widget.sending && widget.onStopGeneration != null;
    return Material(
      color: cs.primary,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: canStop
            ? () {
                _lastStopAt = DateTime.now();
                widget.onStopGeneration!();
              }
            : (widget.sending ? null : _sendSafe),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Center(
            child: widget.sending
                ? (canStop
                    ? Icon(Icons.stop_rounded, size: 22, color: cs.onPrimary)
                    : SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: cs.onPrimary,
                        ),
                      ))
                : Icon(
                    Icons.arrow_upward_rounded,
                    size: 20,
                    color: cs.onPrimary,
                  ),
          ),
        ),
      ),
    );
  }

  /// 群聊 @ 成员：选一个就插到光标处，发送后只有被 @ 的人回复。
  Future<void> _showMentionPicker() async {
    final TA? picked = await showModalBottomSheet<TA>(
      context: context,
      builder: (BuildContext ctx) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: <Widget>[
              const ListTile(dense: true, title: FitText('叫谁回你')),
              for (final TA t in widget.groupMembers)
                ListTile(
                  dense: true,
                  title: FitText(t.name),
                  onTap: () => Navigator.of(ctx).pop(t),
                ),
            ],
          ),
        );
      },
    );
    if (picked == null) {
      return;
    }
    final TextEditingController c = widget.inputController;
    final String text = c.text;
    final TextSelection sel = c.selection;
    final int start = sel.isValid ? sel.start : text.length;
    final int end = sel.isValid ? sel.end : text.length;
    final String prefix =
        start > 0 && text[start - 1] != ' ' ? ' ' : '';
    final String insert = '$prefix@${picked.name} ';
    final String next = text.replaceRange(start, end, insert);
    c.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + insert.length),
    );
    widget.inputFocusNode.requestFocus();
  }

  /// 发送入口:若刚点过停止(同一手势内按钮被重建为发送键)则忽略本次,
  /// 避免误发残留文字;350ms 后正常发送。
  void _sendSafe() {
    final DateTime? t = _lastStopAt;
    if (t != null &&
        DateTime.now().difference(t) < const Duration(milliseconds: 350)) {
      return;
    }
    widget.onSend();
  }
}

/// 回车键（可选带 Shift）意图：用于在输入框里区分「发送」与「换行」。
class _EnterIntent extends Intent {
  const _EnterIntent({required this.shift});

  /// 是否按下了 Shift。
  final bool shift;
}

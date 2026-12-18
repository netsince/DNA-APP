import '../../../../widgets/entrance_fade.dart';
import '../../../../widgets/glass_quality.dart';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';

import 'package:dna/theme/tokens.dart';

import '../../../../models/conversation.dart';
import '../../../../services/cloud_tts_service.dart';
import '../../../../services/tts/tts_player.dart';
import '../../../../services/tts/tts_service.dart';
import '../../../../utils/light_markdown.dart';
import '../../../../utils/platform_capabilities.dart';
import '../../chat_models.dart';
import 'package:dna/widgets/fit_text.dart';
import '../../../../services/image_storage.dart';

typedef ShowMessageMenu = void Function({
  required Offset position,
  required ConversationMessage message,
  required int index,
});

typedef TokenCountForMessage = int Function(String messageId, String text);

typedef SummaryById = ConversationSummary? Function(String? id);

typedef MessageAction = Future<void> Function(ConversationMessage message);

typedef MessageIdAction = Future<void> Function(String messageId);

typedef TaNameForId = String? Function(String? taId);

/// 解析角色固定语音 seed：返回对应 TA 的 voiceSeed（无则 null）。
typedef VoiceSeedForTa = int? Function(String? taId);

/// 解析角色头像：返回对应 TA 的头像（无则 null）。
typedef AvatarForTa = ImageProvider? Function(String? taId);

class ChatMessageList extends StatelessWidget {
  const ChatMessageList({
    super.key,
    required this.conversation,
    required this.scrollController,
    required this.messageKeys,
    required this.userBubble,
    required this.assistantBubble,
    required this.showTokenCounts,
    required this.searchQuery,
    required this.thoughtsByMessageId,
    required this.tokenCountForMessage,
    required this.summaryById,
    required this.onStartSummary,
    required this.onDismissSummary,
    required this.onShowMessageMenu,
    required this.summaryInProgress,
    required this.showSpeakerLabels,
    required this.taNameForId,
    required this.visibleThoughtMessageIds,
    this.ttsEnabled = false,
    this.ttsGlobalSeed,
    this.voiceSeedForTa,
    this.ttsQuoteOnly = true,
    this.showMessageAvatar = true,
    this.showMessageRetry = true,
    this.showMessageCopy = true,
    this.showMessageContinue = true,
    this.avatarForMessage,
    this.onRetryMessage,
    this.onCopyMessage,
    this.onContinueMessage,
    this.onCycleVariant,
  });

  final Conversation conversation;
  final ScrollController scrollController;
  final Map<String, GlobalKey> messageKeys;
  final Color userBubble;
  final Color assistantBubble;
  final bool showTokenCounts;
  final String searchQuery;
  final Map<String, ThoughtEntry> thoughtsByMessageId;
  final TokenCountForMessage tokenCountForMessage;
  final SummaryById summaryById;
  final MessageAction onStartSummary;
  final MessageIdAction onDismissSummary;
  final ShowMessageMenu onShowMessageMenu;
  final bool summaryInProgress;
  final bool showSpeakerLabels;
  final TaNameForId taNameForId;
  final Set<String> visibleThoughtMessageIds;

  /// 是否启用端侧语音合成（AppSettings.ttsEnabled）。
  final bool ttsEnabled;

  /// 全局 TTS seed（角色未设 seed 时兜底）。
  final int? ttsGlobalSeed;

  /// 解析角色固定 seed：根据 speakerTaId 返回对应 TA 的 voiceSeed（无则 null）。
  final VoiceSeedForTa? voiceSeedForTa;

  /// 合成时是否「引号内容优先」（AppSettings.ttsQuoteOnly）。
  final bool ttsQuoteOnly;

  /// 是否显示对方消息头像（AppSettings.showMessageAvatar）。
  final bool showMessageAvatar;

  /// 是否显示对方消息「重说」快捷按钮（AppSettings.showMessageRetry）。
  final bool showMessageRetry;

  /// 是否显示对方消息「复制」快捷按钮（AppSettings.showMessageCopy）。
  final bool showMessageCopy;

  /// 是否显示对方消息「继续说」快捷按钮（AppSettings.showMessageContinue）。
  final bool showMessageContinue;

  /// 解析消息作者头像：根据 speakerTaId 返回头像（无则 null）。
  final AvatarForTa? avatarForMessage;

  /// 点击「重说」回调（仅最近一条 AI 消息可用）。
  final VoidCallback? onRetryMessage;

  /// 点击「复制」回调。
  final void Function(String text)? onCopyMessage;

  /// 点击「继续说」回调（仅最近一条 AI 消息可用）。
  final VoidCallback? onContinueMessage;

  /// 左右滑切换多版本：delta = +1 下一版 / -1 上一版。
  final void Function(ConversationMessage message, int delta)? onCycleVariant;

  @override
  Widget build(BuildContext context) {

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.all(16),
      itemCount: conversation.messages.length,
      itemBuilder: (BuildContext context, int index) {
        final ConversationMessage message = conversation.messages[index];
        // 新到的消息（末尾三条）按序号错开入场；历史消息 0 延迟直接显示。
        final int tail = conversation.messages.length - 3;
        return EntranceFade(
          key: ValueKey<String>('msg_${message.id}'),
          tag: 'msg_${message.id}',
          index: index >= tail ? index - tail : 0,
          child: _buildRow(context, index),
        );
      },
    );
  }

  Widget _buildRow(BuildContext context, int index) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final ConversationMessage message = conversation.messages[index];
        messageKeys.putIfAbsent(message.id, () => GlobalKey(debugLabel: message.id));
        final GlobalKey? key = messageKeys[message.id];

        if (message.kind == 'summary_prompt') {
          return Align(
            key: key,
            alignment: Alignment.center,
            child: GestureDetector(
              onLongPressStart: (LongPressStartDetails details) {
                onShowMessageMenu(
                  position: details.globalPosition,
                  message: message,
                  index: index,
                );
              },
              onSecondaryTapDown: (TapDownDetails details) {
                onShowMessageMenu(
                  position: details.globalPosition,
                  message: message,
                  index: index,
                );
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                constraints: const BoxConstraints(maxWidth: 520),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHigh.withValues(alpha: GlassQualityStore.instance.alphaOf(0.55)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.auto_awesome, size: 18),
                        SizedBox(width: 4),
                        FitText('建议生成摘要'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: <Widget>[
                        FilledButton.tonal(
                          onPressed: summaryInProgress ? null : () => onStartSummary(message),
                          child: const FitText('生成摘要'),
                        ),
                        OutlinedButton(
                          onPressed: () => onDismissSummary(message.id),
                          child: const FitText('忽略'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        if (message.kind == 'summary') {
          final ConversationSummary? summary = summaryById(message.summaryId);
          final String raw = summary?.text.trim() ?? '';
          final String preview =
              raw.isEmpty ? '摘要为空' : (raw.length > 80 ? '${raw.substring(0, 80)}...' : raw);
          return Align(
            key: key,
            alignment: Alignment.center,
            child: GestureDetector(
              onLongPressStart: (LongPressStartDetails details) {
                onShowMessageMenu(
                  position: details.globalPosition,
                  message: message,
                  index: index,
                );
              },
              onSecondaryTapDown: (TapDownDetails details) {
                onShowMessageMenu(
                  position: details.globalPosition,
                  message: message,
                  index: index,
                );
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                constraints: const BoxConstraints(maxWidth: 520),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHigh.withValues(alpha: GlassQualityStore.instance.alphaOf(0.55)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.article_outlined, size: 18),
                        SizedBox(width: 4),
                        FitText('摘要已生成'),
                      ],
                    ),
                    const SizedBox(height: 4),
                    FitText(preview, style: textTheme.bodySmall),
                    const SizedBox(height: 4),
                    FitText(
                      '长按/右键查看/删除',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final bool isUser = message.role == 'user';
        // 是否为最近一条 AI 消息：用于控制「重说/继续说」快捷按钮的显示。
        final bool isLastAssistant = !isUser &&
            message.kind == 'message' &&
            index == conversation.messages.lastIndexWhere(
              (ConversationMessage m) => m.kind == 'message' && m.role == 'assistant',
            );
        final Color bubbleColor = isUser ? userBubble : assistantBubble;
        final int charCount = message.text.runes.length;
        final int tokenCount = showTokenCounts ? tokenCountForMessage(message.id, message.text) : 0;
        final String thoughtText =
          (thoughtsByMessageId[message.id]?.text ?? message.thought ?? '').trim();
        final String? speakerName = (!isUser && showSpeakerLabels)
            ? taNameForId(message.speakerTaId)?.trim()
            : null;

        // A 方案：主圆角 18、尾角 6（比原来的 20/4 更收，气泡不那么"胖"）。
        final BorderRadius bubbleRadius = isUser
            ? const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(6),
              )
            : const BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(18),
              );

        final Widget bubble = GestureDetector(
          onLongPressStart: (LongPressStartDetails details) {
            onShowMessageMenu(
              position: details.globalPosition,
              message: message,
              index: index,
            );
          },
          onSecondaryTapDown: (TapDownDetails details) {
            onShowMessageMenu(
              position: details.globalPosition,
              message: message,
              index: index,
            );
          },
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            constraints: const BoxConstraints(maxWidth: 520),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: bubbleRadius,
              // 玻璃描边：让气泡边缘有一点受光，和卡片/导航同一套语言。
              border: Border.all(
                color: isUser
                    ? Colors.white.withValues(alpha: 0.10)
                    : AppSurfaces.glassBorderSoft,
              ),
              // 大而柔的投影（玻璃浮起来的层次），替代原来的硬阴影。
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (speakerName != null && speakerName.isNotEmpty) ...<Widget>[
                  FitText(
                    speakerName,
                    contrastBackground: bubbleColor,
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: FitText.isLightBackground(
                                bubbleColor, colorScheme.surface)
                            ? 1.0
                            : 0.75,
                      ),
                      fontWeight: AppWeight.medium,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text.rich(
                  _buildHighlightedText(
                    context,
                    message.text,
                    searchQuery,
                    colorScheme.tertiaryContainer.withValues(alpha: 0.55),
                    bubbleColor: bubbleColor,
                  ),
                ),
                if (thoughtText.isNotEmpty && visibleThoughtMessageIds.contains(message.id)) ...<Widget>[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(Icons.psychology_outlined, size: 14, color: colorScheme.primary),
                            const SizedBox(width: 4),
                            FitText(
                              '思考内容',
                              style: textTheme.labelSmall?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: AppWeight.medium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        FitText(
                          thoughtText,
                          style: textTheme.bodySmall?.copyWith(height: AppLineHeight.body),
                        ),
                      ],
                    ),
                  ),
                ],
                if (message.text.isNotEmpty && showTokenCounts) ...<Widget>[
                  const SizedBox(height: 4),
                  FitText(
                    '字数 $charCount / Token $tokenCount',
                    contrastBackground: bubbleColor,
                    style: textTheme.bodySmall?.copyWith(
                      color: FitText.inkFor(
                        bubbleColor,
                        colorScheme.surface,
                      ).withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );

        // 用户消息：右侧气泡，无操作按钮。
        if (isUser) {
          // RepaintBoundary：滚动时避免整条列表重绘（长会话里提升明显）。
          return RepaintBoundary(
            key: key,
            child: Align(
              alignment: Alignment.centerRight,
            child: message.kind == 'image'
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _ImageBubble(ref: message.text, timestamp: message.timestamp),
                      if ((message.caption ?? '').trim().isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 200),
                          child: FitText(
                            message.caption!.trim(),
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  )
                : bubble,
            ),
          );
        }

        // 多版本：包一层左右滑手势，并在气泡上方显示 ‹ 2/3 ›
        final bool hasVariants = message.variantCount > 1;
        final Widget bubbleWithVariants = hasVariants
            ? GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragEnd: (DragEndDetails details) {
                  final double v = details.primaryVelocity ?? 0;
                  if (v.abs() < 120) return;
                  onCycleVariant?.call(message, v < 0 ? 1 : -1);
                },
                child: bubble,
              )
            : bubble;

        // 对方消息：操作按钮合并为一排放在气泡外（不遮挡文字），头像在气泡左侧。
        final bool actionable =
            message.kind == 'message' && message.text.trim().isNotEmpty;
        final ImageProvider? avatarProvider =
            (actionable && showMessageAvatar && avatarForMessage != null)
                ? avatarForMessage!(message.speakerTaId)
                : null;

        // 朗读按钮的显示条件：端侧 TTS 打开、云端直连可用（enabled/direct），
        // 或者就是手机端——手机没有离线模型，云端直连是唯一出音路径，
        // 一旦因为配置没读出来而把按钮藏掉，用户会以为「这版没有朗读」。
        // 没配 Key 时点它会给提示，比直接看不见强。
        final bool mobilePlatform =
            defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS;
        final List<Widget> actionButtons = <Widget>[];
        if (actionable &&
            (ttsEnabled ||
                CloudTtsService.instance.enabled ||
                CloudTtsService.instance.directMode ||
                mobilePlatform)) {
          actionButtons.add(
            _MessagePlayButton(
              text: message.text,
              globalSeed: ttsGlobalSeed,
              voiceSeedForTa: voiceSeedForTa,
              speakerTaId: message.speakerTaId,
              speakerName: taNameForId(message.speakerTaId)?.trim(),
              quoteOnly: ttsQuoteOnly,
            ),
          );
        }
        if (actionable && showMessageCopy) {
          actionButtons.add(
            _MessageActionButton(
              tooltip: '复制',
              icon: Icons.copy_rounded,
              onTap: onCopyMessage == null
                  ? null
                  : () => onCopyMessage!(message.text),
            ),
          );
        }
        if (actionable && showMessageRetry && isLastAssistant) {
          actionButtons.add(
            _MessageActionButton(
              tooltip: '重说',
              icon: Icons.refresh_rounded,
              onTap: onRetryMessage,
            ),
          );
        }
        if (actionable && showMessageContinue && isLastAssistant) {
          actionButtons.add(
            _MessageActionButton(
              tooltip: '继续说',
              icon: Icons.play_arrow_rounded,
              onTap: onContinueMessage,
            ),
          );
        }

        // 对方消息同样加 RepaintBoundary：滚动时不重绘整条。
        return RepaintBoundary(
          key: key,
          child: Align(
            alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // 头像列：关闭头像开关时整体移除，气泡自动回挪。
              if (avatarProvider != null) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _MessageAvatarButton(avatar: avatarProvider),
                ),
              ],
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (actionButtons.isNotEmpty) ...<Widget>[
                      // 操作按钮排（气泡外上方）：超宽时 Wrap 自动换行完整显示。
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        alignment: WrapAlignment.start,
                        children: actionButtons,
                      ),
                      const SizedBox(height: 4),
                    ],
                    if (hasVariants) ...<Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          InkWell(
                            onTap: () => onCycleVariant?.call(message, -1),
                            child: const Icon(Icons.chevron_left, size: 16),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: FitText(
                              '${message.activeVariant + 1}/${message.variantCount}',
                              style: textTheme.labelSmall?.copyWith(
                                color: colorScheme.outline,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => onCycleVariant?.call(message, 1),
                            child: const Icon(Icons.chevron_right, size: 16),
                          ),
                          const SizedBox(width: 6),
                          FitText(
                            '左右滑切换',
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                    ],
                    bubbleWithVariants,
                  ],
                ),
              ),
            ],
          ),
          ),
        );
  }
}


/// 用户发出的图片消息：圆角缩略图 + 点击全屏查看。
///
/// `ref` 是 ImageStorage 的引用（IO 上是绝对路径，Web 上是逻辑文件名），
/// 读取统一走 ImageStorage，保证两端行为一致。
class _ImageBubble extends StatelessWidget {
  const _ImageBubble({required this.ref, required this.timestamp});

  final String ref;
  final int timestamp;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _open(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: FutureBuilder<Uint8List?>(
          future: ImageStorage.instance.readBytes(ref),
          builder: (BuildContext context, AsyncSnapshot<Uint8List?> snap) {
            final Uint8List? bytes = snap.data;
            if (bytes == null) {
              return Container(
                width: 180,
                height: 120,
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                alignment: Alignment.center,
                child: const Icon(Icons.image_outlined),
              );
            }
            return Image.memory(
              bytes,
              width: 200,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            );
          },
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: GestureDetector(
          onTap: () => Navigator.of(dialogContext).pop(),
          child: FutureBuilder<Uint8List?>(
            future: ImageStorage.instance.readBytes(ref),
            builder: (BuildContext context, AsyncSnapshot<Uint8List?> snap) {
              final Uint8List? bytes = snap.data;
              if (bytes == null) {
                return const SizedBox.shrink();
              }
              return InteractiveViewer(
                maxScale: 4,
                child: Image.memory(bytes, fit: BoxFit.contain),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 对方气泡左上角的角色头像圆钮，样式与 TTS 朗读球一致（26x26 圆形）。
class _MessageAvatarButton extends StatelessWidget {
  const _MessageAvatarButton({required this.avatar});

  final ImageProvider? avatar;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Material(
      // 头像底座同样走玻璃语言：半透明白 + 细描边，替代原来的 primaryContainer 实心圆。
      color: AppSurfaces.glassFillStrong,
      shape: CircleBorder(
        side: BorderSide(color: AppSurfaces.glassBorderSoft),
      ),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 26,
        height: 26,
        child: avatar == null
            ? Icon(Icons.person, size: 16, color: cs.onSurfaceVariant)
            : Image(
                // 头像显示只有 26pt，限制解码尺寸，避免大图占内存/显存。
                image: ResizeImage(avatar!, width: 64, height: 64),
                fit: BoxFit.cover,
              ),
      ),
    );
  }
}

/// 对方气泡右上角的轻量操作按钮（重说/复制/继续说）。
class _MessageActionButton extends StatelessWidget {
  const _MessageActionButton({
    required this.tooltip,
    required this.icon,
    this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Widget child = Material(
      color: cs.secondaryContainer.withValues(alpha: GlassQualityStore.instance.alphaOf(0.55)),
      shape: const CircleBorder(),
      elevation: 1,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 26,
          height: 26,
          child: Icon(icon, size: 15, color: cs.onSecondaryContainer),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: onTap == null ? child : Tooltip(message: tooltip, child: child),
    );
  }
}

/// 对方气泡左上角的语音合成播放按钮。
///
/// 点击 → 合成（显示百分比）→ 自动播放；合成结果经 TtsAudioCache 去重，
/// 已合成过的内容再次点击会命中缓存直接重播。
class _MessagePlayButton extends StatefulWidget {
    _MessagePlayButton({
    required this.text,
    this.globalSeed,
    this.voiceSeedForTa,
    this.speakerTaId,
    this.speakerName,
    this.quoteOnly = true,
  }) : super(key: Key('tts_play_$speakerTaId'));

  final String text;
  final int? globalSeed;
  final VoiceSeedForTa? voiceSeedForTa;
  final String? speakerTaId;

  /// 角色名：云端直连模式按名字查「角色音色」（桌面端同理，按名字存）。
  final String? speakerName;
  final bool quoteOnly;

  @override
  State<_MessagePlayButton> createState() => _MessagePlayButtonState();
}

class _MessagePlayButtonState extends State<_MessagePlayButton> {
  bool _busy = false;
  bool _playing = false;
  String _status = '';

  @override
  void initState() {
    super.initState();
    // 监听全局播放状态：当前播放被停止或自然播完时，复位本按钮的播放中状态。
    TtsPlayer.instance.playing.addListener(_onTtsPlayingChanged);
  }

  @override
  void dispose() {
    TtsPlayer.instance.playing.removeListener(_onTtsPlayingChanged);
    super.dispose();
  }

  void _onTtsPlayingChanged() {
    if (!mounted) return;
    if (!TtsPlayer.instance.playing.value && _playing) {
      setState(() {
        _playing = false;
        _status = '';
      });
    }
  }

  Future<void> _play() async {
    if (_busy || _playing) return;
    setState(() {
      _busy = true;
      _playing = false;
      _status = '0%';
    });
    // 让进度先渲染一帧（引擎同步推理在后台 isolate，不阻塞 UI）
    await Future<void>.delayed(const Duration(milliseconds: 60));
    // 云端语音合成优先：桌面端交给本机 dna-bridge，手机端直连厂商 API。
    if (CloudTtsService.instance.enabled ||
        CloudTtsService.instance.directMode) {
      try {
        // 播放交给本机 bridge：audioplayers 在这套构建里播 mp3 会崩进程
        if (mounted) {
          setState(() {
            _busy = false;
            _playing = true;
            _status = '朗读中…';
          });
        }
        final CloudTtsClip clip = await CloudTtsService.instance.speakAndPlay(
          widget.text,
          characterId: widget.speakerTaId,
          characterName: widget.speakerName,
        );
        if (!mounted) return;
        setState(() {
          _playing = false;
          _status = '';
        });
        debugPrint('cloud tts played ${clip.seconds}s ${clip.voice}');
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _playing = false;
          _status = '';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: FitText('云端语音合成失败：$e')),
        );
      }
      return;
    }
    // 点击时重新读取最新角色 seed：角色的 voiceSeed 是异步加载的，
    // build 时可能还是 null（退回 globalSeed），导致两次点击缓存 key 不同、
    // 重复合成。这里直接取当前最新值，保证这一次合成用的 key 与后续一致。
    final int? roleSeed = widget.voiceSeedForTa?.call(widget.speakerTaId);
    try {
      final Float32List wav = await TtsService.instance.synthesize(
        widget.text,
        roleSeed: roleSeed,
        globalSeed: widget.globalSeed,
        quoteOnly: widget.quoteOnly,
        onProgress: (double p) {
          if (!mounted) return;
          setState(() => _status = '${(p * 100).round()}%');
        },
      );
      // 即使本 Widget 已被卸载（列表重建）也照常播放，避免第一次合成的
      // 结果被 `!mounted` 丢弃而需要再点一次才出声。
      if (!mounted) {
        await TtsPlayer.instance.play(wav);
        return;
      }
      setState(() {
        _busy = false;
        _playing = true;
        _status = '';
      });
      await TtsPlayer.instance.play(wav);
      // 播放自然结束/被其它播放停止时，由 TtsPlayer.playing 监听统一复位。
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _playing = false;
        _status = '';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: FitText('语音合成失败：$e')),
      );
    }
  }

  Future<void> _stop() async {
    await CloudTtsService.instance.stopPlayback();
    await TtsPlayer.instance.stop();
    if (!mounted) return;
    setState(() {
      _playing = false;
      _status = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    // Web 端不支持端侧语音合成：整颗按钮置灰、不可点。
    final bool ttsDisabled = !PlatformCapabilities.ttsSupported;
    final Color fg = ttsDisabled ? cs.outline : cs.onPrimaryContainer;
    // 单个切换按钮：空闲→播放；播放中→暂停（点击停止）；合成中→百分比（禁用）。
    final String message = ttsDisabled
        ? '语音合成（当前平台不可用）'
        : (_busy ? '合成中' : (_playing ? '停止朗读' : '朗读'));
    final VoidCallback? onTap = ttsDisabled
        ? null
        : (_busy ? null : (_playing ? _stop : _play));
    return Tooltip(
      message: message,
      child: Material(
        color: ttsDisabled
            ? cs.surfaceContainerHighest
            : cs.primaryContainer.withValues(alpha: GlassQualityStore.instance.alphaOf(0.62)),
        shape: const CircleBorder(),
        elevation: ttsDisabled ? 0 : 2,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 26,
            height: 26,
            child: Center(child: _buildFace(cs, fg)),
          ),
        ),
      ),
    );
  }

  /// 悬浮球内部内容：空闲显示播放图标；播放中显示暂停图标；合成中显示百分比数字。
  Widget _buildFace(ColorScheme cs, Color fg) {
    if (_busy) {
      return Text(
        _status.replaceAll('%', ''),
        style: TextStyle(
          fontSize: AppFontSize.tiny,
          height: 1,
          fontWeight: AppWeight.medium,
          color: fg,
        ),
      );
    }
    if (_playing) {
      return Icon(Icons.pause, size: 16, color: fg);
    }
    return Icon(Icons.play_arrow, size: 16, color: fg);
  }
}

TextSpan _buildHighlightedText(
  BuildContext context,
  String text,
  String query,
  Color highlightColor, {
  Color? bubbleColor,
}) {
  final ColorScheme colorScheme = Theme.of(context).colorScheme;

  final bool isLightBg = bubbleColor != null
      ? FitText.isLightBackground(bubbleColor, colorScheme.surface)
      : Theme.of(context).brightness == Brightness.light;

  // 气泡底色来自角色卡取色,可能非常亮(甚至接近纯白),也可能很深。
  // 之前正文写死 colorScheme.onSurface:深色模式 + 亮色气泡就是
  // 「白底白字」,浅色模式 + 深色气泡则是「黑底黑字」,两种情况都
  // 看不清。这里按气泡明暗取墨色(半透明气泡先与页面底色合成),
  // 保证正文、旁白、括号注释三个层次都能反色。
  final Color ink = FitText.inkFor(
    bubbleColor ?? colorScheme.surface,
    colorScheme.surface,
  );

  // base 是所有派生样式的源头(代码块、搜索高亮、根 span 都从它
  // copyWith)。**必须在这里就带上墨色**:否则那些没有显式指定颜色
  // 的片段会继承主题色 —— 亮色气泡 + 深色主题时就是「白字配白底」。
  final TextStyle base = DefaultTextStyle.of(context).style.copyWith(
    height: AppLineHeight.body,
    color: ink,
  );

  final Color dialogueColor = ink;

  final Color narrationColor = ink.withValues(
    alpha: isLightBg ? 0.88 : 0.82,
  );

  final Color parenColor = ink.withValues(alpha: isLightBg ? 0.72 : 0.65);

  final TextStyle dialogueStyle = base.copyWith(
    fontWeight: AppWeight.medium,
    color: dialogueColor,
  );

  final TextStyle narrationStyle = base.copyWith(
    fontWeight: FontWeight.normal,
    color: narrationColor,
  );

  final TextStyle parenStyle = base.copyWith(
    fontWeight: FontWeight.normal,
    color: parenColor,
  );

  // 检查是否为括号（中英文）
  bool isOpeningBracket(String char) => char == '(' || char == '（';
  bool isClosingBracket(String char) => char == ')' || char == '）';

  // 检查是否为对话引号开始/结束
  bool isOpeningQuote(String char) => char == '“' || char == '「' || char == '『' || char == '"';
  bool isClosingQuote(String char, String openChar) {
    if (openChar == '“') return char == '”';
    if (openChar == '「') return char == '」';
    if (openChar == '『') return char == '』';
    if (openChar == '"') return char == '"';
    return false;
  }

  // 构建括号片段（支持中英文括号）
  List<InlineSpan> buildParenthesisSpans(String input, TextStyle normalStyle, TextStyle pStyle) {
    final List<InlineSpan> spans = <InlineSpan>[];
    int i = 0;
    while (i < input.length) {
      int openIndex = -1;
      for (int j = i; j < input.length; j++) {
        if (isOpeningBracket(input[j])) {
          openIndex = j;
          break;
        }
      }

      if (openIndex == -1) {
        spans.add(TextSpan(text: input.substring(i), style: normalStyle));
        break;
      }

      if (openIndex > i) {
        spans.add(TextSpan(text: input.substring(i, openIndex), style: normalStyle));
      }

      int closeIndex = openIndex + 1;
      int depth = 1;
      while (closeIndex < input.length && depth > 0) {
        if (isOpeningBracket(input[closeIndex])) {
          depth++;
        } else if (isClosingBracket(input[closeIndex])) {
          depth--;
        }
        closeIndex++;
      }

      if (depth == 0) {
        spans.add(TextSpan(text: input.substring(openIndex, closeIndex), style: pStyle));
        i = closeIndex;
      } else {
        spans.add(TextSpan(text: input.substring(openIndex), style: normalStyle));
        break;
      }
    }
    return spans;
  }

  // 对一段纯文本应用「小说化引号分级」+「括号弱化」
  List<InlineSpan> buildNovelizedSpans(String input, TextStyle defaultStyle) {
    final List<InlineSpan> spans = <InlineSpan>[];
    int i = 0;
    while (i < input.length) {
      int quoteStart = -1;
      String openQuote = '';
      for (int j = i; j < input.length; j++) {
        if (isOpeningQuote(input[j])) {
          quoteStart = j;
          openQuote = input[j];
          break;
        }
      }

      if (quoteStart == -1) {
        // 剩余全部为旁白/叙述
        spans.addAll(buildParenthesisSpans(input.substring(i), narrationStyle, parenStyle));
        break;
      }

      if (quoteStart > i) {
        // 引号前为旁白/叙述
        spans.addAll(buildParenthesisSpans(input.substring(i, quoteStart), narrationStyle, parenStyle));
      }

      int quoteEnd = quoteStart + 1;
      while (quoteEnd < input.length) {
        if (isClosingQuote(input[quoteEnd], openQuote)) {
          quoteEnd++;
          break;
        }
        quoteEnd++;
      }

      final String quoteSegment = input.substring(quoteStart, quoteEnd);
      spans.addAll(buildParenthesisSpans(quoteSegment, dialogueStyle, parenStyle));
      i = quoteEnd;
    }
    return spans;
  }

  // 对一段文本应用「搜索高亮」
  List<InlineSpan> buildPlainSpans(String input, TextStyle style) {
    if (query.isEmpty) {
      return buildNovelizedSpans(input, style);
    }
    final String lowerText = input.toLowerCase();
    final String lowerQuery = query.toLowerCase();
    int start = 0;
    final List<InlineSpan> spans = <InlineSpan>[];
    while (true) {
      final int index = lowerText.indexOf(lowerQuery, start);
      if (index == -1) {
        spans.addAll(buildNovelizedSpans(input.substring(start), style));
        break;
      }
      if (index > start) {
        spans.addAll(buildNovelizedSpans(input.substring(start, index), style));
      }
      spans.add(
        TextSpan(
          text: input.substring(index, index + query.length),
          style: style.copyWith(
            backgroundColor: highlightColor,
            fontWeight: AppWeight.medium,
          ),
        ),
      );
      start = index + query.length;
    }
    return spans;
  }

  final TextStyle codeStyle = base.copyWith(
    fontFamily: 'monospace',
    backgroundColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
    fontSize: (base.fontSize ?? 14) * 0.92,
  );

  // 依据轻量 Markdown 标记生成带样式的片段，并在此基础上叠加小说化排版/搜索高亮。
  final List<InlineSpan> children = <InlineSpan>[];
  for (final LightMarkdownRun run in parseLightMarkdown(text)) {
    TextStyle style = base;
    if (run.code) {
      style = codeStyle;
    } else {
      if (run.bold) style = style.copyWith(fontWeight: AppWeight.medium);
      if (run.italic) style = style.copyWith(fontStyle: FontStyle.italic);
      if (run.strike) style = style.copyWith(decoration: TextDecoration.lineThrough);
    }
    children.addAll(buildPlainSpans(run.text, style));
  }
  return TextSpan(children: children, style: base);
}

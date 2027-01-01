import 'message_attachment.dart';

/// [Conversation.copyWith] 里 `storyTimeEnabled` 的哨兵：区分「没传这个参数」
/// 与「显式传 null（跟随全局设置）」。
const Object _unsetStoryTimeEnabled = Object();

class Conversation {
  const Conversation({
    required this.id,
    required this.taId,
    required this.worldId,
    required this.note,
    required this.messages,
    required this.backgroundMode,
    required this.summaries,
    required this.archived,
    required this.isGroup,
    required this.groupName,
    required this.groupPrompt,
    required this.memberTaIds,
    required this.activeTaId,
    this.identityId,
    this.pinned = false,
    this.bgmAnimated = false,
    this.createdAt = 0,
    this.updatedAt = 0,
    this.storyTime,
    this.storyTimeEnabled,
  });

  final String id;
  final String taId;
  final String? worldId;
  final String note;
  final List<ConversationMessage> messages;
  final String backgroundMode;
  final List<ConversationSummary> summaries;
  final bool archived;
  final bool isGroup;
  final String groupName;
  final String groupPrompt;
  final List<String> memberTaIds;
  final String? activeTaId;

  /// 用户选择的本聊天中使用的身份 ID（可选）。
  final String? identityId;

  /// 是否置顶：置顶的会话在列表中排在前面。
  final bool pinned;

  /// 动态背景（GIF 立绘）是否播放动画。跟随当前会话持久化。
  /// false = 暂停，仅显示第一帧（默认）；true = 继续播放动画。
  final bool bgmAnimated;

  /// 创建时间（毫秒）。自由排列的追加依据，也是「没有消息时」的排序兜底。
  /// 老数据为 0，由 [fromJson] 用最早的消息时间回填。
  final int createdAt;

  /// 最近活动时间（毫秒）—— **只跟随消息变动**，打开会话不刷新。
  /// 「最近更新」两种排序都用它。老数据同样由 [fromJson] 回填。
  final int updatedAt;

  /// 剧情时间：会话级的虚构时钟。为空表示没设定过，按现实时间。
  ///
  /// 只在开启「剧情时间」后才会被写入（见 [storyTimeEnabled]），
  /// 每发一轮消息往前推进一点，见 `chat_actions_send.dart` 的 `_send`。
  final DateTime? storyTime;

  /// 剧情时间开关的**会话级覆盖**。
  ///
  /// * null  = 跟随设置里的全局开关（默认）；
  /// * true  = 这个会话强制开启；
  /// * false = 这个会话强制关闭。
  ///
  /// 新会话永远是 null，因此「继承上一次的选择」由全局开关（持久化）保证：
  /// 上次开过，新会话默认就是开；上次关了，新会话默认就是关。
  final bool? storyTimeEnabled;

  Conversation copyWith({
    String? taId,
    String? worldId,
    String? note,
    List<ConversationMessage>? messages,
    String? backgroundMode,
    List<ConversationSummary>? summaries,
    bool? archived,
    bool? isGroup,
    String? groupName,
    String? groupPrompt,
    List<String>? memberTaIds,
    String? activeTaId,
    String? identityId,
    bool? pinned,
    bool? bgmAnimated,
    int? createdAt,
    int? updatedAt,
    DateTime? storyTime,
    // 用哨兵而不是可空参数：`??` 合并表达不了「把这个覆盖值清回 null
    // （跟随全局）」，而「跟随设置」正是会话设定下拉里的一个选项。
    Object? storyTimeEnabled = _unsetStoryTimeEnabled,
  }) {
    return Conversation(
      id: id,
      taId: taId ?? this.taId,
      worldId: worldId ?? this.worldId,
      note: note ?? this.note,
      messages: messages ?? this.messages,
      backgroundMode: backgroundMode ?? this.backgroundMode,
      summaries: summaries ?? this.summaries,
      archived: archived ?? this.archived,
      isGroup: isGroup ?? this.isGroup,
      groupName: groupName ?? this.groupName,
      groupPrompt: groupPrompt ?? this.groupPrompt,
      memberTaIds: memberTaIds ?? this.memberTaIds,
      activeTaId: activeTaId ?? this.activeTaId,
      identityId: identityId ?? this.identityId,
      pinned: pinned ?? this.pinned,
      bgmAnimated: bgmAnimated ?? this.bgmAnimated,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      storyTime: storyTime ?? this.storyTime,
      storyTimeEnabled: identical(storyTimeEnabled, _unsetStoryTimeEnabled)
          ? this.storyTimeEnabled
          : storyTimeEnabled as bool?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'taId': taId,
      'worldId': worldId,
      'note': note,
      'backgroundMode': backgroundMode,
      'messages': messages.map((ConversationMessage m) => m.toJson()).toList(),
      'summaries': summaries.map((ConversationSummary s) => s.toJson()).toList(),
      'archived': archived,
      'isGroup': isGroup,
      'groupName': groupName,
      'groupPrompt': groupPrompt,
      'memberTaIds': memberTaIds,
      'activeTaId': activeTaId,
      'identityId': identityId,
      'pinned': pinned,
      'bgmAnimated': bgmAnimated,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      if (storyTime != null) 'storyTime': storyTime!.toIso8601String(),
      if (storyTimeEnabled != null) 'storyTimeEnabled': storyTimeEnabled,
    };
  }

  static int _asMillis(Object? raw) =>
      raw is int ? raw : (raw is num ? raw.toInt() : 0);

  static Conversation fromJson(Map<String, dynamic> json) {
    final List<dynamic>? raw = json['messages'] as List<dynamic>?;
    final List<dynamic>? rawSummaries = json['summaries'] as List<dynamic>?;
    final String taId = (json['taId'] as String?) ?? '';
    final bool isGroup = (json['isGroup'] as bool?) ?? false;
    final List<String> rawMembers =
        (json['memberTaIds'] as List?)?.whereType<String>().toList() ?? <String>[];
    final List<String> memberTaIds = isGroup
        ? <String>[
            if (taId.isNotEmpty) taId,
            ...rawMembers.where((String id) => id != taId),
          ]
        : <String>[taId];
    final String? rawActive = json['activeTaId'] as String?;
    final String activeTaId = (rawActive != null && rawActive.isNotEmpty)
        ? rawActive
        : (memberTaIds.isNotEmpty ? memberTaIds.first : taId);
    final int rawCreatedAt = _asMillis(json['createdAt']);
    final int rawUpdatedAt = _asMillis(json['updatedAt']);
    final List<int> legacy = (rawCreatedAt > 0 && rawUpdatedAt > 0)
        ? const <int>[0, 0]
        : _legacyTimestamps(raw);
    final int createdAt = rawCreatedAt > 0 ? rawCreatedAt : legacy[0];
    final int updatedAt = rawUpdatedAt > 0 ? rawUpdatedAt : legacy[1];
    return Conversation(
      id: json['id'] as String,
      taId: taId,
      worldId: json['worldId'] as String?,
      note: (json['note'] as String?) ?? '',
      backgroundMode: (json['backgroundMode'] as String?) ?? 'none',
      messages: raw == null
          ? <ConversationMessage>[]
          : raw
              .whereType<Map<String, dynamic>>()
              .map(ConversationMessage.fromJson)
              .toList(),
      summaries: rawSummaries == null
          ? <ConversationSummary>[]
          : rawSummaries
              .whereType<Map<String, dynamic>>()
              .map(ConversationSummary.fromJson)
              .toList(),
      archived: (json['archived'] as bool?) ?? false,
      isGroup: isGroup,
      groupName: (json['groupName'] as String?) ?? '',
      groupPrompt: (json['groupPrompt'] as String?) ?? '',
      memberTaIds: memberTaIds,
      activeTaId: activeTaId,
      identityId: json['identityId'] as String?,
      pinned: (json['pinned'] as bool?) ?? false,
      bgmAnimated: (json['bgmAnimated'] as bool?) ?? false,
      createdAt: createdAt,
      updatedAt: updatedAt,
      storyTime: DateTime.tryParse((json['storyTime'] as String?) ?? ''),
      storyTimeEnabled: json['storyTimeEnabled'] as bool?,
    );
  }

  /// 老数据的两个时间戳回填。
  ///
  /// 加这两个字段之前，会话记录里只有一个数组顺序。读老数据时用「最后一条消息的
  /// 时间」当 [updatedAt]、「最早一条消息的时间」当 [createdAt]；一条消息都没有
  /// 的空会话两个都用 0，排序时按原数组下标兜底（见 `sortConversations`）。
  ///
  /// **为什么不按 JSON 的 id 顺序反推时间**：Hive 里 id 是按 upsert 追加的，看起来
  /// 像时间序，但用户拖拽排序（`reorderSubset`）会整表重写，追加序早就被打乱了。
  /// 用消息时间至少是真的，不会把一个老会话排到刚建的新会话前面。
  static List<int> _legacyTimestamps(List<dynamic>? rawMessages) {
    if (rawMessages == null || rawMessages.isEmpty) return <int>[0, 0];
    int minTs = 0;
    int maxTs = 0;
    bool seen = false;
    for (final Map<String, dynamic> m in rawMessages.whereType<Map<String, dynamic>>()) {
      final Object? raw = m['timestamp'];
      final int ts = raw is int ? raw : (raw is num ? raw.toInt() : 0);
      if (ts <= 0) continue;
      if (!seen) {
        minTs = ts;
        maxTs = ts;
        seen = true;
        continue;
      }
      if (ts < minTs) minTs = ts;
      if (ts > maxTs) maxTs = ts;
    }
    if (!seen) return <int>[0, 0];
    return <int>[minTs, maxTs];
  }
}

/// 消息类型。存的是字符串（历史数据 + 序列化稳定），比较时用类型。
///
/// 为什么要有它：`kind` 是裸字符串，全项目 28 处字面量比较（`== 'message'`、
/// `!= 'summary'`…），拼错一个字母编译器不管，只会在运行时表现为「这条消息不
/// 该出现却出现了」或「该进请求却没进」。有了枚举 + [tryOf]，比较点改成
/// `kindEnum == MessageKind.summary`，拼错直接编译失败。
///
/// 为什么用 `tryOf` 而不是 `of`：未知的 kind（老数据/未来新增）必须**保持原有语义**
/// —— 现在所有比较都是「等于某个已知值才处理」，未知值一律不匹配。返回 null 正好等价；
/// 如果默认成 `message`，未知类型会被当成普通消息塞进请求，那是行为改变。
enum MessageKind {
  message('message'),
  summary('summary'),
  summaryPrompt('summary_prompt');

  const MessageKind(this.value);

  /// 序列化进 JSON / Hive 的原始字符串。
  final String value;

  /// 原始字符串 → 类型；未知值返回 null（调用方按「不是已知类型」处理，与以前一致）。
  static MessageKind? tryOf(String raw) => switch (raw) {
    'message' => message,
    'summary' => summary,
    'summary_prompt' => summaryPrompt,
    _ => null,
  };
}
class ConversationMessage {
  const ConversationMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.timestamp,
    this.kind = 'message',
    this.summaryId,
    this.anchorMessageId,
    this.speakerTaId,
    this.attachments = const <MessageAttachment>[],
    this.thought = '',
  });

  final String id;
  final String role;
  final String text;
  final int timestamp;
  final String kind;

  /// [kind] 的类型化视图；未知值返回 null（见 [MessageKind.tryOf]）。
  MessageKind? get kindEnum => MessageKind.tryOf(kind);
  final String? summaryId;
  final String? anchorMessageId;
  final String? speakerTaId;

  /// 本条消息携带的附件（旧数据为空列表）。
  final List<MessageAttachment> attachments;

  /// 生成这条消息时的思考过程（旧数据为空串）。
  ///
  /// **只用于「查看思考」，绝不进请求上下文**：组装 payload 时只读 [text]，
  /// 正文也已由 `stripThoughtTags` 剥过标签，所以思考不会被当成上文喂回去。
  ///
  /// 之前它只存在内存里（离开聊天页即丢），于是「正文被误判成思考」那条消息
  /// 会变成一条永久空白的气泡——文本两头都没了。落库之后至少还能点开、能复制。
  final String thought;

  ConversationMessage copyWith({
    String? text,
    String? speakerTaId,
    List<MessageAttachment>? attachments,
    String? thought,
  }) {
    return ConversationMessage(
      id: id,
      role: role,
      text: text ?? this.text,
      timestamp: timestamp,
      kind: kind,
      summaryId: summaryId,
      anchorMessageId: anchorMessageId,
      speakerTaId: speakerTaId ?? this.speakerTaId,
      attachments: attachments ?? this.attachments,
      thought: thought ?? this.thought,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'role': role,
      'text': text,
      'timestamp': timestamp,
      'kind': kind,
      'summaryId': summaryId,
      'anchorMessageId': anchorMessageId,
      'speakerTaId': speakerTaId,
      // 空串不写键：绝大多数消息没有思考，没必要给每一条都塞一个空字段。
      if (thought.isNotEmpty) 'thought': thought,
      if (attachments.isNotEmpty)
        'attachments': <Map<String, dynamic>>[
          for (final MessageAttachment a in attachments) a.toJson(),
        ],
    };
  }

  static ConversationMessage fromJson(Map<String, dynamic> json) {
    return ConversationMessage(
      id: json['id'] as String,
      role: (json['role'] as String?) ?? 'user',
      text: (json['text'] as String?) ?? '',
      timestamp: (json['timestamp'] as int?) ?? 0,
      kind: (json['kind'] as String?) ?? 'message',
      summaryId: json['summaryId'] as String?,
      anchorMessageId: json['anchorMessageId'] as String?,
      speakerTaId: json['speakerTaId'] as String?,
      attachments: parseAttachments(json['attachments']),
      thought: (json['thought'] as String?) ?? '',
    );
  }
}

class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.text,
    required this.createdAt,
    required this.endMessageId,
  });

  final String id;
  final String text;
  final int createdAt;
  final String endMessageId;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'text': text,
      'createdAt': createdAt,
      'endMessageId': endMessageId,
    };
  }

  static ConversationSummary fromJson(Map<String, dynamic> json) {
    return ConversationSummary(
      id: json['id'] as String,
      text: (json['text'] as String?) ?? '',
      createdAt: (json['createdAt'] as int?) ?? 0,
      endMessageId: (json['endMessageId'] as String?) ?? '',
    );
  }
}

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
    this.pins = const <String>[],
    this.storyTime,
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

  /// 记忆钉：用户手动钉住、必须每轮都进上下文的短事实。
  final List<String> pins;

  /// 剧情内时间（"故事里现在是几点"）。
  ///
  /// 为空表示没设定过，取当前时间。「剧情时间」菜单可手动设定或跳跃，
  /// 每轮也可以按预设自动推进。
  final DateTime? storyTime;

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
    List<String>? pins,
    DateTime? storyTime,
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
      pins: pins ?? this.pins,
      storyTime: storyTime ?? this.storyTime,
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
      'pins': pins,
      if (storyTime != null) 'storyTime': storyTime!.toIso8601String(),
    };
  }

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
      pins: (json['pins'] as List?)?.whereType<String>().toList() ??
          const <String>[],
      storyTime: DateTime.tryParse((json['storyTime'] as String?) ?? ''),
    );
  }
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
    this.variants = const <String>[],
    this.activeVariant = 0,
    this.caption,
    this.thought,
  });

  final String id;
  final String role;
  final String text;
  final int timestamp;
  final String kind;
  final String? summaryId;
  final String? anchorMessageId;
  final String? speakerTaId;

  /// 多版本：这条回复的**全部**候选文本（含正在显示的 [text]）。
  /// 为空表示只有一版；有值时 `variants[activeVariant] == text`。
  final List<String> variants;

  /// 当前显示的是第几版（对应 [variants] 的下标）。
  final int activeVariant;

  /// 图片消息的「视觉描述」：由视觉模型生成，喂给聊天模型、也显示在气泡下面。
  final String? caption;

  /// 角色思考：这条回复生成前的内心活动（`<thought>` 段）。
  ///
  /// 只在界面上按需展开（长按消息 →「查看思考」），不进正文、不进上下文。
  /// 与运行期的 `ChatState.thoughtsByMessageId` 同源：前者活一次会话，这里落盘。
  final String? thought;

  /// 全部版本；没有多版本时就是单元素列表。
  List<String> get allTexts =>
      variants.isEmpty ? <String>[text] : variants;

  /// 版本数。
  int get variantCount => allTexts.length;

  /// 切换到第 [index] 版（循环），返回新消息。
  ConversationMessage withVariantIndex(int index) {
    final List<String> pool = allTexts;
    if (pool.length <= 1) return this;
    final int i = ((index % pool.length) + pool.length) % pool.length;
    return copyWith(text: pool[i], activeVariant: i);
  }

  ConversationMessage copyWith({
    String? text,
    String? speakerTaId,
    List<String>? variants,
    int? activeVariant,
    String? caption,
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
      variants: variants ?? this.variants,
      activeVariant: activeVariant ?? this.activeVariant,
      caption: caption ?? this.caption,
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
      if (variants.isNotEmpty) 'variants': variants,
      if (activeVariant != 0) 'activeVariant': activeVariant,
      if (caption != null && caption!.trim().isNotEmpty) 'caption': caption,
      if (thought != null && thought!.trim().isNotEmpty) 'thought': thought,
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
      variants: (json['variants'] as List?)?.whereType<String>().toList() ??
          const <String>[],
      activeVariant: (json['activeVariant'] as int?) ?? 0,
      caption: json['caption'] as String?,
      thought: json['thought'] as String?,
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

/// 一条「朋友圈」动态。
class Moment {
  Moment({
    required this.id,
    required this.taId,
    required this.name,
    required this.text,
    required this.at,
    this.scene = '',
    this.imageRef = '',
    this.pinned = false,
    List<String>? likes,
    List<MomentComment>? comments,
  })  : likes = likes ?? <String>[],
        comments = comments ?? <MomentComment>[];

  /// 作者角色 id；空串表示用户自己发的。
  final String taId;

  final String id;

  /// 冗余存一份名字：角色被删掉之后，动态仍然显示得出来。
  final String name;

  final String text;

  final DateTime at;

  /// 可选的场景标注，如「家里 · 雨」。
  final String scene;

  /// 配图：ImageStorage 的 ref（绝对路径），空串表示没有配图。
  final String imageRef;

  /// 置顶：置顶的动态排在流最前面，与时间无关。
  final bool pinned;

  /// 点过赞的人：角色 id，用户是 [kMeId]。
  final List<String> likes;

  final List<MomentComment> comments;

  static const String kMeId = 'me';

  bool likedByMe() => likes.contains(kMeId);

  int get likeCount => likes.length;

  Moment copyWith({
    List<String>? likes,
    List<MomentComment>? comments,
    String? imageRef,
    bool? pinned,
  }) {
    return Moment(
      id: id,
      taId: taId,
      name: name,
      text: text,
      at: at,
      scene: scene,
      imageRef: imageRef ?? this.imageRef,
      pinned: pinned ?? this.pinned,
      likes: likes ?? this.likes,
      comments: comments ?? this.comments,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'taId': taId,
        'name': name,
        'text': text,
        'at': at.toIso8601String(),
        'scene': scene,
        'imageRef': imageRef,
        'pinned': pinned,
        'likes': likes,
        'comments': comments.map((MomentComment c) => c.toJson()).toList(),
      };

  static Moment fromJson(Map<String, dynamic> json) {
    return Moment(
      id: (json['id'] as String?) ?? '',
      taId: (json['taId'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      at: DateTime.tryParse((json['at'] as String?) ?? '') ?? DateTime.now(),
      scene: (json['scene'] as String?) ?? '',
      imageRef: (json['imageRef'] as String?) ?? '',
      pinned: (json['pinned'] as bool?) ?? false,
      likes: <String>[
        for (final dynamic v in (json['likes'] as List<dynamic>? ?? <dynamic>[]))
          if (v is String) v,
      ],
      comments: <MomentComment>[
        for (final dynamic v
            in (json['comments'] as List<dynamic>? ?? <dynamic>[]))
          if (v is Map)
            MomentComment.fromJson(Map<String, dynamic>.from(v)),
      ],
    );
  }
}

/// 一条评论。
class MomentComment {
  const MomentComment({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    required this.at,
  });

  final String id;

  /// 角色 id；用户是 [Moment.kMeId]。
  final String authorId;
  final String authorName;
  final String text;
  final DateTime at;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'authorId': authorId,
        'authorName': authorName,
        'text': text,
        'at': at.toIso8601String(),
      };

  static MomentComment fromJson(Map<String, dynamic> json) {
    return MomentComment(
      id: (json['id'] as String?) ?? '',
      authorId: (json['authorId'] as String?) ?? '',
      authorName: (json['authorName'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      at: DateTime.tryParse((json['at'] as String?) ?? '') ?? DateTime.now(),
    );
  }
}

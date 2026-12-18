import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';

import '../models/moment.dart';
import '../models/service_results.dart';
import '../models/ta.dart';
import '../services/image_pick_capability.dart';
import '../services/image_storage.dart';
import '../services/moment_store.dart';
import '../state/app_controller.dart';
import '../theme/tokens.dart';
import '../widgets/fit_text.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/ta_avatar.dart';
import '../widgets/tutorial_sheet.dart';

/// 「朋友圈」：角色日常动态流。
///
/// * 动态由当前配置的模型生成，全部存在本机（[MomentStore]）；
/// * 用户可以点赞、评论、删单条、清空；
/// * 角色被删了也照样显示（名字在动态里冗余存了一份）。
/// 1.2.25 起它不再是独立 push 页，而是主应用的一个栏目（底栏一格）：
/// 内容区由本组件承担，标题栏由 [momentsSection] 装配，
/// 标题栏里的「让角色发动态」通过 [GlobalKey] 调 [MomentsBodyState.generate]。
class MomentsBody extends StatefulWidget {
  const MomentsBody({
    super.key,
    required this.controller,
    required this.busy,
  });

  final AppController controller;

  /// 生成中标记：标题栏与内容区共用一份（星星按钮换成转圈）。
  final ValueNotifier<bool> busy;

  @override
  State<MomentsBody> createState() => MomentsBodyState();
}

class MomentsBodyState extends State<MomentsBody> {
  final MomentStore _store = MomentStore.instance;

  /// 按角色筛选：空串表示全部。
  String _filter = '';

  bool get _busy => widget.busy.value;

  @override
  void initState() {
    super.initState();
    _store.load();
    _store.loadAutoDaily();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      _autoDaily();
    });
  }

  /// 「每天自动一条」：今天还没发过就让两位角色随手发一条。
  /// 失败不打扰用户，明天再试。
  Future<void> _autoDaily() async {
    if (_busy || _aliveTas.isEmpty) {
      return;
    }
    if (!await _store.autoDailyDue()) {
      return;
    }
    final List<TA> picked =
        (List<TA>.of(_aliveTas)..shuffle()).take(2).toList();
    widget.busy.value = true;
    try {
      final List<Moment> made = await _writeMoments(picked, '');
      if (made.isNotEmpty) {
        await _store.addAll(made);
      }
      await _store.markAutoDailyDone();
    } catch (_) {
      // 自动生成失败就算了，不弹窗。
    } finally {
      widget.busy.value = false;
    }
  }

  /// 给某条动态配一张图（从相册选）。
  Future<void> _attachImage(Moment m) async {
    final PickedImage? picked =
        await const DefaultImagePickCapability().pickAndCrop(context, aspect: null);
    if (picked == null) {
      return;
    }
    final String ref = await ImageStorage.instance.saveBytes(
      taId: m.taId.isEmpty ? '__moment__' : m.taId,
      slot: 'moment',
      bytes: picked.bytes,
      ext: picked.extension,
    );
    final String old = m.imageRef;
    if (old.isNotEmpty && old != ref) {
      await ImageStorage.instance.delete(old);
    }
    await _store.setImage(m.id, ref);
  }

  Widget _filterChip(String label, bool on, VoidCallback tap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: on,
        visualDensity: VisualDensity.compact,
        onSelected: (bool _) => tap(),
      ),
    );
  }

  List<TA> get _aliveTas =>
      widget.controller.tas.where((TA t) => !t.archived).toList();

  Future<void> generate() async {
    if (_busy) {
      return;
    }
    if (_aliveTas.isEmpty) {
      _toast('先去「我家」建一个角色');
      return;
    }
    final _GenRequest? req = await showModalBottomSheet<_GenRequest>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext c) => _GenerateSheet(tas: _aliveTas),
    );
    if (req == null || req.tas.isEmpty) {
      return;
    }
    widget.busy.value = true;
    try {
      final List<Moment> made = await _writeMoments(req.tas, req.topic);
      if (made.isEmpty) {
        _toast('模型这次没写出能用的动态，再试一次');
      } else {
        await _store.addAll(made);
        _toast('${made.length} 条动态已经进了朋友圈');
      }
    } catch (e) {
      _toast('生成失败：$e');
    } finally {
      widget.busy.value = false;
    }
  }

  Future<List<Moment>> _writeMoments(List<TA> picked, String topic) async {
    final StringBuffer roster = StringBuffer();
    for (final TA ta in picked) {
      roster.writeln(
        '- ${ta.name}｜性别：${ta.gender.isEmpty ? '不明' : ta.gender}｜'
        '人设：${_digest(ta.persona)}',
      );
    }
    const String system =
        '你在为角色扮演应用写「朋友圈」动态。每条动态都是某位角色在自己手机上随手发的状态：'
        '第一人称，口吻贴合该角色的人设与说话习惯，写具体的日常切片（在做什么、看到什么、'
        '想到谁），可以带一句括号里的动作或对某人的称呼。'
        '不要总结式抒情，不要分点，不要出现「作为 AI」，不要解释你在写什么。'
        '每条 30–90 个汉字。';
    final String topicLine =
        topic.trim().isEmpty ? '' : '这次的主题：${topic.trim()}\n';
    final String user = '角色如下：\n$roster$topicLine'
        '请给上面每一位角色各写一条朋友圈动态。'
        '只输出 JSON 数组，不要 Markdown 代码块、不要多余文字。格式：'
        '[{"ta":"角色名","text":"动态正文","scene":"地点·心情，可空"}]';

    final ChatCompletionResult res =
        await widget.controller.llmProvider.createChatCompletion(
      widget.controller.buildLlmRequest(
        messages: <Map<String, String>>[
          <String, String>{'role': 'system', 'content': system},
          <String, String>{'role': 'user', 'content': user},
        ],
      ),
    );
    if (!res.success) {
      throw StateError(res.errorMessage ?? '请求没成功');
    }
    return _parseMoments(res.content ?? '', picked);
  }

  List<Moment> _parseMoments(String raw, List<TA> picked) {
    String text =
        raw.replaceAll(RegExp(r'```[a-zA-Z]*'), '').replaceAll('```', '').trim();
    final int begin = text.indexOf('[');
    final int end = text.lastIndexOf(']');
    if (begin < 0 || end <= begin) {
      return <Moment>[];
    }
    text = text.substring(begin, end + 1);
    dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      return <Moment>[];
    }
    if (decoded is! List) {
      return <Moment>[];
    }
    final Random rng = Random();
    final DateTime now = DateTime.now();
    final List<Moment> out = <Moment>[];
    for (int i = 0; i < decoded.length; i++) {
      final dynamic item = decoded[i];
      if (item is! Map) {
        continue;
      }
      final String name = (item['ta'] as String? ?? '').trim();
      final String body = (item['text'] as String? ?? '').trim();
      if (body.isEmpty) {
        continue;
      }
      TA? author;
      for (final TA ta in picked) {
        if (ta.name.trim() == name) {
          author = ta;
          break;
        }
      }
      author ??= i < picked.length ? picked[i] : null;
      if (author == null) {
        continue;
      }
      // 造一点时间差：越靠后的越早，看起来是陆续发的。
      final int ago =
          (decoded.length - i - 1) * (18 + rng.nextInt(40)) + rng.nextInt(9);
      final List<String> likes = <String>[];
      for (final TA other in picked) {
        if (other.id == author.id) {
          continue;
        }
        if (rng.nextInt(100) < 45) {
          likes.add(other.id);
        }
      }
      out.add(
        Moment(
          id: 'm${now.microsecondsSinceEpoch}_$i',
          taId: author.id,
          name: author.name,
          text: body,
          at: now.subtract(Duration(minutes: ago)),
          scene: (item['scene'] as String? ?? '').trim(),
          likes: likes,
        ),
      );
    }
    return out;
  }

  String _digest(String raw) {
    final String flat = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.length <= 160) {
      return flat;
    }
    return '${flat.substring(0, 160)}…';
  }

  void _toast(String msg) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _comment(Moment moment) async {
    final TextEditingController ctrl = TextEditingController();
    final String? text = await showDialog<String>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('说点什么'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          decoration: const InputDecoration(hintText: '写一句'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(c).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(ctrl.text.trim()),
            child: const Text('发送'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (text == null || text.isEmpty) {
      return;
    }
    await _store.addComment(
      moment.id,
      MomentComment(
        id: 'c${DateTime.now().microsecondsSinceEpoch}',
        authorId: Moment.kMeId,
        authorName: '我',
        text: text,
        at: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return AnimatedBuilder(
        animation: _store,
        builder: (BuildContext context, Widget? _) {
          final List<Moment> all = _store.items;
          final List<TA> authors = <TA>[
            for (final TA ta in widget.controller.tas)
              if (all.any((Moment m) => m.taId == ta.id)) ta,
          ];
          final List<Moment> items = _store.itemsOf(_filter);
          return Column(
            children: <Widget>[
              const TutorialFirstRun(topic: TutorialService.moments),
              if (authors.isNotEmpty)
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                    children: <Widget>[
                      _filterChip(
                        '全部',
                        _filter.isEmpty,
                        () => setState(() => _filter = ''),
                      ),
                      for (final TA ta in authors)
                        _filterChip(
                          ta.name,
                          _filter == ta.id,
                          () => setState(
                            () => _filter = _filter == ta.id ? '' : ta.id,
                          ),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.photo_library_outlined,
                                size: 46,
                                color: cs.onSurfaceVariant,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                _filter.isEmpty ? '还没有动态' : '这位角色还没发过',
                                style: TextStyle(color: cs.onSurfaceVariant),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '点右上角的星，让角色发几条',
                                style: TextStyle(
                                  fontSize: AppFontSize.caption,
                                  color:
                                      cs.onSurfaceVariant.withValues(alpha: 0.75),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: AppInsets.page,
                        itemCount: items.length,
                        itemBuilder: (BuildContext context, int i) {
                          final Moment m = items[i];
                          return _MomentCard(
                            moment: m,
                            ta: widget.controller.tasById[m.taId],
                            onLike: () => _store.toggleLike(m.id, Moment.kMeId),
                            onComment: () => _comment(m),
                            onDelete: () => _store.remove(m.id),
                            onPin: () => _store.setPinned(m.id, !m.pinned),
                            onAttach: () => _attachImage(m),
                          );
                        },
                      ),
              ),
            ],
          );
        },
    );
  }
}

class _MomentCard extends StatelessWidget {
  const _MomentCard({
    required this.moment,
    required this.ta,
    required this.onLike,
    required this.onComment,
    required this.onDelete,
    required this.onPin,
    required this.onAttach,
  });

  final Moment moment;
  final TA? ta;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onDelete;
  final VoidCallback onPin;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final TextTheme ts = Theme.of(context).textTheme;
    final bool liked = moment.likedByMe();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: LiquidGlass(
        tint: cs.primary,
        borderRadius: BorderRadius.circular(18),
        blur: 14,
        child: InkWell(
          onLongPress: onDelete,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    TaAvatar(ta: ta, size: 42, borderRadius: 21),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          FitText(
                            moment.name,
                            style: ts.titleSmall
                                ?.copyWith(fontWeight: AppWeight.medium),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            moment.scene.isEmpty
                                ? _ago(moment.at)
                                : '${_ago(moment.at)} · ${moment.scene}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppFontSize.tiny,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (moment.pinned)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.push_pin, size: 13, color: cs.primary),
                        const SizedBox(width: 4),
                        Text(
                          '置顶',
                          style: TextStyle(
                            fontSize: AppFontSize.tiny,
                            color: cs.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                Text(moment.text, style: ts.bodyMedium?.copyWith(height: AppLineHeight.body)),
                if (moment.imageRef.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  _MomentImage(ref: moment.imageRef),
                ],
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    InkWell(
                      onTap: onLike,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              liked ? Icons.favorite : Icons.favorite_border,
                              size: 17,
                              color: liked ? cs.error : cs.onSurfaceVariant,
                            ),
                            if (moment.likeCount > 0) ...<Widget>[
                              const SizedBox(width: 5),
                              Text(
                                '${moment.likeCount}',
                                style: TextStyle(
                                  fontSize: AppFontSize.caption,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: onComment,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              Icons.mode_comment_outlined,
                              size: 16,
                              color: cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              moment.comments.isEmpty
                                  ? '评论'
                                  : '${moment.comments.length}',
                              style: TextStyle(
                                fontSize: AppFontSize.caption,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_horiz,
                        size: 18,
                        color: cs.onSurfaceVariant,
                      ),
                      onSelected: (String v) {
                        if (v == 'pin') {
                          onPin();
                        } else if (v == 'pic') {
                          onAttach();
                        } else if (v == 'del') {
                          onDelete();
                        }
                      },
                      itemBuilder: (BuildContext c) => <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'pin',
                          child: Text(moment.pinned ? '取消置顶' : '置顶'),
                        ),
                        const PopupMenuItem<String>(
                          value: 'pic',
                          child: Text('配图'),
                        ),
                        const PopupMenuItem<String>(
                          value: 'del',
                          child: Text('删除'),
                        ),
                      ],
                    ),
                  ],
                ),
                if (moment.comments.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surface.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (final MomentComment c in moment.comments)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text.rich(
                              TextSpan(
                                children: <InlineSpan>[
                                  TextSpan(
                                    text: '${c.authorName}：',
                                    style: TextStyle(color: cs.primary),
                                  ),
                                  TextSpan(text: c.text),
                                ],
                              ),
                              style: TextStyle(
                                fontSize: AppFontSize.caption,
                                color: cs.onSurface,
                                height: AppLineHeight.title,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _ago(DateTime at) {
    final Duration d = DateTime.now().difference(at);
    if (d.inMinutes < 1) {
      return '刚刚';
    }
    if (d.inMinutes < 60) {
      return '${d.inMinutes} 分钟前';
    }
    if (d.inHours < 24) {
      return '${d.inHours} 小时前';
    }
    if (d.inDays < 30) {
      return '${d.inDays} 天前';
    }
    final String m = at.month.toString().padLeft(2, '0');
    final String day = at.day.toString().padLeft(2, '0');
    return '${at.year}-$m-$day';
  }
}

/// 动态配图：按 ref 从本机取图，取不到就不占位置。
class _MomentImage extends StatelessWidget {
  const _MomentImage({required this.ref});

  final String ref;

  @override
  Widget build(BuildContext context) {
    final ImageProvider? p = ImageStorage.instance.providerForRef(ref);
    if (p == null) {
      return const SizedBox.shrink();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image(
        image: ResizeImage(p, width: 720),
        width: double.infinity,
        height: 190,
        fit: BoxFit.cover,
        errorBuilder: (BuildContext c, Object e, StackTrace? s) =>
            const SizedBox.shrink(),
      ),
    );
  }
}

/// 生成参数：选哪些角色 + 可选主题。
class _GenRequest {
  const _GenRequest(this.tas, this.topic);

  final List<TA> tas;
  final String topic;
}

class _GenerateSheet extends StatefulWidget {
  const _GenerateSheet({required this.tas});

  final List<TA> tas;

  @override
  State<_GenerateSheet> createState() => _GenerateSheetState();
}

class _GenerateSheetState extends State<_GenerateSheet> {
  final TextEditingController _topic = TextEditingController();
  final Set<String> _picked = <String>{};

  @override
  void initState() {
    super.initState();
    for (final TA ta in widget.tas.take(3)) {
      _picked.add(ta.id);
    }
  }

  @override
  void dispose() {
    _topic.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const FitText(
            '让谁发动态',
            style: TextStyle(fontSize: AppFontSize.subtitle, fontWeight: AppWeight.medium),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final TA ta in widget.tas)
                ChoiceChip(
                  label: Text(ta.name),
                  selected: _picked.contains(ta.id),
                  visualDensity: VisualDensity.compact,
                  onSelected: (bool on) {
                    setState(() {
                      if (on) {
                        _picked.add(ta.id);
                      } else {
                        _picked.remove(ta.id);
                      }
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _topic,
            decoration: const InputDecoration(
              labelText: '主题（可空）',
              hintText: '比如：下雨、加班、想起某个人',
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '已选 ${_picked.length} 位',
                  style: TextStyle(fontSize: AppFontSize.caption, color: cs.onSurfaceVariant),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('取消'),
              ),
              const SizedBox(width: 6),
              FilledButton(
                onPressed: _picked.isEmpty
                    ? null
                    : () {
                        final List<TA> chosen = <TA>[
                          for (final TA ta in widget.tas)
                            if (_picked.contains(ta.id)) ta,
                        ];
                        Navigator.of(context)
                            .pop(_GenRequest(chosen, _topic.text.trim()));
                      },
                child: const Text('写动态'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

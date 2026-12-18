import 'package:dna/models/conversation.dart';
import 'package:dna/services/hive_service.dart';
import 'package:dna/utils/id_utils.dart';

/// 会话这一域的**状态与写操作**（拆出 `AppController` 的第四块）。
///
/// 单聊与群聊是两个列表（历史上分开存，排序/置顶/归档各管各的），但对调用方
/// 表现为「按 id 查得到、按 id 写回不串味」。这里把两个列表连同它们之间的
/// **保护规则**一起收进来：
///
/// * 群聊身份由创建时决定。单聊形态的 payload 写到已有群聊 id 上时，必须把
///   群聊专属字段（成员、群名、群设定、当前发言人）从**库里的旧值**还原 ——
///   单聊 payload 对它们「没有主张」，直接落库等于拿「没有意见」覆盖真实数据
///   （Hive 按 id 覆盖，成员/群设定/说话人标注会一起消失，且不报错）。
///
/// 通知不在这里发：构造时传 `onChanged`，由 `AppController` 接到
/// `AppChange.data`。
class ConversationStore {
  ConversationStore({
    required HiveService hive,
    required void Function() onChanged,
  }) : _hive = hive,
       _onChanged = onChanged;

  final HiveService _hive;
  final void Function() _onChanged;

  List<Conversation> _singles = <Conversation>[];
  List<Conversation> _groups = <Conversation>[];

  /// 用户在「自由排列」模式下拖出来的**槽位顺序**（单聊 id 的先后）。
  ///
  /// 它和 [_singles] 是两个东西：[_singles] 只是存一堆记录，怎么显示由排序模式
  /// 决定；本表只被拖拽改写。切到「最近更新」时这里**原样保留**，切回自由排列
  /// 仍然按它显示 —— 这就是「切模式先记槽位、切回来恢复」的实现。
  ///
  /// 不进槽位表的 id 一律追加到末尾（见 [sortConversations]），所以老数据、导入的
  /// 会话也永远不会因为「不在这张表里」被藏起来。
  List<String> _manualOrder = <String>[];

  List<Conversation> get items => List<Conversation>.unmodifiable(_singles);
  List<String> get manualOrder => List<String>.unmodifiable(_manualOrder);
  List<Conversation> get groups => List<Conversation>.unmodifiable(_groups);
  List<Conversation> get all => <Conversation>[..._singles, ..._groups];

  Conversation? byId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final Conversation c in _singles) {
      if (c.id == id) return c;
    }
    for (final Conversation c in _groups) {
      if (c.id == id) return c;
    }
    return null;
  }

  Conversation? groupById(String id) {
    for (final Conversation c in _groups) {
      if (c.id == id) return c;
    }
    return null;
  }

  bool isKnownGroupId(String id) =>
      _groups.any((Conversation item) => item.id == id);

  /// 整体替换（启动加载 / 导入 / 清空数据）。不落盘、不通知。
  ///
  /// [manualOrder] 同样来自启动加载；不传就沿用当前槽位表（导入时槽位表单独写）。
  void replaceAll({
    required Iterable<Conversation> singles,
    required Iterable<Conversation> groups,
    Iterable<String>? manualOrder,
  }) {
    _singles = List<Conversation>.from(singles);
    _groups = List<Conversation>.from(groups);
    if (manualOrder != null) {
      _manualOrder = List<String>.from(manualOrder);
    }
  }

  /// 整体替换群聊列表（跨域收尾用：删角色后把成员摘干净）。不落盘、不通知。
  void replaceGroups(Iterable<Conversation> groups) {
    _groups = List<Conversation>.from(groups);
  }

  /// 把一条会话的 [Conversation.updatedAt] 刷到 [now]（如果它比原来新）。
  ///
  /// **所有写入口都必须经过这里**，否则「最近更新」排序会把这条会话钉在原地：
  /// 聊天页、摘要、分叉、导入各有各的 `upsertConversation` 调用点，漏一处就是
  /// 「说了话但列表不动」—— 用户报的就是这个症状。
  ///
  /// 不动 [Conversation.createdAt]：创建时间只写一次，重写会把老会话排到最前/最底。
  static Conversation _touch(Conversation c, {int? now}) {
    final int stamp = now ?? DateTime.now().millisecondsSinceEpoch;
    final int createdAt = c.createdAt > 0 ? c.createdAt : stamp;
    final int updatedAt = c.updatedAt > stamp ? c.updatedAt : stamp;
    if (createdAt == c.createdAt && updatedAt == c.updatedAt) return c;
    return c.copyWith(createdAt: createdAt, updatedAt: updatedAt);
  }

  /// 写回会话。群聊 id 上的单聊 payload 会被还原成群聊（见类注释）。
  Future<void> upsert(Conversation conversation) async {
    if (conversation.isGroup) {
      await upsertGroup(conversation);
      return;
    }
    if (isKnownGroupId(conversation.id)) {
      await upsertGroup(_restoreGroupFields(conversation));
      return;
    }
    // 写入口统一在这里盖章：
    // * 已有会话 = 内容变了（发消息、改备注、摘要…），刷活动时间；
    // * 新会话 = 只补空缺（createdAt/updatedAt 为 0 时取现在）。
    //
    // 第二条是**兜底**，不是重复劳动：创建页、导入、外部工具里只要有任何一个
    // 构造点忘了写时间戳，这条会话就会带着 0 进去，在「最近更新」里永远沉到
    // 最底下 —— 那正是用户报的那个症状。在这里盖一次，漏了也不至于消失。
    conversation = _touch(conversation);
    final int index = _singles.indexWhere((Conversation item) => item.id == conversation.id);
    if (index == -1) {
      _singles = <Conversation>[..._singles, conversation];
      // 新建 = 在自由排列里排到最下面。只在**新 id** 时追加槽位：已有的 id
      // 再次 upsert（发一条消息、改个备注）绝不动槽位，否则每说一句就重排。
      _manualOrder = <String>[..._manualOrder, conversation.id];
    } else {
      final List<Conversation> updated = <Conversation>[..._singles];
      updated[index] = conversation;
      _singles = updated;
    }
    await _hive.upsertConversation(conversation);
    _onChanged();
  }

  Future<void> upsertGroup(Conversation conversation) async {
    if (!conversation.isGroup) {
      conversation = conversation.copyWith(isGroup: true);
    }
    final int index =
        _groups.indexWhere((Conversation item) => item.id == conversation.id);
    // 与单聊同一口径：已有群聊刷活动时间，新群聊补空缺。
    conversation = _touch(conversation);
    if (index == -1) {
      _groups = <Conversation>[..._groups, conversation];
      _manualOrder = <String>[..._manualOrder, conversation.id];
    } else {
      final List<Conversation> updated = <Conversation>[..._groups];
      updated[index] = conversation;
      _groups = updated;
    }
    await _hive.upsertConversation(conversation);
    _onChanged();
  }

  Conversation _restoreGroupFields(Conversation incoming) {
    final Conversation? stored = groupById(incoming.id);
    if (stored == null) {
      return incoming.copyWith(isGroup: true);
    }
    return incoming.copyWith(
      isGroup: true,
      memberTaIds: stored.memberTaIds,
      activeTaId: stored.activeTaId,
      groupName: stored.groupName,
      groupPrompt: stored.groupPrompt,
    );
  }

  Future<void> delete(String id) async {
    _singles = _singles.where((Conversation item) => item.id != id).toList();
    await _dropFromManualOrder(id);
    await _hive.deleteConversation(id);
    _onChanged();
  }

  Future<void> deleteGroup(String id) async {
    _groups = _groups.where((Conversation item) => item.id != id).toList();
    await _dropFromManualOrder(id);
    await _hive.deleteConversation(id);
    _onChanged();
  }

  Future<void> setArchived({required String id, required bool archived}) =>
      _updateSingle(id, (Conversation c) => c.copyWith(archived: archived),
          (Conversation c) => c.archived == archived);

  Future<void> setPinned({required String id, required bool pinned}) =>
      _updateSingle(id, (Conversation c) => c.copyWith(pinned: pinned),
          (Conversation c) => c.pinned == pinned);

  Future<void> setGroupPinned({required String id, required bool pinned}) =>
      _updateGroup(id, (Conversation c) => c.copyWith(pinned: pinned),
          (Conversation c) => c.pinned == pinned);

  Future<void> setGroupArchived({
    required String id,
    required bool archived,
  }) =>
      _updateGroup(id, (Conversation c) => c.copyWith(archived: archived),
          (Conversation c) => c.archived == archived);

  Future<void> _updateSingle(
    String id,
    Conversation Function(Conversation) change,
    bool Function(Conversation) isNoop,
  ) async {
    final int index = _singles.indexWhere((Conversation item) => item.id == id);
    if (index == -1) return;
    final Conversation current = _singles[index];
    if (isNoop(current)) return;
    final List<Conversation> updated = <Conversation>[..._singles];
    updated[index] = change(current);
    _singles = updated;
    await _hive.upsertConversation(updated[index]);
    _onChanged();
  }

  Future<void> _updateGroup(
    String id,
    Conversation Function(Conversation) change,
    bool Function(Conversation) isNoop,
  ) async {
    final int index = _groups.indexWhere((Conversation item) => item.id == id);
    if (index == -1) return;
    final Conversation current = _groups[index];
    if (isNoop(current)) return;
    final List<Conversation> updated = <Conversation>[..._groups];
    updated[index] = change(current);
    _groups = updated;
    await _hive.upsertConversation(updated[index]);
    _onChanged();
  }

  /// 复制一个会话：全新会话 id 与消息 id，其余（角色、世界、身份、群成员、
  /// 消息、摘要）与源一致。副本不置顶、不归档，插在源之后。返回副本 id。
  Future<String> duplicate(String id) async {
    final Conversation? source = byId(id);
    if (source == null) {
      throw StateError('会话不存在：$id');
    }
    final String newConvId = _uniqueId();
    final Conversation copy = Conversation(
      id: newConvId,
      taId: source.taId,
      worldId: source.worldId,
      note: source.note.trim().isEmpty ? '副本' : '${source.note}（副本）',
      messages: source.messages
          .map(
            (ConversationMessage m) => ConversationMessage(
              id: newId(),
              role: m.role,
              text: m.text,
              timestamp: m.timestamp,
              kind: m.kind,
              summaryId: m.summaryId,
              anchorMessageId: m.anchorMessageId,
              speakerTaId: m.speakerTaId,
            ),
          )
          .toList(),
      backgroundMode: source.backgroundMode,
      summaries: source.summaries
          .map(
            (ConversationSummary s) => ConversationSummary(
              id: newId(),
              text: s.text,
              createdAt: s.createdAt,
              endMessageId: s.endMessageId,
            ),
          )
          .toList(),
      archived: false,
      isGroup: source.isGroup,
      groupName: source.groupName,
      groupPrompt: source.groupPrompt,
      memberTaIds: source.memberTaIds,
      activeTaId: source.activeTaId,
      identityId: source.identityId,
      pinned: false,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );

    if (copy.isGroup) {
      final int at = _groups.indexWhere((Conversation c) => c.id == id);
      final List<Conversation> updated = <Conversation>[..._groups];
      updated.insert(at == -1 ? updated.length : at + 1, copy);
      _groups = updated;
    } else {
      final int at = _singles.indexWhere((Conversation c) => c.id == id);
      final List<Conversation> updated = <Conversation>[..._singles];
      updated.insert(at == -1 ? updated.length : at + 1, copy);
      _singles = updated;
    }
    // 副本插在源之后，槽位表同步。和 upsert 的新 id 分支不同：这里必须**紧跟在
    // 源后面**（而不是排到最底下），否则复制出来的会话会跑到列表另一端。
    final int slot = _manualOrder.indexOf(id);
    _manualOrder = <String>[
      ..._manualOrder.sublist(0, slot == -1 ? _manualOrder.length : slot + 1),
      newConvId,
      if (slot != -1) ..._manualOrder.sublist(slot + 1),
    ];
    await _persistManualOrder();
    await _hive.upsertConversation(copy);
    _onChanged();
    return newConvId;
  }

  String _uniqueId() {
    final Set<String> existing = <String>{
      for (final Conversation c in _singles) c.id,
      for (final Conversation c in _groups) c.id,
    };
    String id = newId();
    while (existing.contains(id)) {
      id = newId();
    }
    return id;
  }

  /// 拖拽结束后写入槽位顺序：单聊列表里属于这些 id 的那一段按 [orderedIds] 排，
  /// 其余（群聊、不在本次可见集合里的单聊）保持原位。
  ///
  /// 注意写的是 [_manualOrder]，**不是** [_singles]。改成写槽位表之后，拖拽只在
  /// 「自由排列」模式下生效，切到「最近更新」也不会把拖拽结果冲掉；落盘也从
  /// 「整表重写会话」变成「一个 box 写一个字符串」，不再因为拖动一下就把全部
  /// 会话重新序列化一遍。
  Future<void> reorderSubset(List<String> orderedIds) async {
    if (orderedIds.isEmpty) return;
    final Set<String> subset = orderedIds.toSet();
    if (subset.length != orderedIds.length) return;
    final Set<String> known = <String>{
      for (final Conversation c in _singles) c.id,
      for (final Conversation c in _groups) c.id,
    };
    for (final String id in orderedIds) {
      if (!known.contains(id)) return;
    }
    final List<String> current = _currentManualOrder();
    int cursor = 0;
    final List<String> next = <String>[];
    for (final String id in current) {
      if (!subset.contains(id)) {
        next.add(id);
        continue;
      }
      next.add(orderedIds[cursor]);
      cursor += 1;
    }
    // 拖拽只写「槽位表」，**不动存储顺序**。
    //
    // 两张表各管一件事：`dna_order` 决定记录从库里读出来的默认顺序（存储层，
    // 由新建/导入维护）；这张槽位表决定「自由排列」这一种排法（视图层）。
    // 拖拽只影响后者，没有理由去改库里的默认顺序 —— 改了也不会更对，反而让
    // 「切模式 / 重启」两处状态多一个需要保持同步的地方。
    _manualOrder = next;
    await _persistManualOrder();
    _onChanged();
  }

  /// 当前生效的槽位顺序：以 [_manualOrder] 为主，把还没进表的 id 追加到末尾。
  ///
  /// 追加顺序用会话自己的 createdAt（再退到 updatedAt），不用 [_singles] 的下标 ——
  /// 下标本身就不是时间序（老数据重排过），拿它当兜底会排出一个「半对半错」的顺序。
  List<String> _currentManualOrder() {
    final Map<String, Conversation> byId = <String, Conversation>{
      for (final Conversation c in _singles) c.id: c,
      for (final Conversation c in _groups) c.id: c,
    };
    final List<String> ordered = <String>[];
    final Set<String> seen = <String>{};
    for (final String id in _manualOrder) {
      if (byId.containsKey(id) && seen.add(id)) ordered.add(id);
    }
    final List<Conversation> missing = byId.values
        .where((Conversation c) => !seen.contains(c.id))
        .toList()
      ..sort((Conversation a, Conversation b) {
        final int byCreated = a.createdAt.compareTo(b.createdAt);
        if (byCreated != 0) return byCreated;
        return a.id.compareTo(b.id);
      });
    ordered.addAll(missing.map((Conversation c) => c.id));
    return ordered;
  }

  /// 把两个列表整体落盘（导入流程改完列表后调用）。
  Future<void> persist() => _hive.saveConversations(<Conversation>[..._singles, ..._groups]);

  /// 把当前的 [_manualOrder] 规范化后落盘（启动加载 / 导入收尾调用）。
  Future<void> syncManualOrder([Iterable<String>? incoming]) async {
    if (incoming != null) {
      _manualOrder = List<String>.from(incoming);
    }
    _manualOrder = _currentManualOrder();
    await _persistManualOrder();
  }

  Future<void> _dropFromManualOrder(String id) async {
    if (!_manualOrder.contains(id)) return;
    _manualOrder = _manualOrder.where((String e) => e != id).toList();
    await _persistManualOrder();
  }

  Future<void> _persistManualOrder() => _hive.saveConversationManualOrder(_manualOrder);
}

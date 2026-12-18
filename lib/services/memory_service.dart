import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/id_utils.dart';

/// 一条长期记忆：角色记住的关于用户（或彼此关系）的零散事实。
class MemoryEntry {
  const MemoryEntry({
    required this.id,
    required this.taId,
    required this.text,
    required this.createdAt,
    this.kind = 'fact',
  });

  final String id;
  final String taId;
  final String text;
  final int createdAt;
  final String kind;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'taId': taId,
        'text': text,
        'createdAt': createdAt,
        'kind': kind,
      };

  static MemoryEntry? fromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final String id = (raw['id'] as String?)?.trim() ?? '';
    final String taId = (raw['taId'] as String?)?.trim() ?? '';
    final String text = (raw['text'] as String?)?.trim() ?? '';
    if (id.isEmpty || taId.isEmpty || text.isEmpty) {
      return null;
    }
    return MemoryEntry(
      id: id,
      taId: taId,
      text: text,
      createdAt: (raw['createdAt'] as num?)?.toInt() ?? 0,
      kind: (raw['kind'] as String?) ?? 'fact',
    );
  }
}

/// 长期记忆库：按角色存零散事实，聊天时按需注入系统提示词。
///
/// 与「对话摘要」不同：摘要滚的是剧情，快照整个对话；这里只留一句句
/// 长期有效的事实（「他讨厌香菜」「养了只叫团子的猫」），换会话也不会丢。
class MemoryService {
  MemoryService._();

  static final MemoryService instance = MemoryService._();

  static const String _entriesKey = 'ta_memories_v1';
  static const String _enabledKey = 'ta_memories_enabled';

  /// 注入时每条最大字数，超长截断，避免一条记忆吃掉整个预算。
  static const int _maxEntryChars = 60;

  /// 每次注入最多带多少条（最新的优先）。
  static const int _maxInjectEntries = 40;

  final List<MemoryEntry> _entries = <MemoryEntry>[];
  bool _loaded = false;
  bool _enabled = true;

  bool get enabled => _enabled;

  Future<void> ensureLoaded() async {
    if (_loaded) {
      return;
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_enabledKey) ?? true;
    final String? raw = prefs.getString(_entriesKey);
    _entries.clear();
    if (raw != null && raw.isNotEmpty) {
      try {
        final Object? decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final Object? item in decoded) {
            final MemoryEntry? e = MemoryEntry.fromJson(item);
            if (e != null) {
              _entries.add(e);
            }
          }
        }
      } catch (_) {
        // 坏数据当作空库，别让记忆库拖死启动。
      }
    }
    _loaded = true;
  }

  Future<void> _persist() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _entriesKey,
      jsonEncode(_entries.map((MemoryEntry e) => e.toJson()).toList()),
    );
  }

  Future<void> setEnabled(bool value) async {
    await ensureLoaded();
    _enabled = value;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, value);
  }

  /// 某个角色的全部记忆（最新在前）。
  List<MemoryEntry> forTa(String taId) {
    final List<MemoryEntry> out =
        _entries.where((MemoryEntry e) => e.taId == taId).toList();
    out.sort((MemoryEntry a, MemoryEntry b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  static String _norm(String s) => s.trim().toLowerCase();

  /// 追加一条；重复文本直接跳过，返回 null。
  Future<MemoryEntry?> add(String taId, String text, {String kind = 'fact'}) async {
    await ensureLoaded();
    final String t = text.trim().replaceAll('\n', ' ');
    if (taId.trim().isEmpty || t.isEmpty) {
      return null;
    }
    final String n = _norm(t);
    for (final MemoryEntry e in _entries) {
      if (e.taId == taId && _norm(e.text) == n) {
        return null;
      }
    }
    final MemoryEntry entry = MemoryEntry(
      id: newId(),
      taId: taId,
      text: t.length > 120 ? t.substring(0, 120) : t,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      kind: kind,
    );
    _entries.add(entry);
    await _persist();
    return entry;
  }

  /// 批量追加（模型抽取的一批），返回真正新增的条数。
  Future<int> addMany(String taId, List<String> texts, {String kind = 'fact'}) async {
    int added = 0;
    for (final String t in texts) {
      final MemoryEntry? e = await add(taId, t, kind: kind);
      if (e != null) {
        added++;
      }
    }
    return added;
  }

  Future<void> remove(String id) async {
    await ensureLoaded();
    _entries.removeWhere((MemoryEntry e) => e.id == id);
    await _persist();
  }

  Future<void> clearTa(String taId) async {
    await ensureLoaded();
    _entries.removeWhere((MemoryEntry e) => e.taId == taId);
    await _persist();
  }

  /// 拼给系统提示词用的记忆正文（空字符串 = 不注入）。
  String promptTextFor(String taId) {
    if (!_enabled) {
      return '';
    }
    final List<MemoryEntry> list = forTa(taId);
    if (list.isEmpty) {
      return '';
    }
    final List<MemoryEntry> picked = list.take(_maxInjectEntries).toList();
    final StringBuffer sb = StringBuffer();
    sb.writeln('【长期记忆】（你之前记住的关于对方的事。自然用，不必逐条复述，不要念出条目格式，不要编造没写在这里的事）');
    for (final MemoryEntry e in picked) {
      String t = e.text.replaceAll('\n', ' ');
      if (t.length > _maxEntryChars) {
        t = t.substring(0, _maxEntryChars);
      }
      sb.writeln('- $t');
    }
    return sb.toString().trimRight();
  }
}

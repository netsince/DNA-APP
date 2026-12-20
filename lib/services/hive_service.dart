import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:hive_flutter/hive_flutter.dart';
import 'migration_backup.dart';
import '../models/ta.dart';
import '../models/user_identity.dart';
import '../models/world.dart';
import '../models/conversation.dart';

/// 本地存储（Hive）。
///
/// ## 为什么每条记录用 id 当键、顺序另存一张表
///
/// 早先这四个 box 是**按下标**存的（`'0'`、`'1'`…），于是「改一条」只能这么写：
///
/// ```dart
/// final all = await getConversations();   // 把库里每一条都解一遍
/// final index = all.indexWhere((c) => c.id == id);
/// await box.putAt(index, json);           // 才改这一条
/// ```
///
/// 代价是**每次保存都要解码整个库**。实测 20 个 600 轮的会话（8.7 MB）单次保存
/// 要 205 ms，而这条路径每轮回复结束时都会走一遍 —— 用户感受到的就是「聊得越多，
/// 发一条卡一下」。
///
/// 改成 id 当键后 `put`/`delete` 都是 O(1)，不用先读全表。**但光换键不够**：
/// Hive 内部对键做有序存放，`box.values` 是按 id 排序出来的，而不是写入顺序。
/// 直接换键会让列表按 uuid 大小重排，等于把用户的会话顺序洗掉。
///
/// 所以顺序单独存一张表（[_orderBox]，一类记录一个 id 数组）：
///
/// * 读：先取顺序表，再按它取记录（每次启动一次，本来就要读全量）；
/// * 改一条：写记录 + 必要时往顺序表追加一个 id；
/// * 删一条：删记录 + 从顺序表摘掉；
/// * 排序：只重写顺序表（几十 KB），不重写记录。
///
/// ## 迁移
///
/// 老数据是下标键，启动时迁移一次：按原键顺序读出 → 按记录里的 `id` 重写键 →
/// 把这份顺序写进顺序表 → 落版本标记。标记在 [_metaBox]，**不靠「键是不是数字」
/// 猜**（id 是 uuid v4，但历史数据里不排除有数字 id，猜错会丢记录）。
class HiveService {
  static const String _tasBox = 'tas';
  static const String _identitiesBox = 'identities';
  static const String _worldsBox = 'worlds';
  static const String _conversationsBox = 'conversations';
  static const String _settingsBox = 'settings';

  /// 迁移标记（`Box<int>`）。只放极小的元数据，不和业务数据混。
  static const String _metaBox = 'dna_meta';
  static const String _schemaPrefix = 'schema.';

  /// 显示顺序（`Box<String>`）：`order.<box>` → id 数组的 JSON。
  static const String _orderBox = 'dna_order';
  static const String _orderPrefix = 'order.';

  /// 1 = 下标键（历史格式）；2 = id 键 + 顺序表。
  static const int _schemaIdKeys = 2;
  static const int _schemaLegacy = 1;

  /// 「迁移中」标记（`Box<int>` 里的时间戳）：有它说明上次迁移没走完，
  /// 下次启动要先用备份还原再重迁。
  static const String _migratingPrefix = 'migrating.';

  static const String _orderTas = '$_orderPrefix$_tasBox';
  static const String _orderWorlds = '$_orderPrefix$_worldsBox';
  static const String _orderIdentities = '$_orderPrefix$_identitiesBox';
  static const String _orderConversations = '$_orderPrefix$_conversationsBox';

  /// 「自由排列」的槽位顺序（**另一回事**，别和上面的显示顺序表混淆）。
  ///
  /// `order.<box>` 决定「记录从库里读出来是什么顺序」，是**存储层**的事；
  /// 这一张存的是用户在「自由排列」模式下拖出来的槽位，是**视图层**的事。
  /// 分开是刻意的：切到「最近更新」时槽位原样保留，切回来还是那个顺序。
  static const String _conversationOrderBox = 'conversation_order';
  static const String _conversationOrderKey = 'manual';

  /// 迁移只跑一次；并发调用共用同一个 Future，避免两个写入口同时迁移。
  Future<void>? _migrated;

  Future<void> init() async {
    if (kIsWeb) {
      // Web 无文件系统：Hive 直接使用 IndexedDB，路径参数在 Web 上被忽略。
      Hive.init('dna');
    } else {
      await Hive.initFlutter();
    }
    await _ensureIdKeyed();
  }

  /// 打开业务 box 前统一走这里：保证迁移与自愈都已经跑过。
  ///
  /// 不只在 [init] 里跑，是因为测试与外部调用可能绕过 init；漏掉就会出现
  /// 「下标键 + id 键」混在一起，读出来就是重复记录。
  Future<Box<String>> _openBox(String name) async {
    await _ensureIdKeyed();
    return Hive.openBox<String>(name);
  }

  Future<void> _ensureIdKeyed() => _migrated ??= _migrateAll();

  static const List<(String, String)> _boxes = <(String, String)>[
    (_tasBox, _orderTas),
    (_worldsBox, _orderWorlds),
    (_identitiesBox, _orderIdentities),
    (_conversationsBox, _orderConversations),
  ];

  Future<void> _migrateAll() async {
    for (final (String box, String order) in _boxes) {
      await _migrateBoxToIdKeys(box, order);
    }
    // 0.4.2 / 0.4.3 已经写过完成标记，但当时只迁了字符串键：
    // 旧实现的 `box.add()` 留下的是**整数键**，会被 `whereType<String>()` 跳过，
    // 混合键的 box 里还会被随后的 `clear()` 一起清掉（这就是数据丢失的根因）。
    // 这里无条件再扫一遍，把仍在本地的整数键记录就地补写成 id 键。
    for (final (String box, String order) in _boxes) {
      await _healNonIdKeys(box, order);
    }
  }

  /// 一条待写入的记录：`key` 是最终写进 box 的键，`id` 是顺序表里的 id。
  ///
  /// 越界情况（记录里没有 id、或两条记录撞到同一个 id）都要保留数据，
  /// 宁可让 UI 出现重复，也不能在迁移里丢东西。
  ({String id, String value}) _entryOf(Object? key, String raw, Set<String> used) {
    String id = '';
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) {
        final Object? rawId = decoded['id'];
        if (rawId is String && rawId.isNotEmpty) id = rawId;
      }
    } catch (_) {
      // 解不开的记录是坏数据：保留原键，宁可留着也不要静默丢掉用户的东西。
      debugPrint('[hive] 迁移时遇到无法解析的记录，保留原键 $key');
    }
    if (id.isEmpty) {
      id = key is String && key.isNotEmpty ? key : 'legacy_$key';
    }
    if (used.contains(id)) {
      // 重复 id：换一个唯一键继续用，绝不合并/丢弃。
      int n = 2;
      while (used.contains('$id#dup$n')) {
        n += 1;
      }
      debugPrint('[hive] 迁移时发现重复 id $id，改用 $id#dup$n');
      id = '$id#dup$n';
    }
    used.add(id);
    return (id: id, value: raw);
  }

  /// 读出 box 里的全部条目（**整数键也算**），按原键顺序。
  List<({String id, String value})> _collectEntries(Box<String> box) {
    final Set<String> used = <String>{};
    final List<({String id, String value})> out = <({String id, String value})>[];
    for (final Object? key in box.keys) {
      final String? raw = box.get(key);
      if (raw == null) continue;
      out.add(_entryOf(key, raw, used));
    }
    return out;
  }

  String _backupFileName(String boxName) => 'migration_$boxName.json';

  /// 迁移/自愈前把原始内容落一份备份。**只写一次**：最早那份才是原始状态。
  Future<void> _backupBoxOnce(String boxName) async {
    try {
      final Box<String> box = await Hive.openBox<String>(boxName);
      if (box.isEmpty) return;
      final List<Map<String, String>> rows = <Map<String, String>>[];
      for (final Object? key in box.keys) {
        final String? raw = box.get(key);
        if (raw == null) continue;
        rows.add(<String, String>{'key': key.toString(), 'isInt': (key is int).toString(), 'value': raw});
      }
      await writeMigrationBackupIfAbsent(
        _backupFileName(boxName),
        jsonEncode(<String, Object>{'box': boxName, 'rows': rows}),
      );
    } catch (e) {
      debugPrint('[hive] 迁移前备份 $boxName 失败：$e');
    }
  }

  /// 用备份还原 box（只在上次迁移被打断时调用）。
  ///
  /// 还原是**合并**而不是覆盖：备份里的条目 + 当前 box 里备份没有的条目。
  /// 因为中断后用户可能又写了新记录，直接覆盖会把它们也抹掉。
  Future<void> _restoreFromBackup(String boxName) async {
    try {
      final String? raw = await readMigrationBackup(_backupFileName(boxName));
      if (raw == null) return;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final Object? rows = decoded['rows'];
      if (rows is! List) return;

      final Box<String> box = await Hive.openBox<String>(boxName);
      final Set<String> present = <String>{for (final Object? k in box.keys) k.toString()};
      for (final Object? row in rows) {
        if (row is! Map) continue;
        final Object? k = row['key'];
        final Object? v = row['value'];
        if (k == null || v is! String) continue;
        final String keyText = k.toString();
        if (present.contains(keyText)) continue;
        final bool isInt = row['isInt'] == 'true';
        await box.put(isInt ? int.tryParse(keyText) ?? keyText : keyText, v);
        present.add(keyText);
      }
      debugPrint('[hive] 已用迁移备份还原 $boxName');
    } catch (e) {
      debugPrint('[hive] 用备份还原 $boxName 失败：$e');
    }
  }

  /// 把 [boxName] 从「下标/整数键」迁到「id 键 + 顺序表」。
  ///
  /// 安全性要求（0.4.4 重写）：
  /// 1. 迁之前先备份原始内容，中途被打断下次启动能还原后重来；
  /// 2. 整数键和字符串键**都要迁**（旧实现只认字符串键，整数键直接被 clear 掉）；
  /// 3. 全程幂等：重复执行结果一致。
  Future<void> _migrateBoxToIdKeys(String boxName, String orderKey) async {
    final Box<int> meta = await Hive.openBox<int>(_metaBox);
    final int state = meta.get('$_schemaPrefix$boxName') ?? _schemaLegacy;
    if (state >= _schemaIdKeys) return;

    final String migratingKey = '$_migratingPrefix$boxName';
    if (meta.get(migratingKey) != null) {
      // 上次迁移没走完，box 可能只剩半截：先还原，再从头迁。
      await _restoreFromBackup(boxName);
      await meta.delete(migratingKey);
    }

    await _backupBoxOnce(boxName);
    await meta.put(migratingKey, DateTime.now().millisecondsSinceEpoch);

    final Box<String> box = await Hive.openBox<String>(boxName);
    final List<({String id, String value})> entries = _collectEntries(box);
    await box.clear();
    for (final ({String id, String value}) e in entries) {
      await box.put(e.id, e.value);
    }
    await _writeOrder(orderKey, <String>[for (final ({String id, String value}) e in entries) e.id]);
    await meta.put('$_schemaPrefix$boxName', _schemaIdKeys);
    await meta.delete(migratingKey);
  }

  /// 自愈：把 box 里**不是 id 键**的记录就地补写成 id 键。
  ///
  /// 这是给「已经升到 0.4.2/0.4.3、数据被跳过」的用户用的：
  /// 那些记录还留在本地，只是读不到。修完就能显示出来。
  Future<void> _healNonIdKeys(String boxName, String orderKey) async {
    final Box<String> box = await Hive.openBox<String>(boxName);
    if (box.isEmpty) return;

    bool needsHeal = false;
    for (final Object? key in box.keys) {
      final String? raw = box.get(key);
      if (raw == null) continue;
      if (key is! String) {
        needsHeal = true;
        break;
      }
      String id = '';
      try {
        final Object? decoded = jsonDecode(raw);
        if (decoded is Map) {
          final Object? rawId = decoded['id'];
          if (rawId is String) id = rawId;
        }
      } catch (_) {}
      if (id != key) {
        needsHeal = true;
        break;
      }
    }
    if (!needsHeal) return;

    await _backupBoxOnce(boxName);
    final List<String> oldOrder = await _readOrder(orderKey);
    final List<({String id, String value})> entries = _collectEntries(box);
    await box.clear();
    for (final ({String id, String value}) e in entries) {
      await box.put(e.id, e.value);
    }

    // 顺序：旧顺序里还活着的按原序在前，其余按读取顺序追加。
    final Set<String> alive = <String>{for (final ({String id, String value}) e in entries) e.id};
    final List<String> merged = <String>[
      for (final String id in oldOrder)
        if (alive.remove(id)) id,
      for (final ({String id, String value}) e in entries)
        if (alive.remove(e.id)) e.id,
    ];
    await _writeOrder(orderKey, merged);
    debugPrint('[hive] $boxName 自愈完成：补写 ${entries.length} 条记录');
  }

  // ---------------- 顺序表 ----------------

  Future<List<String>> _readOrder(String orderKey) async {
    final Box<String> box = await Hive.openBox<String>(_orderBox);
    final String? raw = box.get(orderKey);
    if (raw == null || raw.isEmpty) return <String>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return <String>[];
      return decoded.whereType<String>().toList();
    } catch (_) {
      // 顺序表坏了不能让记录消失：返回空表，读取时会按「不在表里」追加到末尾。
      return <String>[];
    }
  }

  Future<void> _writeOrder(String orderKey, List<String> ids) async {
    final Box<String> box = await Hive.openBox<String>(_orderBox);
    await box.put(orderKey, jsonEncode(ids));
  }

  /// 读全量并按顺序表排好。不在顺序表里的记录追加到末尾，并顺手补正顺序表。
  Future<List<T>> _readAllOrdered<T>({
    required String boxName,
    required String orderKey,
    required T Function(String json) parse,
  }) async {
    final Box<String> box = await _openBox(boxName);
    final Map<String, String> byId = <String, String>{};
    // 键类型不做假设：自愈之后这里应该全是 id 键，但万一还有整数键
    // （比如自愈被跳过的极端情况），也要读出来，不能让它变「看不见」。
    final Set<String> usedIds = <String>{};
    for (final Object? key in box.keys) {
      final String? raw = box.get(key);
      if (raw == null) continue;
      byId[_entryOf(key, raw, usedIds).id] = raw;
    }

    final List<String> order = await _readOrder(orderKey);
    final List<T> result = <T>[];
    final List<String> healed = <String>[];

    /// 单条记录解不开时**跳过这一条，不连累整份列表**。
    ///
    /// 早先是 `map(parse)`，一条坏 JSON 就让整个 `getTas()` 抛异常 —— 用户看到的是
    /// 角色列表、会话列表全空（数据其实还在）。跳过后只少那一条，其余照常用。
    /// 记录本身留在 box 里不删，等以后能修的时候还在。
    T? tryParse(String raw, String id) {
      try {
        return parse(raw);
      } catch (e) {
        debugPrint('[hive] $boxName 里 id=$id 的记录无法解析，已跳过：$e');
        return null;
      }
    }

    for (final String id in order) {
      final String? raw = byId.remove(id);
      if (raw == null) continue; // 顺序表里的死 id：跳过
      healed.add(id);
      final T? parsed = tryParse(raw, id);
      if (parsed != null) result.add(parsed);
    }
    final bool hasOrphans = byId.isNotEmpty;
    if (hasOrphans) {
      // 不在顺序表里的（外部写入、更老的备份、顺序表损坏）：追加到末尾。
      for (final MapEntry<String, String> e in byId.entries) {
        healed.add(e.key);
        final T? parsed = tryParse(e.value, e.key);
        if (parsed != null) result.add(parsed);
      }
    }
    if (hasOrphans || healed.length != order.length) {
      await _writeOrder(orderKey, healed);
    }
    return result;
  }

  /// 写一条：记录本身 O(1)；新记录才动一次顺序表。
  Future<void> _upsertOrdered({
    required String boxName,
    required String orderKey,
    required String id,
    required String json,
  }) async {
    final Box<String> box = await _openBox(boxName);
    final bool existed = box.containsKey(id);
    await box.put(id, json);
    if (existed) return;
    final List<String> order = await _readOrder(orderKey);
    if (order.contains(id)) return;
    order.add(id);
    await _writeOrder(orderKey, order);
  }

  Future<void> _deleteOrdered({
    required String boxName,
    required String orderKey,
    required String id,
  }) async {
    final Box<String> box = await _openBox(boxName);
    await box.delete(id);
    final List<String> order = await _readOrder(orderKey);
    if (!order.contains(id)) return;
    order.removeWhere((String e) => e == id);
    await _writeOrder(orderKey, order);
  }

  /// 整表替换（导入 / 恢复备份）。记录与顺序一起重写。
  Future<void> _saveAllOrdered({
    required String boxName,
    required String orderKey,
    required List<MapEntry<String, String>> items,
  }) async {
    final Box<String> box = await _openBox(boxName);
    await box.clear();
    final List<String> order = <String>[];
    for (final MapEntry<String, String> e in items) {
      await box.put(e.key, e.value);
      order.add(e.key);
    }
    await _writeOrder(orderKey, order);
  }

  // ---------------- 只改顺序（拖拽排序）----------------
  //
  // 拖拽以前走 `saveXxx(整份列表)`：清空 + 把每一条重新编码写回。会话攒到上千条时，
  // 拖一下就是一次几 MB 的重写。顺序本来就是单独存的，这里只重写那张表。

  Future<void> saveTaOrder(List<String> orderedIds) async {
    await _ensureIdKeyed();
    await _writeOrder(_orderTas, orderedIds);
  }

  Future<void> saveWorldOrder(List<String> orderedIds) async {
    await _ensureIdKeyed();
    await _writeOrder(_orderWorlds, orderedIds);
  }

  Future<void> saveConversationOrder(List<String> orderedIds) async {
    await _ensureIdKeyed();
    await _writeOrder(_orderConversations, orderedIds);
  }

  Future<void> saveIdentityOrder(List<String> orderedIds) async {
    await _ensureIdKeyed();
    await _writeOrder(_orderIdentities, orderedIds);
  }

  // ---------------- 角色卡 ----------------

  Future<List<TA>> getTas() => _readAllOrdered<TA>(
        boxName: _tasBox,
        orderKey: _orderTas,
        parse: (String json) => TA.fromJson(jsonDecode(json)),
      );

  Future<void> saveTas(List<TA> tas) => _saveAllOrdered(
        boxName: _tasBox,
        orderKey: _orderTas,
        items: <MapEntry<String, String>>[
          for (final TA ta in tas)
            MapEntry<String, String>(ta.id, jsonEncode(ta.toJson())),
        ],
      );

  Future<void> upsertTa(TA ta) => _upsertOrdered(
        boxName: _tasBox,
        orderKey: _orderTas,
        id: ta.id,
        json: jsonEncode(ta.toJson()),
      );

  Future<void> deleteTa(String id) => _deleteOrdered(
        boxName: _tasBox,
        orderKey: _orderTas,
        id: id,
      );

  // ---------------- 世界卡 ----------------

  Future<List<World>> getWorlds() => _readAllOrdered<World>(
        boxName: _worldsBox,
        orderKey: _orderWorlds,
        parse: (String json) => World.fromJson(jsonDecode(json)),
      );

  Future<void> saveWorlds(List<World> worlds) => _saveAllOrdered(
        boxName: _worldsBox,
        orderKey: _orderWorlds,
        items: <MapEntry<String, String>>[
          for (final World w in worlds)
            MapEntry<String, String>(w.id, jsonEncode(w.toJson())),
        ],
      );

  Future<void> upsertWorld(World world) => _upsertOrdered(
        boxName: _worldsBox,
        orderKey: _orderWorlds,
        id: world.id,
        json: jsonEncode(world.toJson()),
      );

  Future<void> deleteWorld(String id) => _deleteOrdered(
        boxName: _worldsBox,
        orderKey: _orderWorlds,
        id: id,
      );

  // ---------------- 会话 ----------------

  Future<List<Conversation>> getConversations() =>
      _readAllOrdered<Conversation>(
        boxName: _conversationsBox,
        orderKey: _orderConversations,
        parse: (String json) => Conversation.fromJson(jsonDecode(json)),
      );

  Future<void> saveConversations(List<Conversation> conversations) =>
      _saveAllOrdered(
        boxName: _conversationsBox,
        orderKey: _orderConversations,
        items: <MapEntry<String, String>>[
          for (final Conversation c in conversations)
            MapEntry<String, String>(c.id, jsonEncode(c.toJson())),
        ],
      );

  Future<void> upsertConversation(Conversation conversation) =>
      _upsertOrdered(
        boxName: _conversationsBox,
        orderKey: _orderConversations,
        id: conversation.id,
        json: jsonEncode(conversation.toJson()),
      );

  Future<void> deleteConversation(String id) => _deleteOrdered(
        boxName: _conversationsBox,
        orderKey: _orderConversations,
        id: id,
      );

  // ---------------- 身份 ----------------

  Future<List<UserIdentity>> getIdentities() =>
      _readAllOrdered<UserIdentity>(
        boxName: _identitiesBox,
        orderKey: _orderIdentities,
        parse: (String json) => UserIdentity.fromJson(jsonDecode(json)),
      );

  Future<void> saveIdentities(List<UserIdentity> identities) =>
      _saveAllOrdered(
        boxName: _identitiesBox,
        orderKey: _orderIdentities,
        items: <MapEntry<String, String>>[
          for (final UserIdentity i in identities)
            MapEntry<String, String>(i.id, jsonEncode(i.toJson())),
        ],
      );

  Future<void> upsertIdentity(UserIdentity identity) => _upsertOrdered(
        boxName: _identitiesBox,
        orderKey: _orderIdentities,
        id: identity.id,
        json: jsonEncode(identity.toJson()),
      );

  Future<void> deleteIdentity(String id) => _deleteOrdered(
        boxName: _identitiesBox,
        orderKey: _orderIdentities,
        id: id,
      );

  /// 读「自由排列」的槽位顺序。没有记录（首次升级、清空数据后）返回空表。
  Future<List<String>> getConversationManualOrder() async {
    final box = await Hive.openBox<String>(_conversationOrderBox);
    final String? raw = box.get(_conversationOrderKey);
    if (raw == null || raw.isEmpty) return <String>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return <String>[];
      return decoded.whereType<String>().toList();
    } catch (_) {
      // 外部工具写坏了就当没有：排序会退回「按 createdAt 追加」，不会丢会话。
      return <String>[];
    }
  }

  Future<void> saveConversationManualOrder(List<String> order) async {
    final box = await Hive.openBox<String>(_conversationOrderBox);
    await box.put(_conversationOrderKey, jsonEncode(order));
  }

  Future<void> clearAll() async {
    await Hive.deleteBoxFromDisk(_tasBox);
    await Hive.deleteBoxFromDisk(_identitiesBox);
    await Hive.deleteBoxFromDisk(_worldsBox);
    await Hive.deleteBoxFromDisk(_conversationsBox);
    await Hive.deleteBoxFromDisk(_settingsBox);
    await Hive.deleteBoxFromDisk(_orderBox);
    await Hive.deleteBoxFromDisk(_conversationOrderBox);
    // 迁移标记必须一起清：否则下次启动会以为「已经迁过」，而导出回来的旧备份
    // 还是下标键，会被当成 id 键读，读出重复记录。
    await Hive.deleteBoxFromDisk(_metaBox);
    _migrated = null;
  }
}

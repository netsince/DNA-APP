import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:hive_flutter/hive_flutter.dart';
import '../models/ta.dart';
import '../models/user_identity.dart';
import '../models/world.dart';
import '../models/conversation.dart';

class HiveService {
  static const String _tasBox = 'tas';
  static const String _identitiesBox = 'identities';
  static const String _worldsBox = 'worlds';
  static const String _conversationsBox = 'conversations';
  static const String _settingsBox = 'settings';

  /// 「自由排列」的槽位顺序单独存一个 box：它是**一个字符串数组**，不是记录集合。
  ///
  /// 为什么不全塞进 sessions box：那个 box 的每个 value 都是一个会话的 JSON，
  /// 混进一条「顺序」会让 `getConversations()` 的解码直接炸。也正因为独立，
  /// 拖动一下只需重写这一个值，不必整表重写全部会话（改动前的做法）。
  static const String _conversationOrderBox = 'conversation_order';
  static const String _conversationOrderKey = 'manual';

  Future<void> init() async {
    if (kIsWeb) {
      // Web 无文件系统：Hive 直接使用 IndexedDB，路径参数在 Web 上被忽略。
      Hive.init('dna');
    } else {
      await Hive.initFlutter();
    }
  }

  Future<List<TA>> getTas() async {
    final box = await Hive.openBox<String>(_tasBox);
    return box.values.map((json) => TA.fromJson(jsonDecode(json))).toList();
  }

  Future<void> saveTas(List<TA> tas) async {
    final box = await Hive.openBox<String>(_tasBox);
    await box.clear();
    for (int i = 0; i < tas.length; i++) {
      await box.put(i.toString(), jsonEncode(tas[i].toJson()));
    }
  }

  Future<void> upsertTa(TA ta) async {
    final box = await Hive.openBox<String>(_tasBox);
    final tas = await getTas();
    final index = tas.indexWhere((t) => t.id == ta.id);
    if (index >= 0) {
      await box.putAt(index, jsonEncode(ta.toJson()));
    } else {
      await box.add(jsonEncode(ta.toJson()));
    }
  }

  Future<void> deleteTa(String id) async {
    final box = await Hive.openBox<String>(_tasBox);
    final tas = await getTas();
    final index = tas.indexWhere((t) => t.id == id);
    if (index >= 0) {
      await box.deleteAt(index);
    }
  }

  Future<List<World>> getWorlds() async {
    final box = await Hive.openBox<String>(_worldsBox);
    return box.values.map((json) => World.fromJson(jsonDecode(json))).toList();
  }

  Future<void> saveWorlds(List<World> worlds) async {
    final box = await Hive.openBox<String>(_worldsBox);
    await box.clear();
    for (int i = 0; i < worlds.length; i++) {
      await box.put(i.toString(), jsonEncode(worlds[i].toJson()));
    }
  }

  Future<void> upsertWorld(World world) async {
    final box = await Hive.openBox<String>(_worldsBox);
    final worlds = await getWorlds();
    final index = worlds.indexWhere((w) => w.id == world.id);
    if (index >= 0) {
      await box.putAt(index, jsonEncode(world.toJson()));
    } else {
      await box.add(jsonEncode(world.toJson()));
    }
  }

  Future<void> deleteWorld(String id) async {
    final box = await Hive.openBox<String>(_worldsBox);
    final worlds = await getWorlds();
    final index = worlds.indexWhere((w) => w.id == id);
    if (index >= 0) {
      await box.deleteAt(index);
    }
  }

  Future<List<Conversation>> getConversations() async {
    final box = await Hive.openBox<String>(_conversationsBox);
    return box.values.map((json) => Conversation.fromJson(jsonDecode(json))).toList();
  }

  Future<void> saveConversations(List<Conversation> conversations) async {
    final box = await Hive.openBox<String>(_conversationsBox);
    await box.clear();
    for (int i = 0; i < conversations.length; i++) {
      await box.put(i.toString(), jsonEncode(conversations[i].toJson()));
    }
  }

  Future<void> upsertConversation(Conversation conversation) async {
    final box = await Hive.openBox<String>(_conversationsBox);
    final conversations = await getConversations();
    final index = conversations.indexWhere((c) => c.id == conversation.id);
    if (index >= 0) {
      await box.putAt(index, jsonEncode(conversation.toJson()));
    } else {
      await box.add(jsonEncode(conversation.toJson()));
    }
  }

  Future<void> deleteConversation(String id) async {
    final box = await Hive.openBox<String>(_conversationsBox);
    final conversations = await getConversations();
    final index = conversations.indexWhere((c) => c.id == id);
    if (index >= 0) {
      await box.deleteAt(index);
    }
  }

  Future<List<UserIdentity>> getIdentities() async {
    final box = await Hive.openBox<String>(_identitiesBox);
    return box.values.map((json) => UserIdentity.fromJson(jsonDecode(json))).toList();
  }

  Future<void> saveIdentities(List<UserIdentity> identities) async {
    final box = await Hive.openBox<String>(_identitiesBox);
    await box.clear();
    for (int i = 0; i < identities.length; i++) {
      await box.put(i.toString(), jsonEncode(identities[i].toJson()));
    }
  }

  Future<void> upsertIdentity(UserIdentity identity) async {
    final box = await Hive.openBox<String>(_identitiesBox);
    final identities = await getIdentities();
    final index = identities.indexWhere((i) => i.id == identity.id);
    if (index >= 0) {
      await box.putAt(index, jsonEncode(identity.toJson()));
    } else {
      await box.add(jsonEncode(identity.toJson()));
    }
  }

  Future<void> deleteIdentity(String id) async {
    final box = await Hive.openBox<String>(_identitiesBox);
    final identities = await getIdentities();
    final index = identities.indexWhere((i) => i.id == id);
    if (index >= 0) {
      await box.deleteAt(index);
    }
  }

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
    await Hive.deleteBoxFromDisk(_conversationOrderBox);
  }
}

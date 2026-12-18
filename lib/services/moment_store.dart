import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/moment.dart';

/// 「朋友圈」的本地存储。
///
/// 没有后端、没有账号：动态全在本机，键 [_key]，最多留 [maxKeep] 条。
class MomentStore extends ChangeNotifier {
  MomentStore._();

  static final MomentStore instance = MomentStore._();

  static const String _key = 'moments_v1';

  /// 最多保留的动态条数，超出的从最旧开始丢。
  static const int maxKeep = 200;

  List<Moment> _items = <Moment>[];
  bool _loaded = false;

  /// 时间倒序（最新的在前）。
  List<Moment> get items => List<Moment>.unmodifiable(_items);

  bool get loaded => _loaded;
  bool get isEmpty => _items.isEmpty;

  Future<void> load() async {
    if (_loaded) {
      return;
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is List) {
          _items = <Moment>[
            for (final dynamic v in decoded)
              if (v is Map) Moment.fromJson(Map<String, dynamic>.from(v)),
          ];
        }
      } catch (_) {
        _items = <Moment>[];
      }
    }
    _sort();
    _loaded = true;
    notifyListeners();
  }

  Future<void> _persist() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(_items.map((Moment m) => m.toJson()).toList()),
    );
  }

  void _sort() {
    _items.sort((Moment a, Moment b) {
      if (a.pinned != b.pinned) {
        return a.pinned ? -1 : 1;
      }
      return b.at.compareTo(a.at);
    });
    if (_items.length > maxKeep) {
      _items = _items.sublist(0, maxKeep);
    }
  }

  Future<void> add(Moment moment) async {
    _items.add(moment);
    _sort();
    notifyListeners();
    await _persist();
  }

  Future<void> addAll(List<Moment> moments) async {
    if (moments.isEmpty) {
      return;
    }
    _items.addAll(moments);
    _sort();
    notifyListeners();
    await _persist();
  }

  /// 点赞 / 取消点赞。[who] 是角色 id 或 [Moment.kMeId]。
  Future<void> toggleLike(String momentId, String who) async {
    final int i = _items.indexWhere((Moment m) => m.id == momentId);
    if (i < 0) {
      return;
    }
    final Moment m = _items[i];
    final List<String> likes = <String>[...m.likes];
    if (likes.contains(who)) {
      likes.remove(who);
    } else {
      likes.add(who);
    }
    _items[i] = m.copyWith(likes: likes);
    notifyListeners();
    await _persist();
  }

  /// 置顶 / 取消置顶。
  Future<void> setPinned(String momentId, bool pinned) async {
    final int i = _items.indexWhere((Moment m) => m.id == momentId);
    if (i < 0) {
      return;
    }
    _items[i] = _items[i].copyWith(pinned: pinned);
    _sort();
    notifyListeners();
    await _persist();
  }

  /// 设置配图（[ref] 为空串表示去掉配图）。
  Future<void> setImage(String momentId, String ref) async {
    final int i = _items.indexWhere((Moment m) => m.id == momentId);
    if (i < 0) {
      return;
    }
    _items[i] = _items[i].copyWith(imageRef: ref);
    notifyListeners();
    await _persist();
  }

  /// 按角色筛选：空串表示全部。
  List<Moment> itemsOf(String taId) => taId.isEmpty
      ? items
      : <Moment>[for (final Moment m in _items) if (m.taId == taId) m];

  /// 「每天自动一条」开关（默认关）。
  static const String _kAutoDaily = 'moments_auto_daily';
  static const String _kAutoDay = 'moments_auto_day';

  bool autoDaily = false;

  Future<void> loadAutoDaily() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    autoDaily = prefs.getBool(_kAutoDaily) ?? false;
  }

  Future<void> setAutoDaily(bool on) async {
    autoDaily = on;
    notifyListeners();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoDaily, on);
  }

  /// 今天还没自动发过就要发。
  Future<bool> autoDailyDue() async {
    if (!autoDaily) {
      return false;
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final DateTime now = DateTime.now();
    final String today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    return prefs.getString(_kAutoDay) != today;
  }

  Future<void> markAutoDailyDone() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final DateTime now = DateTime.now();
    await prefs.setString(
      _kAutoDay,
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
    );
  }

  Future<void> addComment(String momentId, MomentComment comment) async {
    final int i = _items.indexWhere((Moment m) => m.id == momentId);
    if (i < 0) {
      return;
    }
    final Moment m = _items[i];
    _items[i] = m.copyWith(comments: <MomentComment>[...m.comments, comment]);
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String momentId) async {
    _items.removeWhere((Moment m) => m.id == momentId);
    notifyListeners();
    await _persist();
  }

  Future<void> clear() async {
    _items = <Moment>[];
    notifyListeners();
    await _persist();
  }
}

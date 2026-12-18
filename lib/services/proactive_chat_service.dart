import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/conversation.dart';
import '../models/service_results.dart';
import '../models/ta.dart';
import '../state/app_controller.dart';
import '../utils/id_utils.dart';

/// 主动私聊：应用在前台时定时看一眼，你太久没回，角色自己发一条消息过来。
///
/// 不依赖后台调度器 —— 只在应用活着时跑；退到后台就停，回来继续。
/// 开关与最近发送时间存 SharedPreferences，重启不丢。
class ProactiveChatService {
  ProactiveChatService._();

  static final ProactiveChatService instance = ProactiveChatService._();

  static const String _kEnabled = 'proactive_chat_enabled';
  static const String _kLast = 'proactive_chat_last_v1';

  /// 多久没说话算「太久」：3 小时。
  static const int idleMinutes = 180;

  /// 同一个会话两次主动消息之间至少隔 6 小时。
  static const int gapMinutes = 360;

  AppController? _controller;
  Timer? _timer;
  bool _running = false;
  bool _enabled = false;
  Map<String, int> _lastSent = <String, int>{};

  bool get enabled => _enabled;

  /// 启动轮询。Web 没有后台会话，直接跳过。
  Future<void> init(AppController controller) async {
    _controller = controller;
    if (kIsWeb) {
      return;
    }
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_kEnabled) ?? false;
      final String? raw = prefs.getString(_kLast);
      if (raw != null && raw.isNotEmpty) {
        final Object? d = jsonDecode(raw);
        if (d is Map) {
          _lastSent = d.map((Object? k, Object? v) => MapEntry<String, int>(
                '$k',
                v is int ? v : int.tryParse('$v') ?? 0,
              ));
        }
      }
    } catch (_) {
      // 读不到就当没开。
    }
    _timer?.cancel();
    _timer = Timer.periodic(
      const Duration(minutes: 2),
      (Timer _) => unawaited(tick()),
    );
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kEnabled, value);
    } catch (_) {}
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }

  /// 跑一轮检查：挑一个最久没说话的单聊，让角色主动说一句。
  Future<void> tick() async {
    final AppController? c = _controller;
    if (c == null || !_enabled || _running) {
      return;
    }
    final DateTime now = DateTime.now();
    // 夜里不打扰。
    if (now.hour < 8 || now.hour >= 23) {
      return;
    }
    _running = true;
    try {
      final int nowMs = now.millisecondsSinceEpoch;
      Conversation? target;
      TA? targetTa;
      int overdue = 0;
      for (final Conversation conv in List<Conversation>.of(c.conversations)) {
        if (conv.isGroup || conv.archived || conv.messages.isEmpty) {
          continue;
        }
        final int idle = nowMs - conv.messages.last.timestamp;
        if (idle < idleMinutes * 60 * 1000) {
          continue;
        }
        if (nowMs - (_lastSent[conv.id] ?? 0) < gapMinutes * 60 * 1000) {
          continue;
        }
        final TA? ta = c.getTaById(conv.taId);
        if (ta == null) {
          continue;
        }
        if (idle > overdue) {
          overdue = idle;
          target = conv;
          targetTa = ta;
        }
      }
      if (target == null || targetTa == null) {
        return;
      }
      final String? text = await _generate(c, target, targetTa);
      if (text == null || text.trim().isEmpty) {
        return;
      }
      Conversation? fresh;
      for (final Conversation conv in c.conversations) {
        if (conv.id == target.id) {
          fresh = conv;
          break;
        }
      }
      if (fresh == null) {
        return;
      }
      final ConversationMessage msg = ConversationMessage(
        id: newId(),
        role: 'assistant',
        text: text.trim(),
        timestamp: DateTime.now().millisecondsSinceEpoch,
        speakerTaId: targetTa.id,
      );
      await c.upsertConversation(
        fresh.copyWith(messages: <ConversationMessage>[...fresh.messages, msg]),
      );
      _lastSent[target.id] = DateTime.now().millisecondsSinceEpoch;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLast, jsonEncode(_lastSent));
    } catch (_) {
      // 这一轮失败就等下一轮。
    } finally {
      _running = false;
    }
  }

  Future<String?> _generate(AppController c, Conversation conv, TA ta) async {
    final List<Map<String, String>> payload = <Map<String, String>>[
      <String, String>{
        'role': 'system',
        'content': '你正在扮演角色「${ta.name}」。${ta.persona}',
      },
    ];
    final List<ConversationMessage> recent =
        conv.messages.where((ConversationMessage m) => m.text.trim().isNotEmpty).toList();
    final int from = recent.length > 12 ? recent.length - 12 : 0;
    for (int i = from; i < recent.length; i++) {
      final ConversationMessage m = recent[i];
      payload.add(<String, String>{
        'role': m.role == 'user' ? 'user' : 'assistant',
        'content': m.text,
      });
    }
    payload.add(<String, String>{
      'role': 'user',
      'content': '（系统提示：对方好久没理你了。请以「${ta.name}」的身份主动发一条新消息。'
          '一两句话，口语，结合你们最近的对话，带一点想念或日常由头；'
          '不要提「系统」「提醒」「主动」，不要在开头写角色名，可带括号动作。只输出这条消息。）',
    });
    final ChatCompletionResult r =
        await c.llmProvider.createChatCompletion(c.buildLlmRequest(messages: payload));
    if (!r.success || r.content == null) {
      return null;
    }
    String text = r.content!.trim();
    text = text.replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '').trim();
    text = text.replaceAll(RegExp(r'<thought>[\s\S]*?</thought>'), '').trim();
    return text;
  }
}

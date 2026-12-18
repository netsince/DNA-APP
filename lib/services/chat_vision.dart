import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/conversation.dart';
import 'image_storage.dart';

/// 原生多模态：把图片**直接**发给聊天模型（而不是先让视觉模型写描述）。
///
/// 只对支持视觉的模型有效（qwen-vl / glm-4v / gpt-4o / gemini / claude-3+ 等），
/// 不支持的模型（如 DeepSeek 全系）请继续用「图片理解」（先描述、再对话）那条路。
class ChatVision {
  ChatVision._();

  static const String prefsKey = 'chat_vision_direct';

  /// 用户开关（默认开）。真正是否发图还取决于模型是否支持视觉。
  static bool enabled = true;

  static Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      enabled = prefs.getBool(prefsKey) ?? true;
    } catch (_) {
      enabled = true;
    }
  }

  static Future<void> set(bool value) async {
    enabled = value;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefsKey, value);
    } catch (_) {}
  }

  /// 模型名里带这些片段就认为支持图片输入。
  static const List<String> _visionHints = <String>[
    'vl', 'vision', 'glm-4v', 'gpt-4o', 'gpt-4.1', 'gpt-5', 'gemini',
    'claude-3', 'claude-4', 'claude-sonnet', 'claude-opus', 'internvl',
    'llava', 'pixtral', 'qwen2.5-vl', 'o4-mini', 'grok-2-vision',
  ];

  static bool modelSupportsVision(String model) {
    final String m = model.toLowerCase().trim();
    if (m.isEmpty) return false;
    // DeepSeek 全系目前不接受图片；显式排除，避免拼了图过去直接 400。
    if (m.startsWith('deepseek')) return false;
    return _visionHints.any(m.contains);
  }

  /// 当前是否走「直接发图」。
  static bool get activeForModel =>
      enabled && modelSupportsVision(_lastModel);

  static String _lastModel = '';

  /// 由调用方在发请求前告知当前模型（用于 [activeForModel] 的便捷判断）。
  static void noteModel(String model) => _lastModel = model;

  /// 把「最后一条是图片消息」的情况转成多模态 payload。
  ///
  /// [payload] 是普通的纯文本 messages；这里只把**最后一条**的 content
  /// 换成 `[{type:text},{type:image_url}]`。返回 null 表示不需要/读不到图。
  static Future<List<Map<String, dynamic>>?> buildRichPayload({
    required List<Map<String, String>> payload,
    required ConversationMessage image,
  }) async {
    if (!enabled || payload.isEmpty) return null;
    if (image.kind != 'image' || image.role != 'user') return null;
    final ConversationMessage last = image;
    final String ref = last.text.trim();
    if (ref.isEmpty) return null;
    Uint8List? bytes;
    try {
      bytes = await ImageStorage.instance.readBytes(ref);
    } catch (e) {
      debugPrint('ChatVision: read image failed: $e');
    }
    if (bytes == null || bytes.isEmpty) return null;
    final String lower = ref.toLowerCase();
    final String mime = lower.endsWith('.png')
        ? 'image/png'
        : (lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
    final String dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';

    final List<Map<String, dynamic>> rich = <Map<String, dynamic>>[
      for (final Map<String, String> m in payload) <String, dynamic>{...m},
    ];
    final Map<String, dynamic> tail = rich.last;
    final String text = (tail['content'] as String?) ?? '';
    tail['content'] = <Map<String, dynamic>>[
      <String, dynamic>{'type': 'text', 'text': text},
      <String, dynamic>{
        'type': 'image_url',
        'image_url': <String, String>{'url': dataUrl},
      },
    ];
    return rich;
  }
}

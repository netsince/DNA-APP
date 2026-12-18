import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'secret_store.dart';

/// 图片理解：把用户发的图先交给一个**视觉模型**看一眼，拿回一句客观描述。
///
/// 为什么不直接把图塞进聊天请求：现有聊天模型（默认 DeepSeek）不吃图片输入，
/// 而 `LlmRequest.messages` 是纯文本结构。这里走「先描述、再对话」的路线，
/// 换任何聊天模型都能用，描述还能留在聊天记录里。
///
/// 默认指向智谱 GLM（`glm-4v-flash` 免费），也兼容任何 OpenAI 兼容的多模态接口。
class VisionProvider {
  const VisionProvider(
    this.id,
    this.label,
    this.baseUrl,
    this.model,
    this.note,
  );

  final String id;
  final String label;
  final String baseUrl;
  final String model;
  final String note;
}

/// 识图厂商预设：选一个把地址与模型名填好，Key 还是要自己贴。
const List<VisionProvider> kVisionProviders = <VisionProvider>[
  VisionProvider('zhipu', '智谱 GLM-4V', 'https://open.bigmodel.cn/api/paas/v4',
      'glm-4v-flash', '免费额度，国内直连'),
  VisionProvider('zhipu-plus', '智谱 GLM-4.5V',
      'https://open.bigmodel.cn/api/paas/v4', 'glm-4.5v', '识图更准，按量计费'),
  VisionProvider('zhipu-55', '智谱 GLM-5.5',
      'https://open.bigmodel.cn/api/paas/v4', 'glm-5.5v',
      '新一代多模态，识图更细；控制台模型名不同就手改'),
  VisionProvider('qwen', '通义 Qwen-VL',
      'https://dashscope.aliyuncs.com/compatible-mode/v1', 'qwen-vl-plus', '阿里云百炼'),
  VisionProvider('doubao', '豆包 Vision',
      'https://ark.cn-beijing.volces.com/api/v3', 'doubao-1-5-vision-pro-32k-250115',
      '火山方舟，模型名按控制台填接入点'),
  VisionProvider('gemini', 'Gemini',
      'https://generativelanguage.googleapis.com/v1beta/openai', 'gemini-2.0-flash',
      'Google，需要能连外网'),
  VisionProvider('openrouter', 'OpenRouter', 'https://openrouter.ai/api/v1',
      'google/gemini-2.0-flash-001', '聚合站，一个 Key 走多家'),
  VisionProvider('custom', '自定义', '', '', '任何 OpenAI 兼容的多模态接口'),
];

class VisionCaptionService {
  VisionCaptionService._();

  static final VisionCaptionService instance = VisionCaptionService._();

  static const String kKeyEnabled = 'vision_enabled';
  static const String kKeyBase = 'vision_base_url';
  static const String kKeyApiKey = 'vision_api_key';
  static const String kKeyModel = 'vision_model';

  static const String kKeyPrompt = 'vision_prompt';

  static const String defaultBaseUrl = 'https://open.bigmodel.cn/api/paas/v4';
  static const String defaultModel = 'glm-4v-flash';

  /// 默认描述提示词：只客观描述，不评价、不猜关系。
  static const String defaultPrompt =
      '用一句中文客观描述这张图：先写画面里有什么、人在做什么，'
      '再补光线与氛围。不要评价、不要猜测人物关系，60 字以内。';

  bool enabled = false;
  String baseUrl = defaultBaseUrl;
  String apiKey = '';
  String model = defaultModel;
  String prompt = defaultPrompt;

  bool get ready => enabled && apiKey.trim().isNotEmpty;

  Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      enabled = prefs.getBool(kKeyEnabled) ?? false;
      baseUrl = (prefs.getString(kKeyBase) ?? defaultBaseUrl).trim();
      apiKey = SecretStore.unprotect(prefs.getString(kKeyApiKey) ?? '').trim();
      model = (prefs.getString(kKeyModel) ?? defaultModel).trim();
      prompt = (prefs.getString(kKeyPrompt) ?? defaultPrompt).trim();
      if (baseUrl.isEmpty) baseUrl = defaultBaseUrl;
      if (model.isEmpty) model = defaultModel;
      if (prompt.isEmpty) prompt = defaultPrompt;
    } catch (e) {
      debugPrint('vision load failed: $e');
    }
  }

  Future<void> save({
    required bool enabled,
    required String baseUrl,
    required String apiKey,
    required String model,
    String? prompt,
  }) async {
    this.enabled = enabled;
    this.baseUrl = baseUrl.trim().isEmpty ? defaultBaseUrl : baseUrl.trim();
    this.apiKey = apiKey.trim();
    this.model = model.trim().isEmpty ? defaultModel : model.trim();
    if (prompt != null) {
      this.prompt = prompt.trim().isEmpty ? defaultPrompt : prompt.trim();
    }
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kKeyEnabled, this.enabled);
      await prefs.setString(kKeyBase, this.baseUrl);
      await prefs.setString(kKeyApiKey, SecretStore.protect(this.apiKey));
      await prefs.setString(kKeyModel, this.model);
      await prefs.setString(kKeyPrompt, this.prompt);
    } catch (e) {
      debugPrint('vision save failed: $e');
    }
  }

  /// 描述一张图；失败返回 null（调用方退化成「[用户发来一张图片]」）。
  Future<String?> describe(
    Uint8List bytes, {
    String mime = 'image/jpeg',
    Duration timeout = const Duration(seconds: 30),
    String? promptOverride,
    List<Uint8List> more = const <Uint8List>[],
  }) async {
    if (!ready || bytes.isEmpty) return null;
    final String url = baseUrl.endsWith('/chat/completions')
        ? baseUrl
        : '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/chat/completions';
    final List<Map<String, dynamic>> parts = <Map<String, dynamic>>[
      <String, dynamic>{
        'type': 'text',
        'text': (promptOverride ?? prompt).trim().isEmpty
            ? defaultPrompt
            : (promptOverride ?? prompt),
      },
      <String, dynamic>{
        'type': 'image_url',
        'image_url': <String, String>{'url': 'data:$mime;base64,${base64Encode(bytes)}'},
      },
    ];
    for (final Uint8List extra in more) {
      if (extra.isEmpty) continue;
      if (parts.length >= 9) break;
      parts.add(<String, dynamic>{
        'type': 'image_url',
        'image_url': <String, String>{'url': 'data:$mime;base64,${base64Encode(extra)}'},
      });
    }
    final Map<String, dynamic> payload = <String, dynamic>{
      'model': model,
      'temperature': 0.2,
      'messages': <Map<String, dynamic>>[
        <String, dynamic>{
          'role': 'user',
          'content': parts,
        },
      ],
    };
    try {
      final http.Response resp = await http
          .post(
            Uri.parse(url),
            headers: <String, String>{
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode(payload),
          )
          .timeout(timeout);
      if (resp.statusCode != 200) {
        debugPrint('vision http ${resp.statusCode}: ${resp.body}');
        return null;
      }
      final Map<String, dynamic> json =
          jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final List<dynamic>? choices = json['choices'] as List<dynamic>?;
      if (choices == null || choices.isEmpty) return null;
      final Map<String, dynamic> first = choices.first as Map<String, dynamic>;
      final Map<String, dynamic>? message =
          first['message'] as Map<String, dynamic>?;
      final Object? content = message?['content'];
      if (content is String) return _clean(content);
      if (content is List) {
        final StringBuffer sb = StringBuffer();
        for (final dynamic part in content) {
          if (part is Map && part['text'] is String) {
            sb.write(part['text']);
          }
        }
        return _clean(sb.toString());
      }
      return null;
    } catch (e) {
      debugPrint('vision describe failed: $e');
      return null;
    }
  }

  String? _clean(String raw) {
    final String t = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isEmpty) return null;
    return t.length > 120 ? '${t.substring(0, 120)}…' : t;
  }
}

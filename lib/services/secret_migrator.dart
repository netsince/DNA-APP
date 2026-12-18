import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'secret_store.dart';

/// 一次性迁移：把历史遗留的**明文密钥**就地加密。
///
/// 老版本把聊天 Key / TTS Key / 视觉 Key 直接以明文写进 prefs；升级后首次启动
/// 会在这里统一加密（DPAPI 密文带 `dpapi:` 前缀，弱保护带 `obf:` 前缀）。
/// 重复执行是安全的：已加密的值会原样跳过。
class SecretMigrator {
  SecretMigrator._();

  static const List<String> _keys = <String>[
    'api_key', // 聊天模型
    'cloud_tts_api_key', // 云端 TTS
    'vision_api_key', // 图片理解
  ];

  static Future<void> runIfNeeded() async {
    if (kIsWeb) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      int migrated = 0;
      for (final String key in _keys) {
        final String raw = (prefs.getString(key) ?? '').trim();
        if (raw.isEmpty) continue;
        if (raw.startsWith('dpapi:') || raw.startsWith('obf:')) continue;
        final String enc = SecretStore.protect(raw);
        if (enc.isEmpty || enc == raw) continue;
        await prefs.setString(key, enc);
        migrated++;
      }
      if (migrated > 0) {
        debugPrint('SecretMigrator: encrypted $migrated key(s)');
      }
    } catch (e) {
      debugPrint('SecretMigrator failed: $e');
    }
  }
}

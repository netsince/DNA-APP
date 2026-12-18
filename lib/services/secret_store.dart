import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

/// API Key 的本地加密存储。
///
/// - **Windows**：用系统 DPAPI（`CryptProtectData`），密文只能用「同一台机器 +
///   同一个用户」解开——把 prefs 文件拷走、或者换个账号登录都读不出明文。
/// - **其它平台**：目前退化为「标记 + base64」的弱保护（`obf:` 前缀），
///   目的是先把调用点统一，后续接 Android Keystore / Keychain 时只改这一个文件。
///
/// 所有密文都带前缀，迁移逻辑据此判断是否已加密：
/// * `dpapi:` + base64
/// * `obf:`   + base64
///
/// 注意：导出备份时调用方应当先 [unprotect] 再写入，否则备份里是密文，
/// 换机后无法使用。
class SecretStore {
  SecretStore._();

  static const String _dpapiPrefix = 'dpapi:';
  static const String _obfPrefix = 'obf:';

  static bool get _useDpapi => !kIsWeb && Platform.isWindows;

  /// 加密一个密钥；空值原样返回。
  static String protect(String value) {
    final String v = value.trim();
    if (v.isEmpty) return '';
    if (v.startsWith(_dpapiPrefix) || v.startsWith(_obfPrefix)) return v;
    if (_useDpapi) {
      try {
        final Uint8List? enc = _dpapiProtect(Uint8List.fromList(utf8.encode(v)));
        if (enc != null) return '$_dpapiPrefix${base64Encode(enc)}';
      } catch (e) {
        debugPrint('SecretStore: dpapi protect failed: $e');
      }
    }
    // 兜底：非 Windows 平台（或 DPAPI 失败）用弱保护，至少不落明文。
    return '$_obfPrefix${base64Encode(utf8.encode(v))}';
  }

  /// 解密；无法识别或解密失败时返回空串（让调用方当成「没配置」）。
  static String unprotect(String stored) {
    final String v = stored.trim();
    if (v.isEmpty) return '';
    if (v.startsWith(_dpapiPrefix)) {
      try {
        final Uint8List raw = base64Decode(v.substring(_dpapiPrefix.length));
        final Uint8List? dec = _dpapiUnprotect(raw);
        if (dec == null) return '';
        return utf8.decode(dec);
      } catch (e) {
        debugPrint('SecretStore: dpapi unprotect failed: $e');
        return '';
      }
    }
    if (v.startsWith(_obfPrefix)) {
      try {
        return utf8.decode(base64Decode(v.substring(_obfPrefix.length)));
      } catch (_) {
        return '';
      }
    }
    // 老版本直接存的明文：原样返回，调用方会在下次保存时加密。
    return v;
  }

  // ---------------- DPAPI ----------------

  static DynamicLibrary? _crypt32;

  static DynamicLibrary get _lib =>
      _crypt32 ??= DynamicLibrary.open('crypt32.dll');

  static final int _uiForbidden = 0x1;

  static Uint8List? _dpapiProtect(Uint8List data) {
    final Pointer<DATA_BLOB> inBlob = calloc<DATA_BLOB>();
    final Pointer<DATA_BLOB> outBlob = calloc<DATA_BLOB>();
    try {
      final Pointer<Uint8> buf = calloc<Uint8>(data.length);
      buf.asTypedList(data.length).setAll(0, data);
      inBlob.ref.cbData = data.length;
      inBlob.ref.pbData = buf;

      // 附加熵：把用途绑进密文，降低被跨应用复用的风险。
      final Pointer<Uint8> entropyPtr = calloc<Uint8>(_entropy.length);
      entropyPtr.asTypedList(_entropy.length).setAll(0, _entropy);
      final Pointer<DATA_BLOB> entropyBlob = calloc<DATA_BLOB>();
      entropyBlob.ref.cbData = _entropy.length;
      entropyBlob.ref.pbData = entropyPtr;

      final int ok = _protectFn(inBlob, nullptr, entropyBlob, nullptr, nullptr,
          _uiForbidden, outBlob);
      if (ok == 0) return null;
      final int len = outBlob.ref.cbData;
      final Pointer<Uint8> outPtr = outBlob.ref.pbData;
      final Uint8List result = Uint8List.fromList(outPtr.asTypedList(len));
      _localFree(outPtr.cast<Void>());
      calloc.free(buf);
      calloc.free(inBlob);
      calloc.free(entropyPtr);
      calloc.free(entropyBlob);
      calloc.free(outBlob);
      return result;
    } catch (e) {
      debugPrint('SecretStore protect error: $e');
      return null;
    }
  }

  static Uint8List? _dpapiUnprotect(Uint8List data) {
    final Pointer<DATA_BLOB> inBlob = calloc<DATA_BLOB>();
    final Pointer<DATA_BLOB> outBlob = calloc<DATA_BLOB>();
    try {
      final Pointer<Uint8> buf = calloc<Uint8>(data.length);
      buf.asTypedList(data.length).setAll(0, data);
      inBlob.ref.cbData = data.length;
      inBlob.ref.pbData = buf;

      final Pointer<Uint8> entropyPtr = calloc<Uint8>(_entropy.length);
      entropyPtr.asTypedList(_entropy.length).setAll(0, _entropy);
      final Pointer<DATA_BLOB> entropyBlob = calloc<DATA_BLOB>();
      entropyBlob.ref.cbData = _entropy.length;
      entropyBlob.ref.pbData = entropyPtr;

      final int ok = _unprotectFn(inBlob, nullptr, entropyBlob, nullptr, nullptr,
          _uiForbidden, outBlob);
      if (ok == 0) return null;
      final int len = outBlob.ref.cbData;
      final Pointer<Uint8> outPtr = outBlob.ref.pbData;
      final Uint8List result = Uint8List.fromList(outPtr.asTypedList(len));
      _localFree(outPtr.cast<Void>());
      calloc.free(buf);
      calloc.free(inBlob);
      calloc.free(entropyPtr);
      calloc.free(entropyBlob);
      calloc.free(outBlob);
      return result;
    } catch (e) {
      debugPrint('SecretStore unprotect error: $e');
      return null;
    }
  }

  static const List<int> _entropy = <int>[
    0x44, 0x4E, 0x41, 0x2D, 0x55, 0x4C, 0x54, 0x52, 0x41, // "DNA-ULTRA"
    0x2D, 0x4B, 0x45, 0x59, 0x2D, 0x56, 0x31, // "-KEY-V1"
  ];

  static final int Function(
    Pointer<DATA_BLOB> pDataIn,
    Pointer<Utf8> szDataDescr,
    Pointer<DATA_BLOB> pOptionalEntropy,
    Pointer<Void> pvReserved,
    Pointer<Void> pPromptStruct,
    int dwFlags,
    Pointer<DATA_BLOB> pDataOut,
  ) _protectFn = _lib.lookupFunction<
      Int32 Function(Pointer<DATA_BLOB>, Pointer<Utf8>, Pointer<DATA_BLOB>,
          Pointer<Void>, Pointer<Void>, Uint32, Pointer<DATA_BLOB>),
      int Function(Pointer<DATA_BLOB>, Pointer<Utf8>, Pointer<DATA_BLOB>,
          Pointer<Void>, Pointer<Void>, int, Pointer<DATA_BLOB>)>(
    'CryptProtectData',
  );

  static final int Function(
    Pointer<DATA_BLOB> pDataIn,
    Pointer<Utf8> szDataDescr,
    Pointer<DATA_BLOB> pOptionalEntropy,
    Pointer<Void> pvReserved,
    Pointer<Void> pPromptStruct,
    int dwFlags,
    Pointer<DATA_BLOB> pDataOut,
  ) _unprotectFn = _lib.lookupFunction<
      Int32 Function(Pointer<DATA_BLOB>, Pointer<Utf8>, Pointer<DATA_BLOB>,
          Pointer<Void>, Pointer<Void>, Uint32, Pointer<DATA_BLOB>),
      int Function(Pointer<DATA_BLOB>, Pointer<Utf8>, Pointer<DATA_BLOB>,
          Pointer<Void>, Pointer<Void>, int, Pointer<DATA_BLOB>)>(
    'CryptUnprotectData',
  );

  static final Pointer<Void> Function(Pointer<Void>) _localFree =
      DynamicLibrary.open('kernel32.dll').lookupFunction<
          Pointer<Void> Function(Pointer<Void>),
          Pointer<Void> Function(Pointer<Void>)>('LocalFree');
}

/// DPAPI 的 `DATA_BLOB` 结构。
// ignore: camel_case_types
final class DATA_BLOB extends Struct {
  @Uint32()
  external int cbData;

  external Pointer<Uint8> pbData;
}

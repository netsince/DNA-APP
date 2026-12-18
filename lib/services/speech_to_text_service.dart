import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// 语音输入服务：走 Android 系统自带 SpeechRecognizer（不需要下载离线模型）。
///
/// 1.0.7 砍掉了 sherpa_onnx / record 那套离线引擎（27MB 原生库），但系统识别
/// 本身是免费的：原生侧开了一个 MethodChannel（com.netsince.dna/speech），
/// 部分结果与最终结果从通道回调回来。模型目录参数保留只为兼容旧调用方。
class SpeechToTextService {
  SpeechToTextService._();

  static final SpeechToTextService instance = SpeechToTextService._();

  static const MethodChannel _channel = MethodChannel('com.netsince.dna/speech');

  /// 采样率（与旧实现一致，避免调用方依赖差异）。
  static const int sampleRate = 16000;

  final StreamController<String> _partialCtrl =
      StreamController<String>.broadcast();
  Completer<String>? _finalCompleter;
  String _lastText = '';
  bool _recording = false;
  bool _handlerSet = false;

  /// 实时中间识别结果流。
  Stream<String> get partial => _partialCtrl.stream;

  bool get isRecording => _recording;

  bool get isInitialized => _handlerSet;

  Future<void> _onCall(MethodCall call) async {
    final String text =
        call.arguments is String ? call.arguments as String : '';
    switch (call.method) {
      case 'partial':
        if (text.isNotEmpty) {
          _lastText = text;
          if (!_partialCtrl.isClosed) {
            _partialCtrl.add(text);
          }
        }
        break;
      case 'final':
        _recording = false;
        if (text.isNotEmpty) {
          _lastText = text;
          if (!_partialCtrl.isClosed) {
            _partialCtrl.add(text);
          }
        }
        final Completer<String>? c = _finalCompleter;
        if (c != null && !c.isCompleted) {
          c.complete(text.isNotEmpty ? text : _lastText);
        }
        break;
      case 'error':
      case 'ended':
        _recording = false;
        final Completer<String>? c = _finalCompleter;
        if (c != null && !c.isCompleted) {
          c.complete(_lastText);
        }
        break;
    }
  }

  /// [modelDir] 仅为兼容旧调用方，系统识别不需要模型。
  Future<void> ensureInitialized(String modelDir) async {
    if (_handlerSet || kIsWeb || !Platform.isAndroid) {
      return;
    }
    _channel.setMethodCallHandler(_onCall);
    _handlerSet = true;
  }

  Future<bool> start() async {
    if (kIsWeb || !Platform.isAndroid) {
      return false;
    }
    await ensureInitialized('');
    _lastText = '';
    final Completer<String> c = Completer<String>();
    _finalCompleter = c;
    try {
      final bool? ok = await _channel.invokeMethod<bool>('start');
      _recording = ok ?? false;
      if (!_recording) {
        if (identical(_finalCompleter, c)) {
          _finalCompleter = null;
        }
      }
      return _recording;
    } catch (_) {
      if (identical(_finalCompleter, c)) {
        _finalCompleter = null;
      }
      _recording = false;
      return false;
    }
  }

  Future<String> stop() async {
    if (kIsWeb || !Platform.isAndroid) {
      return '';
    }
    _recording = false;
    final Completer<String>? c = _finalCompleter;
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {}
    if (c == null) {
      return _lastText;
    }
    try {
      return await c.future.timeout(const Duration(milliseconds: 2500));
    } catch (_) {
      return _lastText;
    }
  }

  Future<void> cancel() async {
    _recording = false;
    if (kIsWeb || !Platform.isAndroid) {
      return;
    }
    final Completer<String>? c = _finalCompleter;
    _finalCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete('');
    }
    _lastText = '';
    try {
      await _channel.invokeMethod<void>('cancel');
    } catch (_) {}
  }

  void dispose() {
    _handlerSet = false;
  }
}

/// 将 16-bit PCM 字节（小端）转换为 Float32 采样（纯算法，与平台无关）。
Float32List convertBytesToFloat32(Uint8List bytes) {
  final ByteData byteData = ByteData.sublistView(bytes);
  final int length = bytes.length ~/ 2;
  final Float32List float32 = Float32List(length);
  for (int i = 0; i < length; i++) {
    final int intSample = byteData.getInt16(i * 2, Endian.little);
    float32[i] = intSample / 32768.0;
  }
  return float32;
}

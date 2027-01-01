import 'package:flutter/foundation.dart';

/// 平台能力门控：Web 上无法支持的功能在此统一声明。
///
/// 被砍掉（置灰禁用）的功能入口在 UI 层通过这里判定：
/// Web 端一律不可用（置灰），移动端 / 桌面端不受影响。
abstract class PlatformCapabilities {
  PlatformCapabilities._();


  /// 端侧语音合成（ChatTTS + onnxruntime）。
  ///
  /// iOS 暂时关闭：onnxruntime 的 Flutter 插件（1.4.1）把 iOS 依赖钉死在
  /// onnxruntime-objc 1.15.1，而官方 pod 归档地址已 404；1.18+ 换到的
  /// download.onnxruntime.ai 证书又对不上主机名（curl 60）。没有可用的 iOS
  /// 二进制，开着入口只会点开就崩，所以这里先关掉；等语音迁到支持 iOS 的
  /// ZipVoice / sherpa_onnx 后再打开。
  static bool get ttsSupported =>
      !kIsWeb && defaultTargetPlatform != TargetPlatform.iOS;

  /// 生物识别 / 设备凭证认证（local_auth）。
  static bool get biometricAuthSupported => !kIsWeb;

  /// 桌面端（Windows / macOS / Linux）。
  ///
  /// 用于按桌面习惯调整布局与密度:桌面用鼠标指针、屏幕更宽,
  /// 控件可以更紧凑、内容列可以限宽居中。
  static bool get isDesktop {
    if (kIsWeb) {
      return false;
    }
    return defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux;
  }
}

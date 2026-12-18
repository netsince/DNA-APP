import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_update_service.dart';

/// 主界面更新按钮所处的阶段。
enum UpdatePhase {
  /// 没有新版本（按钮不显示）。
  idle,

  /// 有新版本，等着用户点。
  available,

  /// 正在下载（按钮上显示百分比与网速）。
  downloading,

  /// 下载完成，等用户点「安装」。
  ready,

  /// 下载失败，可重试。
  failed,
}

/// 更新状态中枢。
///
/// 为什么要有这一层：[AppUpdateService] 只负责「取清单 / 下载 / 唤起安装」，
/// 没有"现在到底处于哪一步"的持久状态。主界面那颗按钮需要跨页面存活
/// （切栏目、进聊天页、退回来都还在转圈），所以状态放在这里 ——
/// 一个 [ChangeNotifier]，按钮只管听。
///
/// 网速怎么算：下载回调每来一块就算一次「字节差 / 时间差」的瞬时速度，
/// 再和上一次做指数平滑（新值权重 0.3），避免数字乱跳；UI 靠一个 200ms
/// 的定时器刷新，而不是每块数据都 notify —— 75MB 的包有上千块。
class UpdateNotice extends ChangeNotifier {
  UpdateNotice._();

  static final UpdateNotice instance = UpdateNotice._();

  /// 两次自动检查之间的最小间隔（切回前台会顺手再查一次）。
  static const Duration _minGap = Duration(minutes: 30);

  AppUpdateManifest? manifest;
  UpdatePhase phase = UpdatePhase.idle;
  String? error;
  String? filePath;

  /// 已收字节 / 总字节（总长未知时 [total] 为 0）。
  int received = 0;
  int total = 0;

  /// 0–1；[total] 未知时保持上一次的值。
  double progress = 0;

  /// 平滑后的瞬时速度（字节/秒）。
  double speed = 0;

  /// 用户主动关掉了这一轮的提示（重启后重新出现）。
  bool dismissed = false;

  bool _checking = false;
  bool _busy = false;
  DateTime? _lastCheck;
  Timer? _ticker;
  DateTime? _stamp;
  int _lastBytes = 0;
  DateTime? _lastDataAt;

  /// 有新版本、且用户没有关掉它 —— 按钮是否该出现在主界面。
  bool get visible =>
      !dismissed &&
      phase != UpdatePhase.idle &&
      manifest != null;

  String get versionLabel => manifest?.version ?? '';

  /// 「3.4 MB/s」这种，给按钮副标题用。
  String get speedLabel {
    final double v = speed;
    if (v <= 0) return '连接中…';
    if (v >= 1024 * 1024) {
      return '${(v / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    if (v >= 1024) return '${(v / 1024).toStringAsFixed(0)} KB/s';
    return '${v.toStringAsFixed(0)} B/s';
  }

  String get sizeLabel {
    if (total <= 0) return received > 0 ? formatBytes(received) : '';
    return formatBytes(total);
  }

  String get receivedLabel => formatBytes(received);

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  /// 检查更新。[force] 为 false 时 30 分钟内不重复打网络。
  Future<void> refresh({bool force = false}) async {
    if (_checking || _busy) return;
    if (phase == UpdatePhase.downloading || phase == UpdatePhase.ready) return;
    if (!force &&
        _lastCheck != null &&
        DateTime.now().difference(_lastCheck!) < _minGap) {
      return;
    }
    _checking = true;
    _lastCheck = DateTime.now();
    try {
      final AppUpdateManifest? m =
          await AppUpdateService.instance.checkSilently();
      if (m == null) {
        // 没有新版本：按钮保持隐藏，但已下载好的状态不销毁。
        if (phase == UpdatePhase.failed) {
          phase = UpdatePhase.idle;
        }
        return;
      }
      manifest = m;
      if (phase != UpdatePhase.ready) {
        phase = UpdatePhase.available;
      }
      notifyListeners();
    } catch (_) {
      // 检查失败不打扰用户：主界面这颗按钮只在「确实有新版本」时出现。
    } finally {
      _checking = false;
    }
  }

  /// 用户点了按钮（= 开始下载）。已有文件时直接进 ready。
  Future<void> startDownload() async {
    final AppUpdateManifest? m = manifest;
    if (m == null || _busy || phase == UpdatePhase.downloading) return;
    if (phase == UpdatePhase.ready && filePath != null) return;

    _busy = true;
    error = null;
    received = 0;
    total = 0;
    progress = 0;
    speed = 0;
    _stamp = null;
    _lastDataAt = null;
    _lastBytes = 0;
    phase = UpdatePhase.downloading;
    _startTicker();
    notifyListeners();

    try {
      final String path = await AppUpdateService.instance.download(
        m.url,
        onBytes: _onBytes,
      );
      filePath = path;
      phase = UpdatePhase.ready;
      speed = 0;
      progress = 1;
    } catch (e) {
      error = '$e';
      phase = UpdatePhase.failed;
      speed = 0;
    } finally {
      _busy = false;
      _stopTicker();
      notifyListeners();
    }
  }

  /// 下载完成 → 交给系统安装器 / 桌面替换脚本。
  Future<void> install() async {
    final String? path = filePath;
    if (path == null || _busy) return;
    _busy = true;
    try {
      if (Platform.isAndroid) {
        await AppUpdateService.instance.installAndroid(path);
      } else {
        try {
          final SharedPreferences prefs = await SharedPreferences.getInstance();
          await prefs.setString('update_pending_version', versionLabel);
        } catch (_) {}
        await AppUpdateService.instance.applyWindows(path);
      }
    } catch (e) {
      error = '$e';
      phase = UpdatePhase.failed;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// 把这一轮的提示收起来（重启后重新出现）。
  void dismiss() {
    dismissed = true;
    notifyListeners();
  }

  /// 从「已关掉」恢复，并在需要时重新检查。
  void restore() {
    if (!dismissed) return;
    dismissed = false;
    notifyListeners();
    unawaited(refresh());
  }

  void _onBytes(int rec, int tot) {
    final DateTime now = DateTime.now();
    final DateTime? prev = _stamp;
    if (prev == null) {
      _stamp = now;
      _lastBytes = rec;
    } else {
      final double dt = now.difference(prev).inMicroseconds / 1000000.0;
      if (dt >= 0.08) {
        final double inst = (rec - _lastBytes) / dt;
        speed = speed <= 0 ? inst : speed * 0.7 + inst * 0.3;
        _lastBytes = rec;
        _stamp = now;
      }
    }
    _lastDataAt = now;
    received = rec;
    if (tot > 0) {
      total = tot;
      progress = (rec / tot).clamp(0.0, 1.0);
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      // 半秒没新数据就把速度收下去，别停在「3.4 MB/s」骗人。
      final DateTime? at = _lastDataAt;
      if (at == null || DateTime.now().difference(at) > const Duration(
        milliseconds: 600,
      )) {
        speed = speed * 0.6;
        if (speed < 4096) speed = 0;
      }
      notifyListeners();
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  void dispose() {
    _stopTicker();
    super.dispose();
  }
}

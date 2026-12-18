import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import 'product_version.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/version_utils.dart';

/// 一次「应用内更新」的清单信息。
///
/// 清单由发布方上传到 `更新地址/update.json`，两种平台共用一个文件：
/// ```json
/// {
///   "android": {"versionCode": 2101, "versionName": "1.0.1",
///               "url": "https://.../DNA-ULTRA-1.0.1-arm64.apk",
///               "notes": "更新说明"},
///   "windows": {"version": "1.0.1",
///               "url": "https://.../DNA-ULTRA-1.0.1-win.zip",
///               "notes": "更新说明"}
/// }
/// ```
class AppUpdateManifest {
  const AppUpdateManifest({
    required this.version,
    required this.url,
    this.versionCode,
    this.notes = '',
  });

  final String version;
  final String url;
  final int? versionCode;
  final String notes;
}

/// 应用内更新：检查清单 → 下载安装包 → 触发安装。
///
/// - 安卓：下载 APK 后通过 MethodChannel 让系统弹「安装」；
/// - 桌面：下载整合包 → 解压 → 让一个 .cmd 等进程退出后覆盖文件并重启。
///
/// 更新地址默认为官方站点，可在「关于 → 应用内更新」里改成任意静态地址。
class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  /// 默认更新清单所在目录（末尾不带斜杠）。
  static const String kDefaultBase = 'https://panel.bianca-lfex.icu/pub';

  /// 官方站点主机名（小写）。这些域名下清单固定放在 `/pub/`，
  /// 1.2.9 及更早版本的默认值漏了这一段，老安装升级后 prefs 里会留着站点根。
  static const Set<String> kOfficialHosts = <String>{
    'panel.bianca-lfex.icu',
    'www.bianca-lfex.icu',
    'bianca-lfex.icu',
  };

  /// 把「用户填的 / 历史遗留的」更新地址规范成**清单所在目录**：
  /// - 空 → 默认地址；
  /// - 去掉末尾斜杠；
  /// - 误把 `update.json` 自己也贴进来 → 退到它的目录；
  /// - 只写了官方站点根 → 补成 `/pub`。
  ///
  /// 纯函数，不碰网络和 prefs，方便单测（见 test/app_update_base_url_test.dart）。
  static String normalizeBaseUrl(String raw) {
    String v = raw.trim();
    if (v.isEmpty) return kDefaultBase;
    v = v.replaceAll(RegExp(r'/+$'), '');
    if (v.toLowerCase().endsWith('/update.json')) {
      v = v.substring(0, v.length - '/update.json'.length);
      v = v.replaceAll(RegExp(r'/+$'), '');
    }
    final Uri? uri = Uri.tryParse(v);
    if (uri == null || uri.host.isEmpty) return v;
    if (kOfficialHosts.contains(uri.host.toLowerCase()) &&
        (uri.path.isEmpty || uri.path == '/')) {
      return kDefaultBase;
    }
    return v;
  }

  static const String _kBaseKey = 'update_base_url';
  static const MethodChannel _channel =
      MethodChannel('com.netsince.dna/updater');

  /// 读取自定义更新地址（空 = 用默认）。
  ///
  /// 读出来顺手做一次迁移：老版本把默认值写成了站点根（`...icu`），
  /// 那份值会一直盖住新默认，导致「检查更新」永远 404。这里如果是旧默认，
  /// 直接改写成 [kDefaultBase] 并存回去。
  Future<String> baseUrl() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String saved = (prefs.getString(_kBaseKey) ?? '').trim();
      if (saved.isEmpty) return kDefaultBase;
      final String norm = normalizeBaseUrl(saved);
      if (norm != saved) await prefs.setString(_kBaseKey, norm);
      return norm;
    } catch (_) {
      return kDefaultBase;
    }
  }

  /// 保存更新地址；留空表示「跟默认走」。写入前先规范一遍。
  Future<void> setBaseUrl(String value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String v = value.trim().isEmpty ? '' : normalizeBaseUrl(value);
    await prefs.setString(_kBaseKey, v);
  }

  /// 当前安装版本（android 用 buildNumber 当 versionCode）。
  Future<String> currentVersion() async {
    // 桌面端以 prefs 里的产品版本为准（exe 的 VERSIONINFO 改不了，见 ProductVersion）。
    if (!Platform.isAndroid && ProductVersion.current.trim().isNotEmpty) {
      return ProductVersion.current.trim();
    }
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      return info.version.trim().isEmpty ? info.buildNumber.trim() : info.version.trim();
    } catch (_) {
      return '';
    }
  }

  Future<int> currentVersionCode() async {
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      return int.tryParse(info.buildNumber.trim()) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// 拉取清单；失败返回 null。
  ///
  /// 先按 [normalizeBaseUrl] 规范地址直接取一次；如果主机是官方域名、
  /// 却不是默认目录（典型：老安装里残留的站点根），再兜底试 [kDefaultBase]。
  Future<AppUpdateManifest?> fetch({String? base}) async {
    final String root = normalizeBaseUrl(base ?? await baseUrl());
    final AppUpdateManifest? direct = await _fetchFrom(root);
    if (direct != null) return direct;
    final Uri? uri = Uri.tryParse(root);
    final bool official = uri != null && kOfficialHosts.contains(uri.host.toLowerCase());
    if (official && root != kDefaultBase) return _fetchFrom(kDefaultBase);
    return null;
  }

  Future<AppUpdateManifest?> _fetchFrom(String root) async {
    final Uri uri = Uri.parse('$root/update.json');
    try {
      final http.Response res =
          await http.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      final Object? decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! Map<String, dynamic>) return null;
      final Object? node = Platform.isAndroid
          ? decoded['android']
          : (Platform.isWindows ? decoded['windows'] : null);
      if (node is! Map<String, dynamic>) return null;
      final String url = '${node['url'] ?? ''}'.trim();
      if (url.isEmpty) return null;
      final String version = Platform.isAndroid
          ? '${node['versionName'] ?? node['version'] ?? ''}'.trim()
          : '${node['version'] ?? node['versionName'] ?? ''}'.trim();
      return AppUpdateManifest(
        version: version,
        url: url,
        versionCode: (node['versionCode'] as num?)?.toInt(),
        notes: '${node['notes'] ?? ''}'.trim(),
      );
    } catch (_) {
      return null;
    }
  }

  /// 静默检查：有更新时返回清单（不做任何 UI），失败或无需更新返回 null。
  Future<AppUpdateManifest?> checkSilently() async {
    try {
      final AppUpdateManifest? manifest = await fetch();
      if (manifest == null) return null;
      if (!await isNewer(manifest)) return null;
      return manifest;
    } catch (_) {
      return null;
    }
  }

  /// 清单里的版本是否比本机新。
  Future<bool> isNewer(AppUpdateManifest manifest) async {
    if (Platform.isAndroid && manifest.versionCode != null) {
      return manifest.versionCode! > await currentVersionCode();
    }
    final String local = await currentVersion();
    if (local.isEmpty || manifest.version.isEmpty) return false;
    if (!parseVersion(local).isValid || !parseVersion(manifest.version).isValid) {
      return false;
    }
    return isRemoteNewer(local, manifest.version);
  }

  /// 下载到临时目录，返回文件路径；[onProgress] 为 0–1。
  ///
  /// [onBytes] 额外给出「已收字节 / 总字节」（总长未知时为 0），
  /// 主界面的下载按钮用它算实时网速 —— 只给 0–1 的进度算不出速度。
  /// 分段并发下载。
  ///
  /// 境外的单条连接只有 160 KB/s 左右，但并发能线性叠加（实测 8 路合计约
  /// 900 KB/s，75 MB 的包从 8 分钟压到 1 分半）。所以先探测服务器支不支持
  /// Range：支持就把文件切成 8 段同时下，最后按序拼接；不支持就退回单流。
  Future<String> download(
    String url, {
    void Function(double progress)? onProgress,
    void Function(int received, int total)? onBytes,
  }) async {
    final Directory dir = await getTemporaryDirectory();
    final String name = url.split('/').last.split('?').first;
    final String safeName = name.isEmpty
        ? 'dna-update-${DateTime.now().millisecondsSinceEpoch}.bin'
        : name;
    final File out = File(
      '${dir.path}${Platform.pathSeparator}$safeName',
    );

    final int total = await _probeTotal(url);
    if (total <= 0) {
      return _downloadSingle(
        url,
        out,
        onProgress: onProgress,
        onBytes: onBytes,
      );
    }

    const int parts = 16;
    final int chunk = (total + parts - 1) ~/ parts;
    final List<File> slices = <File>[];
    final List<Future<void>> jobs = <Future<void>>[];
    int received = 0;
    void report(int delta) {
      received += delta;
      if (total > 0) {
        onProgress?.call((received / total).clamp(0.0, 1.0));
      }
      onBytes?.call(received, total);
    }

    for (int i = 0; i < parts; i++) {
      final int start = i * chunk;
      if (start >= total) {
        break;
      }
      final int last = start + chunk - 1;
      final int end = last < total - 1 ? last : total - 1;
      final File slice = File('${out.path}.part$i');
      slices.add(slice);
      jobs.add(_downloadRange(url, start, end, slice, report));
    }
    if (jobs.isEmpty) {
      return _downloadSingle(
        url,
        out,
        onProgress: onProgress,
        onBytes: onBytes,
      );
    }
    try {
      await Future.wait<void>(jobs);
      final IOSink sink = out.openWrite();
      try {
        for (final File slice in slices) {
          await sink.addStream(slice.openRead());
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
    } finally {
      for (final File slice in slices) {
        if (await slice.exists()) {
          await slice.delete();
        }
      }
    }
    return out.path;
  }

  /// 探测文件总长：返回 >0 表示服务器支持 Range，可以分段。
  Future<int> _probeTotal(String url) async {
    try {
      final http.Request req = http.Request('GET', Uri.parse(url));
      req.headers['Range'] = 'bytes=0-1023';
      final http.StreamedResponse res =
          await req.send().timeout(const Duration(seconds: 20));
      final String? range = res.headers['content-range'];
      await res.stream.drain<void>();
      if (res.statusCode != 206 || range == null || !range.contains('/')) {
        return 0;
      }
      final int total = int.tryParse(range.split('/').last.trim()) ?? 0;
      // 小文件分段没意义，反而多几次握手。
      return total > 4 * 1024 * 1024 ? total : 0;
    } catch (_) {
      return 0;
    }
  }

  /// 下载其中一段，失败重试 3 次；每收一块就报一次增量。
  Future<void> _downloadRange(
    String url,
    int start,
    int end,
    File file,
    void Function(int delta) report,
  ) async {
    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        final http.Request req = http.Request('GET', Uri.parse(url));
        req.headers['Range'] = 'bytes=$start-$end';
        final http.StreamedResponse res =
            await req.send().timeout(const Duration(minutes: 5));
        if (res.statusCode != 206 && res.statusCode != 200) {
          throw AppUpdateException('下载失败：HTTP ${res.statusCode}');
        }
        final IOSink sink = file.openWrite();
        try {
          await for (final List<int> data in res.stream) {
            sink.add(data);
            report(data.length);
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
        return;
      } catch (_) {
        if (attempt == 2) {
          rethrow;
        }
        await Future<void>.delayed(
          Duration(milliseconds: 500 * (attempt + 1)),
        );
      }
    }
  }

  /// 老路子：一条连接从头下到尾，服务器不支持 Range 时用。
  Future<String> _downloadSingle(
    String url,
    File out, {
    void Function(double progress)? onProgress,
    void Function(int received, int total)? onBytes,
  }) async {
    final http.Request req = http.Request('GET', Uri.parse(url));
    final http.StreamedResponse res = await req.send().timeout(
          const Duration(minutes: 10),
        );
    if (res.statusCode != 200) {
      throw AppUpdateException('下载失败：HTTP ${res.statusCode}');
    }
    final int total = res.contentLength ?? 0;
    int received = 0;
    final IOSink sink = out.openWrite();
    try {
      await for (final List<int> chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress?.call((received / total).clamp(0.0, 1.0));
        }
        onBytes?.call(received, total);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    return out.path;
  }

  /// 安卓：交给系统安装器。用户仍需在系统弹窗里点「安装」。
  Future<void> installAndroid(String apkPath) async {
    final bool ok = await _channel
            .invokeMethod<bool>('installApk', <String, String>{'path': apkPath}) ??
        false;
    if (!ok) throw const AppUpdateException('无法唤起系统安装器');
  }

  /// 桌面：解压整合包，写一个替换脚本，退出本进程后覆盖并重启。
  Future<void> applyWindows(String zipPath) async {
    final Directory temp = await getTemporaryDirectory();
    final String work = '${temp.path}${Platform.pathSeparator}dna_update';
    final Directory workDir = Directory(work);
    if (await workDir.exists()) {
      await workDir.delete(recursive: true);
    }
    await workDir.create(recursive: true);
    final String extractDir = '$work\\extract';

    final ProcessResult unzip = await Process.run(
      'powershell.exe',
      <String>[
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        'Expand-Archive -LiteralPath "$zipPath" -DestinationPath "$extractDir" -Force',
      ],
    );
    if (unzip.exitCode != 0) {
      throw AppUpdateException('解压失败：${unzip.stderr}');
    }

    // 包根目录可能直接是程序目录，也可能套了一层（如「电脑版」）。
    String src = extractDir;
    final Directory extract = Directory(extractDir);
    if (!File('$extractDir\\dna.exe').existsSync()) {
      for (final Directory sub in extract.listSync().whereType<Directory>()) {
        if (File('${sub.path}\\dna.exe').existsSync()) {
          src = sub.path;
          break;
        }
        for (final Directory d2 in sub.listSync().whereType<Directory>()) {
          if (File('${d2.path}\\dna.exe').existsSync()) {
            src = d2.path;
            break;
          }
        }
      }
    }
    if (!File('$src\\dna.exe').existsSync()) {
      throw const AppUpdateException('更新包结构不对：解压后没找到 dna.exe');
    }

    final String exeDir = File(Platform.resolvedExecutable).parent.path;
    String q(String v) => "'${v.replaceAll("'", "''")}'";
    final File script = File('$work\\apply_update.ps1');
    await script.writeAsString(
      <String>[
        r'$ErrorActionPreference = "SilentlyContinue"',
        '\$src = ${q(src)}',
        '\$dst = ${q(exeDir)}',
        'Start-Sleep -Seconds 3',
        'while (Get-Process dna -ErrorAction SilentlyContinue) { Start-Sleep -Seconds 1 }',
        'robocopy \$src \$dst /MIR /NFL /NDL /NJH /NJS /NP | Out-Null',
        'Start-Process "\$dst\\dna.exe"',
        'Remove-Item \$PSCommandPath -Force',
      ].join('\r\n'),
      encoding: const Utf8Codec(),
    );
    // 带 BOM 写，PowerShell 5.1 才按 UTF-8 解析中文路径。
    final List<int> bytes = await script.readAsBytes();
    if (bytes.length < 3 || bytes[0] != 0xEF) {
      await script.writeAsBytes(
        <int>[0xEF, 0xBB, 0xBF, ...bytes],
        flush: true,
      );
    }
    await Process.start(
      'powershell.exe',
      <String>[
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-WindowStyle',
        'Hidden',
        '-File',
        script.path,
      ],
      mode: ProcessStartMode.detached,
    );
    exit(0);
  }
}

/// 应用内更新过程中的可读错误。
class AppUpdateException implements Exception {
  const AppUpdateException(this.message);
  final String message;

  @override
  String toString() => message;
}

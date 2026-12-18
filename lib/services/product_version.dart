import 'package:shared_preferences/shared_preferences.dart';

/// 产品版本号（桌面端用）。
///
/// 为什么不用 `package_info_plus`：它读的是 exe 的 VERSIONINFO，而我们的桌面
/// runner 是官方预编译的 `dna.exe`，本机没有 MSVC 改不了资源 —— 于是 exe 版本
/// 永远停在 0.3.5.10，应用内更新（`update.json` 里 windows.version）就永远比不出来。
///
/// 所以桌面端改成「首次启动把打包版本写进 prefs，之后以 prefs 为准」，
/// 更新器下载完新包后把清单里的版本写进去，下次启动就显示新版本。
class ProductVersion {
  ProductVersion._();

  static const String prefsKey = 'product_version';

  /// 本包发布时的版本号；换版本时改这里（只影响首次启动的基线）。
  static const String buildVersion = '1.2.34';

  static String current = buildVersion;

  static Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      // 以「本包的 buildVersion」为准：换了新包就该显示新版本。
      // （store 里可能是旧包的号，比如应用内更新前的 1.0.6。）
      final String saved = (prefs.getString(prefsKey) ?? '').trim();
      current = buildVersion;
      if (saved != buildVersion) {
        await prefs.setString(prefsKey, buildVersion);
      }
    } catch (_) {
      current = buildVersion;
    }
  }

  static Future<void> set(String version) async {
    final String v = version.trim();
    if (v.isEmpty) return;
    current = v;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, v);
    } catch (_) {}
  }
}

// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/material.dart';

import 'package:dna/theme/tokens.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/product_version.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:dna/services/app_update_service.dart';
import 'package:dna/services/update_service.dart';
import 'package:dna/widgets/fit_text.dart';
import 'authors_page.dart';
import 'license_page.dart' as dna_license;
import 'open_source_page.dart';
import 'update_dialog.dart';

/// 应用信息：名称、版本、作者、官网等。
abstract final class AppInfo {
  static const String name = 'DNA ULTRA';
  static const String nameEn = 'Duet Nurturing Ally · Ultra';
  static const String tagline = '开源 · 数据本地 · 隐私优先的角色扮演 APP';
  static const String officialSite = 'https://panel.bianca-lfex.icu';
  static const String downloadPage = 'https://panel.bianca-lfex.icu/pub/';
  static const String community = 'https://dnaisland.nb6.ltd';
  static const String sourceRepo = 'https://github.com/netsince/dna-app';
  static const String communityRepo = 'https://github.com/netsince/dnaisland';
  static const String supportEmail = 'supportdna@netsince.com';
  static const String supportEmail2 = 'support@netsince.com';
}

/// 关于页面：展示软件名称、版本、作者、官网、社区、许可证等信息。
class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  String _version = '';
  bool _checking = false;

  final UpdateService _updateService = UpdateService();

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  /// 手动检查更新。用户主动触发,失败时明确告知。
  Future<void> _checkUpdate() async {
    if (_checking) return;
    setState(() => _checking = true);
    final UpdateCheckResult result = await _updateService.check();
    if (!mounted) return;
    setState(() => _checking = false);

    switch (result) {
      case UpdateAvailable(:final UpdateInfo info):
        await showUpdateDialog(context, info);
      case UpdateUpToDate():
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: FitText('已是最新版本。'),
            duration: Duration(milliseconds: 1500),
          ),
        );
      case UpdateCheckFailed(:final UpdateCheckError error):
        final String why = switch (error) {
          UpdateCheckError.network => '网络连接失败',
          UpdateCheckError.http => '服务器返回异常',
          UpdateCheckError.malformed => '返回数据无法识别',
          UpdateCheckError.localVersionUnavailable => '读取本地版本号失败',
        };
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: FitText('获取更新失败：$why，可能不是最新版。'),
            duration: const Duration(milliseconds: 2500),
          ),
        );
    }
  }

  Future<void> _loadVersion() async {
    // 桌面端版本号来自 prefs（exe 的 VERSIONINFO 改不了，见 ProductVersion）。
    if (!Platform.isAndroid && ProductVersion.current.trim().isNotEmpty) {
      if (!mounted) return;
      setState(() => _version = ProductVersion.current.trim());
      return;
    }
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      final String v = info.version.trim();
      final String b = info.buildNumber.trim();
      setState(() {
        _version = v.isEmpty
            ? b
            : (b.isEmpty || b == v ? v : '$v+$b');
      });
    } catch (_) {}
  }

  Future<void> _open(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: FitText('无法打开链接：$url')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final ts = theme.textTheme;

    return Scaffold(
      appBar: AppBar(title: const FitText('关于与开源')),
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double w = constraints.maxWidth > 900 ? 900 : constraints.maxWidth;
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: w),
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                children: <Widget>[
                  // ===== 1. 应用 Logo 与版本 =====
                  Center(
                    child: Column(
                      children: <Widget>[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.asset(
                            'assets/app_icon.png',
                            width: 88,
                            height: 88,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.auto_awesome,
                              size: 88,
                              color: cs.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        FitText(
                          AppInfo.name,
                          style: ts.headlineSmall?.copyWith(fontWeight: AppWeight.medium),
                        ),
                        const SizedBox(height: 2),
                        FitText(
                          AppInfo.nameEn,
                          style: ts.bodyMedium?.copyWith(color: cs.outline),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: cs.primaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: FitText(
                            _version.isEmpty ? '版本加载中…' : 'v$_version',
                            style: ts.labelMedium?.copyWith(
                              color: cs.onPrimaryContainer,
                              fontWeight: AppWeight.medium,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        FitText(
                          AppInfo.tagline,
                          textAlign: TextAlign.center,
                          style: ts.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ===== 2. 检查更新 =====
                  Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.system_update_alt,
                            color: cs.onPrimaryContainer, size: 20),
                      ),
                      title: const FitText('检查更新'),
                      subtitle: FitText(_checking
                          ? '正在检查…'
                          : '当前 v${_version.isEmpty ? "未知" : _version}'),
                      trailing: _checking
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: _checking ? null : _checkUpdate,
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ===== 2.5 应用内更新 =====
                  const _InAppUpdateCard(),

                  const SizedBox(height: 16),

                  // ===== 3. 项目成员 =====
                  Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.people_outline, color: cs.onPrimaryContainer, size: 20),
                      ),
                      title: const FitText('项目参与人员名册'),
                      subtitle: const FitText('查看设计、研发与维护人员分工及个人网站'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const AuthorsPage()),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ===== 4. 官方站点与社区 =====
                  Card(
                    child: Padding(
                      padding: AppInsets.card,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Icon(Icons.forum_outlined,
                                  size: AppSize.iconCard,
                                  color: cs.primary),
                              AppSpacing.wSm,
                              Expanded(
                                child: FitText('官方支持与社区',
                                    style: AppTextStyles.sectionTitle(theme)),
                              ),
                            ],
                          ),
                          AppSpacing.hSm,
                          _LinkRow(
                            icon: Icons.language,
                            title: '官方网站',
                            subtitle: AppInfo.officialSite,
                            onTap: () => _open(context, AppInfo.officialSite),
                          ),
                          const Divider(height: 1),
                          _LinkRow(
                            icon: Icons.forum_outlined,
                            title: 'DNA 社区',
                            subtitle: AppInfo.community,
                            onTap: () => _open(context, AppInfo.community),
                          ),
                          const Divider(height: 1),
                          _LinkRow(
                            icon: Icons.code,
                            title: 'GitHub 源代码仓库',
                            subtitle: AppInfo.sourceRepo,
                            onTap: () => _open(context, AppInfo.sourceRepo),
                          ),
                          const Divider(height: 1),
                          _LinkRow(
                            icon: Icons.email_outlined,
                            title: '反馈支持邮箱',
                            subtitle: AppInfo.supportEmail,
                            onTap: () => _open(context, 'mailto:${AppInfo.supportEmail}'),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ===== 4. 开源与许可证 =====
                  Card(
                    child: Padding(
                      padding: AppInsets.card,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Icon(Icons.balance_outlined,
                                  size: AppSize.iconCard,
                                  color: cs.primary),
                              AppSpacing.wSm,
                              Expanded(
                                child: FitText('开源与许可证',
                                    style: AppTextStyles.sectionTitle(theme)),
                              ),
                            ],
                          ),
                          AppSpacing.hXs,
                          FitText(
                            '源代码采用 netSince 项目公开许可证 (nSPPL)，美术与标志资源采用 CC BY-NC-ND 4.0，'
                            '内置字体思源黑体采用 SIL Open Font License 1.1。',
                            style: ts.bodySmall?.copyWith(color: cs.outline),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(builder: (_) => const dna_license.LicensePage()),
                                  ),
                                  icon: const Icon(Icons.description_outlined, size: 18),
                                  label: const FitText('许可证全文'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(builder: (_) => const OpenSourcePage()),
                                  ),
                                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                                  label: const FitText('第三方组件'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ts = Theme.of(context).textTheme;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(icon, color: cs.primary, size: 20),
      title: FitText(title, style: ts.bodyMedium?.copyWith(fontWeight: AppWeight.medium)),
      subtitle: FitText(subtitle, style: ts.bodySmall?.copyWith(color: cs.primary)),
      trailing: const Icon(Icons.open_in_new, size: 16),
      onTap: onTap,
    );
  }
}

/// 应用内更新卡片：检查清单 → 下载 → 触发安装（安卓）/ 替换并重启（桌面）。
class _InAppUpdateCard extends StatefulWidget {
  const _InAppUpdateCard();

  @override
  State<_InAppUpdateCard> createState() => _InAppUpdateCardState();
}

class _InAppUpdateCardState extends State<_InAppUpdateCard> {
  final TextEditingController _baseCtrl = TextEditingController();
  bool _busy = false;
  String _status = '';
  double? _progress;
  AppUpdateManifest? _manifest;
  String _current = '';

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _baseCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final String base = await AppUpdateService.instance.baseUrl();
    final String cur = await AppUpdateService.instance.currentVersion();
    if (!mounted) return;
    setState(() {
      _baseCtrl.text = base;
      _current = cur;
    });
  }

  Future<void> _check() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = '正在检查…';
      _manifest = null;
    });
    await AppUpdateService.instance.setBaseUrl(_baseCtrl.text);
    // 把输入框换成真正会被请求的地址，避免「看着是 A、其实查的是 B」。
    final String effective = AppUpdateService.normalizeBaseUrl(_baseCtrl.text);
    if (effective != _baseCtrl.text.trim() && mounted) {
      _baseCtrl.text = effective;
    }
    final AppUpdateManifest? m = await AppUpdateService.instance.fetch();
    if (!mounted) return;
    if (m == null) {
      setState(() {
        _busy = false;
        _status = '没拉到更新清单（$effective/update.json）：'
            '确认地址能访问，且该目录下有 update.json';
      });
      return;
    }
    final bool newer = await AppUpdateService.instance.isNewer(m);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _manifest = newer ? m : null;
      _status = newer
          ? '发现新版本 ${m.version}（当前 ${_current.isEmpty ? "未知" : _current}）'
          : '已是最新版本（${m.version}）';
    });
  }

  Future<void> _install() async {
    final AppUpdateManifest? m = _manifest;
    if (m == null || _busy) return;
    setState(() {
      _busy = true;
      _status = '正在下载…';
      _progress = 0;
    });
    try {
      final String path = await AppUpdateService.instance.download(
        m.url,
        onProgress: (double p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      setState(() {
        _status = Platform.isAndroid ? '下载完成，正在唤起安装器…' : '下载完成，准备替换文件…';
      });
      if (Platform.isAndroid) {
        await AppUpdateService.instance.installAndroid(path);
        if (!mounted) return;
        setState(() {
          _busy = false;
          _progress = null;
          _status = '已交给系统安装器，按提示完成安装';
        });
      } else {
        // 先把目标版本记下来，覆盖重启后由 ProductVersion 落地。
        try {
          final SharedPreferences prefs = await SharedPreferences.getInstance();
          await prefs.setString('update_pending_version', m.version);
        } catch (_) {}
        await AppUpdateService.instance.applyWindows(path);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = null;
        _status = '更新失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme ts = theme.textTheme;
    final AppUpdateManifest? m = _manifest;

    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.download_for_offline_outlined,
                    size: AppSize.iconCard, color: cs.primary),
                AppSpacing.wSm,
                Expanded(
                  child: FitText('应用内更新',
                      style: AppTextStyles.sectionTitle(theme)),
                ),
              ],
            ),
            AppSpacing.hSm,
            FitText(
              '从更新地址读取 update.json，下载后直接在应用里安装',
              style: ts.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            AppSpacing.hSm,
            TextField(
              controller: _baseCtrl,
              decoration: const InputDecoration(
                labelText: '更新地址',
                hintText: AppUpdateService.kDefaultBase,
                helperText: '该地址根目录需有 update.json',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onSubmitted: (_) => _check(),
            ),
            AppSpacing.hSm,
            Row(
              children: <Widget>[
                OutlinedButton(
                  onPressed: _busy ? null : _check,
                  child: const FitText('检查更新'),
                ),
                AppSpacing.wSm,
                FilledButton(
                  onPressed: (_busy || m == null) ? null : _install,
                  child: FitText(
                    Platform.isAndroid ? '下载并安装' : '下载并更新',
                  ),
                ),
              ],
            ),
            if (_progress != null) ...<Widget>[
              AppSpacing.hSm,
              LinearProgressIndicator(value: _progress),
            ],
            if (_status.isNotEmpty) ...<Widget>[
              AppSpacing.hSm,
              FitText(
                _status,
                style: ts.bodySmall?.copyWith(color: cs.outline),
              ),
            ],
            if (m != null && m.notes.isNotEmpty) ...<Widget>[
              AppSpacing.hSm,
              FitText(
                m.notes,
                style: ts.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
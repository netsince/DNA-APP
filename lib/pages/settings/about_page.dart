import 'package:material_ui/material_ui.dart';

import 'settings_anchor.dart';

import 'package:dna/theme/tokens.dart';
import 'package:dna/utils/ui_feedback.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:dna/services/update_service.dart';
import 'package:dna/widgets/fit_text.dart';
import 'package:dna/state/app_controller.dart';

import 'authors_page.dart';
import 'developer_options_unlock.dart';
import 'license_page.dart' as dna_license;
import 'open_source_page.dart';
import 'update_dialog.dart';

/// 应用信息：名称、版本、作者、官网等。
abstract final class AppInfo {
  static const String name = '与汝共奏';
  static const String nameEn = 'Duet Nurturing Ally';
  static const String tagline = '开源 · 数据本地 · 隐私优先的角色扮演 APP';
  static const String officialSite = 'https://dnaopensource.netsince.com';
  static const String downloadPage =
      'https://dnaopensource.netsince.com/download';
  static const String community = 'https://dnaisland.nb6.ltd';
  static const String sourceRepo = 'https://github.com/netsince/dna-app';
  static const String communityRepo = 'https://github.com/netsince/dnaisland';
  static const String supportEmail = 'supportdna@netsince.com';
  static const String supportEmail2 = 'support@netsince.com';
}

/// 关于页面：展示软件名称、版本、作者、官网、社区、许可证等信息。
///
/// 版本号本身是个隐藏开关：连点 10 次解锁「开发者选项」，再连点 10 次收起。
class AboutPage extends StatefulWidget {
  const AboutPage({super.key, required this.controller, this.focusItemId});
  final String? focusItemId;

  final AppController controller;

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  /// 连点计数（10 次 / 3 秒内）。
  final DeveloperUnlockCounter _unlockCounter = DeveloperUnlockCounter();

  String _version = '';
  bool _checking = false;

  final UpdateService _updateService = UpdateService();

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  /// 版本号连点：满 10 次切换「开发者选项」。
  Future<void> _onVersionTap() async {
    if (!_unlockCounter.tap(DateTime.now())) return;
    final bool unlocked = !widget.controller.settings.developerOptionsUnlocked;
    await widget.controller.saveDeveloperOptionsUnlocked(unlocked: unlocked);
    if (!mounted) return;
    showSnack(context, unlocked ? '开发者选项已开启' : '开发者选项已收起');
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
        showSnack(context, '已是最新版本。', duration: Duration(milliseconds: 1500));
      case UpdateCheckFailed(:final UpdateCheckError error):
        final String why = switch (error) {
          UpdateCheckError.network => '网络连接失败',
          UpdateCheckError.http => '服务器返回异常',
          UpdateCheckError.malformed => '返回数据无法识别',
          UpdateCheckError.localVersionUnavailable => '读取本地版本号失败',
        };
        showSnack(
          context,
          '获取更新失败：$why，可能不是最新版。',
          duration: const Duration(milliseconds: 2500),
        );
    }
  }

  Future<void> _loadVersion() async {
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      final String v = info.version.trim();
      final String b = info.buildNumber.trim();
      setState(() {
        _version = v.isEmpty ? b : (b.isEmpty || b == v ? v : '$v+$b');
      });
    } catch (_) {}
  }

  Future<void> _open(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      showSnack(context, '无法打开链接：$url');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final ts = theme.textTheme;

    return Scaffold(
      appBar: AppBar(title: const FitText('更新与关于')),
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double w = constraints.maxWidth > AppSize.pageMaxWidth
              ? AppSize.pageMaxWidth
              : constraints.maxWidth;
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: w),
              child: settingsList(
                target: widget.focusItemId,
                padding: const EdgeInsets.symmetric(
                  vertical: 20,
                  horizontal: 16,
                ),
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
                          style: ts.headlineSmall?.copyWith(
                            fontWeight: AppWeight.medium,
                          ),
                        ),
                        const SizedBox(height: 2),
                        FitText(
                          AppInfo.nameEn,
                          style: ts.bodyMedium?.copyWith(color: cs.outline),
                        ),
                        const SizedBox(height: 8),
                        // 连点 10 次解锁/收起开发者选项（再点 10 次反向切换）。
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _onVersionTap,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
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
                        ),
                        const SizedBox(height: 8),
                        FitText(
                          AppInfo.tagline,
                          textAlign: TextAlign.center,
                          style: ts.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  anchorSetting(
                    widget.focusItemId,
                    'autoUpdate',
                    ListenableBuilder(
                      listenable: widget.controller.settingsChanges,
                      builder: (context, _) => SwitchListTile(
                        title: const Text('启动时检查更新'),
                        subtitle: const Text('有新版本时提醒，不自动安装'),
                        value: widget.controller.settings.updateCheckEnabled,
                        onChanged: (value) => widget.controller.patchSettings(
                          'updateCheckEnabled',
                          value,
                        ),
                      ),
                    ),
                  ),
                  anchorSetting(
                    widget.focusItemId,
                    'updates',
                    Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: cs.primaryContainer.withValues(
                              alpha: AppAlpha.a60,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.system_update_alt,
                            color: cs.onPrimaryContainer,
                            size: 20,
                          ),
                        ),
                        title: const FitText('检查更新'),
                        subtitle: FitText(
                          _checking
                              ? '正在检查…'
                              : '当前 v${_version.isEmpty ? "未知" : _version}',
                        ),
                        trailing: _checking
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.chevron_right),
                        onTap: _checking ? null : _checkUpdate,
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  anchorSetting(
                    widget.focusItemId,
                    'authors',
                    Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: cs.primaryContainer.withValues(
                              alpha: AppAlpha.a60,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.people_outline,
                            color: cs.onPrimaryContainer,
                            size: 20,
                          ),
                        ),
                        title: const FitText('项目参与人员名册'),
                        subtitle: const FitText('查看设计、研发与维护人员分工及个人网站'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AuthorsPage(),
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  anchorSetting(
                    widget.focusItemId,
                    'support',
                    Card(
                      child: Padding(
                        padding: AppInsets.card,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Icon(
                                  Icons.forum_outlined,
                                  size: AppSize.iconCard,
                                  color: cs.primary,
                                ),
                                AppSpacing.wSm,
                                Expanded(
                                  child: FitText(
                                    '官方支持与社区',
                                    style: AppTextStyles.sectionTitle(theme),
                                  ),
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
                              onTap: () => _open(
                                context,
                                'mailto:${AppInfo.supportEmail}',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  anchorSetting(
                    widget.focusItemId,
                    'license',
                    Card(
                      child: Padding(
                        padding: AppInsets.card,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Icon(
                                  Icons.balance_outlined,
                                  size: AppSize.iconCard,
                                  color: cs.primary,
                                ),
                                AppSpacing.wSm,
                                Expanded(
                                  child: FitText(
                                    '开源与许可证',
                                    style: AppTextStyles.sectionTitle(theme),
                                  ),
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
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const dna_license.LicensePage(),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.description_outlined,
                                      size: 18,
                                    ),
                                    label: const FitText('许可证全文'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => const OpenSourcePage(),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.menu_book_outlined,
                                      size: 18,
                                    ),
                                    label: const FitText('第三方组件'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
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
      title: FitText(
        title,
        style: ts.bodyMedium?.copyWith(fontWeight: AppWeight.medium),
      ),
      subtitle: FitText(
        subtitle,
        style: ts.bodySmall?.copyWith(color: cs.primary),
      ),
      trailing: const Icon(Icons.open_in_new, size: 16),
      onTap: onTap,
    );
  }
}

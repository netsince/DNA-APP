import 'package:material_ui/material_ui.dart';

import 'package:dna/theme/tokens.dart';

import '../../services/update_service.dart';
import '../../state/app_controller.dart';
import '../../utils/ui_feedback.dart';

import 'package:dna/widgets/app_content_frame.dart';
import 'package:dna/widgets/fit_text.dart';

import '../splash/splash_animations.dart';
import '../splash/splash_preview_dialog.dart';
import 'free_image_settings_page.dart';
import 'update_dialog.dart';
import 'update_settings_page.dart';

class AdvancedSettingsPage extends StatefulWidget {
  const AdvancedSettingsPage({super.key, required this.controller});
  final AppController controller;

  @override
  State<AdvancedSettingsPage> createState() => _AdvancedSettingsPageState();
}

class _AdvancedSettingsPageState extends State<AdvancedSettingsPage> {
  late final TextEditingController _cmdCtrl;
  static const _clearCmd =
      'CLEAR ALL DATAS YES I DO THIS PLEASE DEL MY DATAS THANK YOU 114514';

  @override
  void initState() {
    super.initState();
    _cmdCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _cmdCtrl.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final cmd = _cmdCtrl.text;
    if (cmd == _clearCmd) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('清空全部数据？'),
          content: const Text('本机数据将被清空。请先确认已导出需要保留的备份。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                '清空全部数据',
                style: TextStyle(color: Theme.of(ctx).colorScheme.error),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      await widget.controller.clearAllData();
      if (!mounted) return;
      _cmdCtrl.clear();
      showSnack(context, '数据已清除。');
      return;
    }

    // 进入「更新设置」页(开关启动时检查更新)。
    if (cmd == 'setupdatepage') {
      _cmdCtrl.clear();
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => UpdateSettingsPage(controller: widget.controller),
        ),
      );
      return;
    }

    // 进入「自由剪图」页(开关所有图片编辑器的裁剪比例限制)。
    if (cmd == 'freeimage') {
      _cmdCtrl.clear();
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => FreeImageSettingsPage(controller: widget.controller),
        ),
      );
      return;
    }

    // 手动构造一个假更新(999.999.999 / 日志「测试」),用来预览更新窗口。
    if (cmd == 'tryupdate') {
      _cmdCtrl.clear();
      final UpdateInfo info = debugUpdateInfo(DateTime.now());
      await showUpdateDialog(context, info);
      return;
    }

    showSnack(context, '未知指令或指令不匹配。');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const FitText('开发者选项')),
      body: AppContentFrame(
        maxWidth: AppSize.pageMaxWidth,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cs.errorContainer.withValues(alpha: AppAlpha.a30),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: cs.error.withValues(alpha: AppAlpha.a30),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: cs.error,
                      ),
                      const SizedBox(width: 8),
                      FitText(
                        '危险操作',
                        style: TextStyle(
                          fontWeight: AppWeight.medium,
                          color: cs.error,
                          fontSize: AppFontSize.subtitle,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FitText(
                    '命令区分大小写。部分操作不可撤销。',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _cmdCtrl,
                    decoration: const InputDecoration(
                      labelText: '输入命令',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _run,
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.error,
                        foregroundColor: cs.onError,
                      ),
                      child: const FitText('执行命令'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // 开场动画预览：动画只在冷启动出现一次，改完设置没法立刻看效果，
            // 这里给一个当场可重播的预览。
            Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              color: cs.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: AppAlpha.a40),
                ),
              ),
              child: ListTile(
                leading: const Icon(Icons.theaters_outlined),
                title: const FitText('预览开场动画'),
                subtitle: FitText('当前：${_currentSplashAnimation.label}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _previewSplash,
              ),
            ),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              color: cs.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: AppAlpha.a40),
                ),
              ),
              child: ListTile(
                leading: const Icon(Icons.restart_alt),
                title: const FitText('重新进入 OOBE'),
                subtitle: const FitText('重新走一遍首次启动引导'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _restartOobe,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 预览要和启动时看到的一致：引导没走完时启动播的是首次启动动画。
  SplashAnimationSpec get _currentSplashAnimation => effectiveSplashAnimation(
    storedId: widget.controller.settings.splashAnimation,
    completedOobe: widget.controller.settings.completedOobe,
  );

  Future<void> _previewSplash() async {
    await showSplashPreviewDialog(
      context,
      animationId: _currentSplashAnimation.id,
    );
  }

  Future<void> _restartOobe() async {
    await widget.controller.restartOobe();
    if (!mounted) return;
    Navigator.of(context).pop();
  }
}

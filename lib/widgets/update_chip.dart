import 'package:flutter/material.dart';

import 'package:dna/services/update_notice.dart';
import 'package:dna/theme/tokens.dart';

/// 主界面左下角的更新按钮。
///
/// 一个按钮走完全程，不再让用户去 设置 → 关于 → 应用内更新 里翻：
///
/// | 阶段 | 按钮上写什么 | 点一下 |
/// |------|--------------|--------|
/// | 有新版本 | 新版本 1.2.13 · 75.4 MB | 开始下载 |
/// | 下载中 | 46% · 3.4 MB/s · 34.7/75.4 MB | 无（看进度） |
/// | 下载完 | 下载完成 · 点按安装 | 唤起系统安装器 |
/// | 失败 | 下载失败 · 点按重试 | 重新下载 |
///
/// 长按看更新说明。下载中不提供关闭 —— 中途关掉会留下半个文件，
/// 用户回不来更慌；想停就等它失败或装完。
class UpdateChip extends StatelessWidget {
  const UpdateChip({super.key});

  @override
  Widget build(BuildContext context) {
    final UpdateNotice n = UpdateNotice.instance;
    return AnimatedBuilder(
      animation: n,
      builder: (BuildContext context, Widget? _) {
        if (!n.visible) {
          return const SizedBox.shrink();
        }
        final ColorScheme cs = Theme.of(context).colorScheme;
        final bool downloading = n.phase == UpdatePhase.downloading;
        final bool ready = n.phase == UpdatePhase.ready;
        final bool failed = n.phase == UpdatePhase.failed;

        final String title;
        final String subtitle;
        if (downloading) {
          title = '正在下载 ${(n.progress * 100).toStringAsFixed(0)}%';
          final String size = n.total > 0
              ? '${n.receivedLabel} / ${n.sizeLabel}'
              : n.receivedLabel;
          subtitle = '${n.speedLabel} · $size';
        } else if (ready) {
          title = '下载完成';
          subtitle = '${n.versionLabel} · 点按安装';
        } else if (failed) {
          title = '下载失败';
          subtitle = '点按重试';
        } else {
          title = '新版本 ${n.versionLabel}';
          subtitle = n.sizeLabel.isEmpty
              ? '点按下载'
              : '${n.sizeLabel} · 点按下载';
        }

        return AnimatedSize(
          duration: AppMotion.fast,
          alignment: Alignment.bottomLeft,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _onTap(context, n),
              onLongPress: () => _showDetails(context, n),
              child: Ink(
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHigh.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: failed
                        ? cs.error.withValues(alpha: 0.55)
                        : cs.primary.withValues(alpha: 0.42),
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.36),
                      blurRadius: 22,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _leading(cs, n),
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 176),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: AppFontSize.caption + 1,
                                fontWeight: AppWeight.medium,
                                color: cs.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: AppFontSize.tiny,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            if (downloading) ...<Widget>[
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: n.progress > 0 ? n.progress : null,
                                  minHeight: 3,
                                  backgroundColor:
                                      cs.onSurface.withValues(alpha: 0.12),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (!downloading) ...<Widget>[
                        const SizedBox(width: 4),
                        InkResponse(
                          radius: 16,
                          onTap: () => n.dismiss(),
                          child: Icon(
                            Icons.close,
                            size: 16,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _leading(ColorScheme cs, UpdateNotice n) {
    if (n.phase == UpdatePhase.downloading) {
      final double v = n.progress > 0 ? n.progress : 0;
      return SizedBox(
        width: 26,
        height: 26,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            CircularProgressIndicator(
              value: v > 0 ? v : null,
              strokeWidth: 2.4,
              color: cs.primary,
              backgroundColor: cs.onSurface.withValues(alpha: 0.12),
            ),
            Icon(Icons.arrow_downward, size: 13, color: cs.primary),
          ],
        ),
      );
    }
    final IconData icon = switch (n.phase) {
      UpdatePhase.ready => Icons.install_mobile_outlined,
      UpdatePhase.failed => Icons.refresh,
      _ => Icons.system_update_alt,
    };
    final Color tint = n.phase == UpdatePhase.failed ? cs.error : cs.primary;
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(icon, size: 16, color: tint),
    );
  }

  void _onTap(BuildContext context, UpdateNotice n) {
    switch (n.phase) {
      case UpdatePhase.available:
      case UpdatePhase.failed:
        n.startDownload();
      case UpdatePhase.ready:
        n.install();
      case UpdatePhase.downloading:
      case UpdatePhase.idle:
        break;
    }
  }

  void _showDetails(BuildContext context, UpdateNotice n) {
    final String notes = n.manifest?.notes ?? '';
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) {
        final ColorScheme cs = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: Text('新版本 ${n.versionLabel}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (n.sizeLabel.isNotEmpty)
                Text(
                  '安装包 ${n.sizeLabel}',
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              if (notes.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  notes,
                  style: const TextStyle(
                    fontSize: AppFontSize.body,
                    height: AppLineHeight.body,
                  ),
                ),
              ],
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                n.dismiss();
                Navigator.of(ctx).pop();
              },
              child: const Text('这次不提醒'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('稍后'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _onTap(context, n);
              },
              child: Text(
                n.phase == UpdatePhase.ready ? '安装' : '下载',
              ),
            ),
          ],
        );
      },
    );
  }
}

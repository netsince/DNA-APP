import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/tutorial_sheet.dart';

/// 新手教程总览：每个主题都可重看，也可以一键重置全部「已读」状态。
class TutorialPage extends StatelessWidget {
  const TutorialPage({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final TextTheme tt = Theme.of(context).textTheme;
    final List<TutorialTopic> topics = TutorialService.topics;

    return Scaffold(
      appBar: AppBar(title: const Text('新手教程')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: <Widget>[
          Text(
            '每个功能第一次进入时会自动弹出对应教程；这里的每一条都能随时重看。',
            style: tt.bodySmall?.copyWith(
              height: AppLineHeight.body,
              color: cs.onSurface.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 14),
          for (final TutorialTopic t in topics)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => showTutorialSheet(context, t.id, force: true),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                t.title,
                                style: tt.titleSmall?.copyWith(
                                  fontWeight: AppWeight.medium,
                                  height: AppLineHeight.title,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                t.summary,
                                style: tt.bodySmall?.copyWith(
                                  height: AppLineHeight.body,
                                  color: cs.onSurface.withValues(alpha: 0.66),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          color: cs.onSurface.withValues(alpha: 0.4),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 6),
          Center(
            child: TextButton.icon(
              onPressed: () async {
                await TutorialService.resetAll();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('已重置，下次进入各页面会重新提示')),
                  );
                }
              },
              icon: const Icon(Icons.restart_alt, size: 18),
              label: const Text('重置全部提示'),
            ),
          ),
        ],
      ),
    );
  }
}

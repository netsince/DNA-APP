import 'package:flutter/material.dart';

import 'package:dna/theme/tokens.dart';
import 'package:dna/widgets/fit_text.dart';

import '../../state/app_controller.dart';
import 'ai_service_settings_page.dart';
import '../../widgets/tutorial_sheet.dart';
import 'vision_settings_page.dart';

/// 设置 → AI 接入。
///
/// 一张表单把「用哪个模型」和「识图怎么办」放在同一页：
/// 上半截是聊天模型的入口，下半截直接内嵌图片理解表单，
/// 纯文本模型（DeepSeek 之类）只要配好下面这段就能「看见」图。
class AiSetupPage extends StatelessWidget {
  const AiSetupPage({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const FitText('AI 接入')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          const TutorialFirstRun(topic: TutorialService.aiSetup),
          FitText(
            '三步走：① 选服务与模型　② 填接口地址和 Key　③ 点「测试连接」。\n'
            '纯文本模型想让它看懂图，再把下面「图片理解」配上一个视觉模型即可。',
            style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.lg),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.smart_toy_outlined, color: cs.primary),
                    const SizedBox(width: AppSpacing.md),
                    const Expanded(
                      child: FitText('用哪个 AI',
                          style: TextStyle(fontSize: AppFontSize.subtitle)),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                FitText(
                  '对话模型的服务商、接口地址、密钥与具体模型名，多个服务商可以共存随时切换。',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: AppSpacing.md),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AiServiceSettingsPage(controller: controller),
                      ),
                    ),
                    child: const FitText('选择服务与模型'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.image_search_outlined, color: cs.primary),
                    const SizedBox(width: AppSpacing.md),
                    const Expanded(
                      child: FitText('图片理解（可选）',
                          style: TextStyle(fontSize: AppFontSize.subtitle)),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                FitText(
                  '配一个多模态模型当「眼睛」：你发的图先由它描述成文字，再交给聊天模型，'
                  '纯文本模型也能接住图里的东西。',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: AppSpacing.md),
                const VisionSettingsView(),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          FitText(
            '链路：你发图 → 视觉模型写一句描述 → 描述随消息发给聊天模型。\n'
            '聊天模型本身能看图（模型名带 vl / vision / gpt-4o / glm-4v）时，'
            '把「模型能看图就直接发图」打开，图片会原样发过去，省一次调用。',
            style: theme.textTheme.bodySmall?.copyWith(color: cs.outline),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: child,
      ),
    );
  }
}

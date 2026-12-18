import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:dna/theme/tokens.dart';
import 'package:dna/widgets/fit_text.dart';

import '../../services/chat_vision.dart';
import '../../services/vision_caption_service.dart';

/// 设置 → 图片理解（独立页）。
///
/// 表单本体是 [VisionSettingsView]，同一份表单也被「AI 接入」引导页内嵌，
/// 避免两处各写一遍字段。
class VisionSettingsPage extends StatelessWidget {
  const VisionSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const FitText('图片理解')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: cs.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: const VisionSettingsView(),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          FitText(
            '上面七个预设点一下就填好地址与模型，Key 要自己贴：\n'
            '· 智谱 glm-4v-flash 有免费额度，国内直连最省事\n'
            '· 通义 qwen-vl-plus、豆包 vision 走各家「OpenAI 兼容」端点\n'
            '· Gemini / OpenRouter 需要能连外网\n'
            '任何 OpenAI 兼容的多模态接口都能填「自定义」直接用。',
            style: theme.textTheme.bodySmall?.copyWith(color: cs.outline),
          ),
        ],
      ),
    );
  }
}

/// 图片理解表单本体：可在独立页里用，也可被「AI 接入」页内嵌。
class VisionSettingsView extends StatefulWidget {
  const VisionSettingsView({super.key});

  @override
  State<VisionSettingsView> createState() => _VisionSettingsViewState();
}

class _VisionSettingsViewState extends State<VisionSettingsView> {
  late final TextEditingController _baseCtrl;
  late final TextEditingController _keyCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _promptCtrl;
  late bool _enabled;
  bool _testing = false;
  String? _testResult;

  @override
  void initState() {
    super.initState();
    final VisionCaptionService v = VisionCaptionService.instance;
    _enabled = v.enabled;
    _baseCtrl = TextEditingController(text: v.baseUrl);
    _keyCtrl = TextEditingController(text: v.apiKey);
    _modelCtrl = TextEditingController(text: v.model);
    _promptCtrl = TextEditingController(text: v.prompt);
  }

  @override
  void dispose() {
    _baseCtrl.dispose();
    _keyCtrl.dispose();
    _modelCtrl.dispose();
    _promptCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await VisionCaptionService.instance.save(
      enabled: _enabled,
      baseUrl: _baseCtrl.text,
      apiKey: _keyCtrl.text,
      model: _modelCtrl.text,
      prompt: _promptCtrl.text,
    );
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: FitText('已保存')),
    );
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    await _save();
    // 用一张 1×1 的纯色图做连通性测试：能拿到正常响应就说明 key/地址/模型都对。
    final String? r = await VisionCaptionService.instance.describe(
      _probePng(),
      mime: 'image/png',
    );
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testResult = r == null
          ? '连接失败：请检查地址 / Key / 模型名（详见日志）'
          : '连接成功，模型回复：$r';
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: ChatVision.enabled,
          title: const FitText('模型能看图就直接发图'),
          subtitle: const FitText(
            '模型名带 vl / vision / gpt-4o / glm-4v 等字样时，图片直接交给聊天模型，'
            '跳过下面的「先描述」步骤；DeepSeek 这类纯文本模型会自动走描述。',
          ),
          onChanged: (bool v) async {
            await ChatVision.set(v);
            setState(() {});
          },
        ),
        const SizedBox(height: AppSpacing.md),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: _enabled,
          title: const FitText('启用图片理解'),
          subtitle: const FitText(
            '发图时先让视觉模型描述画面，再喂给聊天模型。'
            '不开启时角色只知道「你发了一张图」。',
          ),
          onChanged: (bool v) => setState(() => _enabled = v),
        ),
        const SizedBox(height: AppSpacing.md),
        FitText(
          '厂商预设',
          style:
              theme.textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final VisionProvider p in kVisionProviders)
              ChoiceChip(
                label: Text(p.label),
                visualDensity: VisualDensity.compact,
                selected: p.baseUrl.isNotEmpty &&
                    _baseCtrl.text.trim() == p.baseUrl &&
                    _modelCtrl.text.trim() == p.model,
                onSelected: (_) {
                  if (p.baseUrl.isEmpty) return;
                  setState(() {
                    _baseCtrl.text = p.baseUrl;
                    _modelCtrl.text = p.model;
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _baseCtrl,
          decoration: const InputDecoration(
            labelText: '接口地址',
            hintText: VisionCaptionService.defaultBaseUrl,
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _keyCtrl,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'API Key',
            hintText: '视觉模型厂商的 Key',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _modelCtrl,
          decoration: const InputDecoration(
            labelText: '模型',
            hintText: VisionCaptionService.defaultModel,
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _promptCtrl,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: '描述提示词',
            hintText: VisionCaptionService.defaultPrompt,
            helperText: '发给视觉模型的指令。想让它描述得更细，把字数上限写大一点。',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: <Widget>[
            FilledButton(
              onPressed: _save,
              child: const FitText('保存'),
            ),
            const SizedBox(width: AppSpacing.md),
            OutlinedButton(
              onPressed: _testing ? null : _test,
              child: FitText(_testing ? '测试中…' : '测试连接'),
            ),
          ],
        ),
        if (_testResult != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          FitText(
            _testResult!,
            style:
                theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ],
    );
  }

  /// 1×1 透明 PNG，仅用于连通性探测。
  Uint8List _probePng() => Uint8List.fromList(const <int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
        0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
        0x42, 0x60, 0x82,
      ]);
}

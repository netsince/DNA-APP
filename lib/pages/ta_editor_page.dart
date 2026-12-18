import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/ta.dart';
import '../state/app_controller.dart';
import '../widgets/app_editor_frame.dart';
import '../widgets/fit_text.dart';
import '../widgets/tutorial_sheet.dart';
import '../services/image_pick_capability.dart';
import '../utils/api_guard.dart';
import '../utils/dialogs.dart';
import '../models/service_results.dart';
import 'ta_editor/ta_editor_form.dart';

/// 角色卡编辑器**外壳**：顶栏、菜单、保存按钮、导航都在这里。
///
/// 表单本体在 [TaEditorForm]（只有字段与图片槽），通过 [TaFormController] 取值。
/// 存本地还是发社区、按钮叫什么、要不要校验，全归宿主决定 —— 表单不再自带行为。
class TaEditorPage extends StatefulWidget {
  const TaEditorPage({
    super.key,
    this.controller,
    this.ta,
    this.onSave,
    this.title,
    this.saveLabel = '保存',
  });

  /// 本地角色卡库。社区发布/编辑角色卡时**不传**（那边零状态依赖）。
  final AppController? controller;

  final TA? ta;

  /// 保存回调。给了它就用它，不再写本地库。
  final Future<void> Function(TA ta)? onSave;

  /// 顶栏标题；为空时按「创建TA / 编辑TA」自动判断。
  final String? title;

  /// 保存按钮文案：本体「保存」/ 社区「发布到社区」。
  final String saveLabel;

  @override
  State<TaEditorPage> createState() => _TaEditorPageState();
}

class _TaEditorPageState extends State<TaEditorPage> {
  final TaFormController _form = TaFormController();

  /// 保存 / 发布进行中：防止连点重复提交，也用来在失败后复位。
  bool _saving = false;

  /// AI 帮写进行中。
  bool _aiBusy = false;

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  /// 异常 → 给用户看的一句话。
  static String _errorText(Object e) {
    final String text = e.toString();
    return text.startsWith('Exception: ') ? text.substring(11) : text;
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final TA ta = _form.current();
    final Future<void> Function(TA)? onSave = widget.onSave;
    setState(() => _saving = true);
    try {
      if (onSave != null) {
        await onSave(ta);
      } else {
        await widget.controller!.upsertTa(ta);
      }
    } catch (e) {
      // 失败必须让用户看见原因，并且**不关闭**页面。
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: FitText(_errorText(e))),
      );
      return;
    }
    await _form.afterSave();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  static String _pick(Object? v, String fallback) {
    final String t = v?.toString().trim() ?? '';
    return t.isEmpty ? fallback : t;
  }

  /// AI 帮写角色卡：给一句设定，模型写出一张卡并回填表单（不自动保存）。
  Future<void> _aiWrite() async {
    final AppController? controller = widget.controller;
    if (controller == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: FitText('AI 帮写只在本地角色库里可用')),
      );
      return;
    }
    if (_aiBusy) {
      return;
    }
    if (!ensureApiReady(context: context, controller: controller)) {
      return;
    }
    final String? brief = await showTextInputDialog(
      context: context,
      title: 'AI 帮写角色卡',
      hintText: '一句话设定，比如：嘴硬心软的剑灵，五百年前被人封印',
      confirmText: '生成',
      minLines: 2,
      maxLines: 5,
    );
    if (!mounted || brief == null || brief.trim().isEmpty) {
      return;
    }
    setState(() => _aiBusy = true);
    try {
      final List<Map<String, String>> payload = <Map<String, String>>[
        <String, String>{
          'role': 'system',
          'content': '你是角色卡设计器。根据用户的一句话设定写一张角色卡。'
              '只输出一个 JSON 对象，不要 markdown 代码块，不要解释：'
              '{"name":"名字","gender":"女|男|无性","persona":"人设，200-400字：身份、经历、性格、说话方式、禁忌与软肋","intro":"一句话简介","opening":"开场白，第一人称台词，可带括号动作","tags":["标签1","标签2","标签3"],"authorNote":"作者注，50字内：提醒模型怎么演这个角色"}',
        },
        <String, String>{'role': 'user', 'content': brief.trim()},
      ];
      final ChatCompletionResult result =
          await controller.llmProvider.createChatCompletion(
        controller.buildLlmRequest(messages: payload),
      );
      if (!mounted) {
        return;
      }
      if (!result.success || result.content == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: FitText('生成失败：${result.errorMessage ?? '未知错误'}')),
        );
        return;
      }
      String raw = result.content!.trim();
      final int s = raw.indexOf('{');
      final int e = raw.lastIndexOf('}');
      if (s >= 0 && e > s) {
        raw = raw.substring(s, e + 1);
      }
      final Map<String, dynamic> m =
          (jsonDecode(raw) as Map).cast<String, dynamic>();
      final TA base = _form.current();
      final List<String> tags = m['tags'] is List
          ? (m['tags'] as List)
              .map((Object? t) => '$t'.trim())
              .where((String t) => t.isNotEmpty)
              .toList()
          : base.tags;
      _form.fillFromAi(base.copyWith(
        name: _pick(m['name'], base.name),
        gender: _pick(m['gender'], base.gender),
        persona: _pick(m['persona'], base.persona),
        intro: _pick(m['intro'], base.intro),
        opening: _pick(m['opening'], base.opening),
        tags: tags,
        authorNote: _pick(m['authorNote'], base.authorNote ?? ''),
        authorNoteInterval:
            base.authorNoteInterval == 0 ? 2 : base.authorNoteInterval,
      ));
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: FitText('解析失败：$e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _aiBusy = false);
      }
    }
  }

  /// 返回时若还有未保存修改，先确认；没有修改就直接走。
  Future<void> _handlePop(bool didPop, Object? result) async {
    if (didPop) return;
    if (!mounted) return;
    if (!_form.isDirty) {
      Navigator.of(context).pop(result);
      return;
    }
    final bool? discard = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const FitText('放弃修改？'),
        content: const FitText('还有未保存的修改，返回会丢失。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const FitText('继续编辑'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const FitText('放弃'),
          ),
        ],
      ),
    );
    if (!mounted || discard != true) return;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePop,
      child: Scaffold(
      appBar: AppBar(
        title: FitText(
          widget.title ?? (widget.ta == null ? '创建TA' : '编辑TA'),
        ),
        actions: <Widget>[
          PopupMenuButton<String>(
            onSelected: (String value) {
              switch (value) {
                case 'export':
                  _form.exportViaDialog();
                  break;
                case 'import':
                  _form.importViaDialog();
                  break;
                case 'ai':
                  _aiWrite();
                  break;
              }
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'ai',
                child: Row(
                  children: <Widget>[
                    Icon(Icons.auto_awesome_outlined),
                    SizedBox(width: 8),
                    FitText('AI 帮写'),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'export',
                child: Row(
                  children: <Widget>[
                    Icon(Icons.upload_outlined),
                    SizedBox(width: 8),
                    FitText('导出角色'),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'import',
                child: Row(
                  children: <Widget>[
                    Icon(Icons.download_outlined),
                    SizedBox(width: 8),
                    FitText('导入角色'),
                  ],
                ),
              ),
            ],
          ),
          IconButton(
            onPressed: _save,
            icon: const Icon(Icons.save_outlined),
            tooltip: widget.saveLabel,
          ),
        ],
      ),
      body: Stack(
        children: <Widget>[
          TaEditorForm(
            ta: widget.ta,
            formController: _form,
            imagePicker: const DefaultImagePickCapability(),
            bgmSizeLimitUnlocked:
                widget.controller?.settings.bgmSizeLimitUnlocked ?? false,
          ),
          const TutorialFirstRun(topic: TutorialService.taEdit),
        ],
      ),
      floatingActionButton: AppEditorFab(
        onPressed: _save,
        icon: const Icon(Icons.save_outlined),
        label: FitText(widget.saveLabel),
      ),
      ),
    );
  }
}

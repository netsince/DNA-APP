import 'package:material_ui/material_ui.dart';

import 'settings_anchor.dart';

import 'package:dna/theme/tokens.dart';
import 'package:dna/widgets/app_content_frame.dart';

import '../../models/prompt_strategy.dart';
import '../../models/strategy_conflicts.dart';
import '../../pages/chat/chat_system_prompt.dart';
import '../../state/app_controller.dart';
import '../../widgets/strategy_rows.dart';

import 'package:dna/widgets/fit_text.dart';

/// 设置 → 提示词策略 → 高级。
///
/// 三层结构：预设方案 → 主轴 → 细项。
/// 这里的每一项都是**可选的**：不选就不写进提示词，行为与升级前一致。
/// 角色卡与世界卡可以各自覆盖其中与自己相关的那部分。
class PromptStrategyAdvancedPage extends StatefulWidget {
  const PromptStrategyAdvancedPage({
    super.key,
    required this.controller,
    this.focusItemId,
  });
  final String? focusItemId;

  final AppController controller;

  @override
  State<PromptStrategyAdvancedPage> createState() =>
      _PromptStrategyAdvancedPageState();
}

class _PromptStrategyAdvancedPageState
    extends State<PromptStrategyAdvancedPage> {
  late PromptStrategy _strategy;

  final TextEditingController _goalCtrl = TextEditingController();
  final TextEditingController _revealMaxCtrl = TextEditingController();
  final TextEditingController _npcMaxCtrl = TextEditingController();
  final TextEditingController _ambientTimeCtrl = TextEditingController();
  final TextEditingController _ambientWeatherCtrl = TextEditingController();
  final TextEditingController _motifCtrl = TextEditingController();
  final TextEditingController _motifEveryCtrl = TextEditingController();
  final TextEditingController _catchCtrl = TextEditingController();
  final TextEditingController _anchorCtrl = TextEditingController();
  final TextEditingController _voiceCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _strategy = widget.controller.settings.promptStrategy;
    final StrategyDetails d = _strategy.details;
    _goalCtrl.text = d.structureGoal ?? '';
    _revealMaxCtrl.text = d.revealMaxPerTurn?.toString() ?? '';
    _npcMaxCtrl.text = d.npcMax?.toString() ?? '';
    _ambientTimeCtrl.text = d.ambientTime ?? '';
    _ambientWeatherCtrl.text = d.ambientWeather ?? '';
    _motifCtrl.text = d.motifName ?? '';
    _motifEveryCtrl.text = d.motifEveryN?.toString() ?? '';
    _catchCtrl.text = (d.catchphrases ?? const <String>[]).join('，');
    _anchorCtrl.text = (d.anchorTraits ?? const <String>[]).join('，');
    _voiceCtrl.text = d.anchorVoiceSample ?? '';
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _goalCtrl,
      _revealMaxCtrl,
      _npcMaxCtrl,
      _ambientTimeCtrl,
      _ambientWeatherCtrl,
      _motifCtrl,
      _motifEveryCtrl,
      _catchCtrl,
      _anchorCtrl,
      _voiceCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  StrategyDetails get _d => _strategy.details;

  void _updateDetails(StrategyDetails next) {
    setState(() => _strategy = _strategy.copyWith(details: next));
    widget.controller.savePromptStrategy(_strategy);
  }

  void _applyPreset(StrategyPreset? preset) {
    setState(() {
      _strategy = preset == null
          ? _strategy.copyWith(details: const StrategyDetails())
          : applyPreset(_strategy, preset);
    });
    _syncFields();
    widget.controller.savePromptStrategy(_strategy);
  }

  /// 预设或清除之后，把文本框内容同步回当前状态。
  void _syncFields() {
    final StrategyDetails d = _strategy.details;
    _goalCtrl.text = d.structureGoal ?? '';
    _revealMaxCtrl.text = d.revealMaxPerTurn?.toString() ?? '';
    _npcMaxCtrl.text = d.npcMax?.toString() ?? '';
    _ambientTimeCtrl.text = d.ambientTime ?? '';
    _ambientWeatherCtrl.text = d.ambientWeather ?? '';
    _motifCtrl.text = d.motifName ?? '';
    _motifEveryCtrl.text = d.motifEveryN?.toString() ?? '';
    _catchCtrl.text = (d.catchphrases ?? const <String>[]).join('，');
    _anchorCtrl.text = (d.anchorTraits ?? const <String>[]).join('，');
    _voiceCtrl.text = d.anchorVoiceSample ?? '';
  }

  List<String> _split(String raw) {
    return raw
        .split(RegExp(r'[,，、\s]+'))
        .map((String e) => e.trim())
        .where((String e) => e.isNotEmpty)
        .toSet()
        .toList();
  }

  int? _parseInt(String raw) {
    final String t = raw.trim();
    return t.isEmpty ? null : int.tryParse(t);
  }

  String? _parseText(String raw) {
    final String t = raw.trim();
    return t.isEmpty ? null : t;
  }

  /// 提示词预览。
  ///
  /// 一段**长文本只读预览**：按审计 3.2 从 dialog 换成大号 sheet（占屏 85%）。
  /// dialog 装长文的毛病是内容一多就自己变成滚动区、还挤在屏幕中间一块小方框里；
  /// sheet 既保留了上下文，又能真正读完整段提示词。
  /// 正文仍限宽 560，避免宽窗口下行长拉到不可读。
  void _showPreview() {
    final String text = ChatSystemPrompt.previewStrategy(_strategy);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        return FractionallySizedBox(
          heightFactor: 0.85,
          child: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.xl,
                    AppSpacing.md,
                  ),
                  child: FitText('提示词预览', style: theme.textTheme.titleLarge),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      0,
                      AppSpacing.xl,
                      AppSpacing.lg,
                    ),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: SelectableText(
                          text,
                          // 字号与行高一律走主题令牌（font_scale 结构约束）。
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.md,
                    AppSpacing.xl,
                    AppSpacing.xl,
                  ),
                  child: Row(
                    children: <Widget>[
                      const Spacer(),
                      FilledButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        child: const FitText('关闭'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<String> conflicts = strategyConflicts(_strategy);

    return Scaffold(
      appBar: AppBar(
        title: const FitText('叙事细节'),
        actions: <Widget>[
          IconButton(
            tooltip: '提示词预览',
            icon: const Icon(Icons.description_outlined),
            onPressed: _showPreview,
          ),
        ],
      ),
      body: AppContentFrame(
        maxWidth: AppSize.pageMaxWidth,
        child: settingsList(
          target: widget.focusItemId,
          padding: AppInsets.page,
          children: <Widget>[
            if (conflicts.isNotEmpty) ...<Widget>[
              _ConflictCard(conflicts: conflicts),
              AppSpacing.hLg,
            ],
            anchorSetting(
              widget.focusItemId,
              'preset',
              _Section(
                icon: Icons.auto_awesome_outlined,
                title: '预设方案',
                description: '仅修改叙事细节，不影响回复长度和内容尺度',
                children: <Widget>[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      ChoiceChip(
                        label: const FitText('清除'),
                        selected: _d.isEmpty,
                        onSelected: (bool v) {
                          if (v) _applyPreset(null);
                        },
                      ),
                      for (final StrategyPreset preset in StrategyPreset.values)
                        ChoiceChip(
                          label: FitText(preset.label),
                          selected: false,
                          onSelected: (bool v) {
                            if (v) _applyPreset(preset);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            anchorSetting(
              widget.focusItemId,
              'pov',
              _FoldSection(
                initiallyExpanded: widget.focusItemId == 'pov',
                icon: Icons.visibility_outlined,
                title: '视角与人称',
                description: '叙述者与叙事人称',
                children: <Widget>[
                  StrategyEnumRow<Pov>(
                    bottomSpacing: 0,
                    values: Pov.values,
                    selected: _d.pov,
                    labelOf: (Pov v) => v.label,
                    onChanged: (Pov? v) => _updateDetails(_d.copyWith(pov: v)),
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            anchorSetting(
              widget.focusItemId,
              'structure',
              _FoldSection(
                initiallyExpanded: widget.focusItemId == 'structure',
                icon: Icons.menu_book_outlined,
                title: '叙事结构',
                description: '情节结构与本段目标',
                children: <Widget>[
                  StrategyEnumRow<NarrativeStructure>(
                    bottomSpacing: 0,
                    values: NarrativeStructure.values,
                    selected: _d.narrativeStructure,
                    labelOf: (NarrativeStructure v) => v.label,
                    onChanged: (NarrativeStructure? v) =>
                        _updateDetails(_d.copyWith(narrativeStructure: v)),
                  ),
                  AppSpacing.hSm,
                  StrategyTextFieldRow(
                    bottomSpacing: 0,
                    controller: _goalCtrl,
                    label: '本段目标（可选）',
                    hint: '如：让两人第一次正面交锋',
                    onSubmitted: (String v) => _updateDetails(
                      _d.copyWith(structureGoal: _parseText(v)),
                    ),
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            anchorSetting(
              widget.focusItemId,
              'pacing',
              _FoldSection(
                initiallyExpanded: widget.focusItemId == 'pacing',
                icon: Icons.timeline_outlined,
                title: '节奏与张力',
                description: '情节推进速度与张力变化',
                children: <Widget>[
                  StrategyEnumRow<Pacing>(
                    bottomSpacing: 0,
                    values: Pacing.values,
                    selected: _d.pacing,
                    labelOf: (Pacing v) => v.label,
                    onChanged: (Pacing? v) =>
                        _updateDetails(_d.copyWith(pacing: v)),
                  ),
                  AppSpacing.hSm,
                  StrategyEnumRow<TensionCurve>(
                    bottomSpacing: 0,
                    values: TensionCurve.values,
                    selected: _d.tensionCurve,
                    labelOf: (TensionCurve v) => v.label,
                    onChanged: (TensionCurve? v) =>
                        _updateDetails(_d.copyWith(tensionCurve: v)),
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            anchorSetting(
              widget.focusItemId,
              'reveal',
              _FoldSection(
                initiallyExpanded: widget.focusItemId == 'reveal',
                icon: Icons.unfold_more_outlined,
                title: '信息揭示',
                description: '揭示时机与每轮信息量',
                children: <Widget>[
                  StrategyEnumRow<Reveal>(
                    bottomSpacing: 0,
                    values: Reveal.values,
                    selected: _d.reveal,
                    labelOf: (Reveal v) => v.label,
                    onChanged: (Reveal? v) =>
                        _updateDetails(_d.copyWith(reveal: v)),
                  ),
                  AppSpacing.hSm,
                  StrategyTextFieldRow(
                    bottomSpacing: 0,
                    controller: _revealMaxCtrl,
                    label: '每轮揭示条数上限（留空不限）',
                    numeric: true,
                    onSubmitted: (String v) => _updateDetails(
                      _d.copyWith(revealMaxPerTurn: _parseInt(v)),
                    ),
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            anchorSetting(
              widget.focusItemId,
              'conflict',
              _FoldSection(
                initiallyExpanded: widget.focusItemId == 'conflict',
                icon: Icons.flash_on_outlined,
                title: '冲突来源',
                description: '主要冲突与次要冲突',
                children: <Widget>[
                  StrategyEnumRow<ConflictSource>(
                    bottomSpacing: 0,
                    values: ConflictSource.values,
                    selected: _d.conflictPrimary,
                    labelOf: (ConflictSource v) => v.label,
                    onChanged: (ConflictSource? v) =>
                        _updateDetails(_d.copyWith(conflictPrimary: v)),
                  ),
                  AppSpacing.hSm,
                  StrategyEnumRow<ConflictSource>(
                    bottomSpacing: 0,
                    values: ConflictSource.values,
                    selected: _d.conflictSecondary,
                    labelOf: (ConflictSource v) => '次要：${v.label}',
                    onChanged: (ConflictSource? v) =>
                        _updateDetails(_d.copyWith(conflictSecondary: v)),
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            anchorSetting(
              widget.focusItemId,
              'ending',
              _FoldSection(
                initiallyExpanded: widget.focusItemId == 'ending',
                icon: Icons.flag_outlined,
                title: '结局收束',
                description: '结尾方式与悬念',
                children: <Widget>[
                  StrategyEnumRow<EndingStyle>(
                    bottomSpacing: 0,
                    values: EndingStyle.values,
                    selected: _d.endingStyle,
                    labelOf: (EndingStyle v) => v.label,
                    onChanged: (EndingStyle? v) =>
                        _updateDetails(_d.copyWith(endingStyle: v)),
                  ),
                  StrategyTriSwitchRow(
                    bottomSpacing: 0,
                    title: '结尾保留悬念',
                    value: _d.closureHook,
                    onChanged: (bool? v) =>
                        _updateDetails(_d.copyWith(closureHook: v)),
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            anchorSetting(
              widget.focusItemId,
              'ambient',
              _FoldSection(
                initiallyExpanded: widget.focusItemId == 'ambient',
                icon: Icons.landscape_outlined,
                title: '环境设定',
                description: '时间、天气与环境描写',
                children: <Widget>[
                  StrategyTriSwitchRow(
                    bottomSpacing: 0,
                    title: '主动描写环境',
                    value: _d.ambientEnabled,
                    onChanged: (bool? v) =>
                        _updateDetails(_d.copyWith(ambientEnabled: v)),
                  ),
                  AppSpacing.hXs,
                  StrategyTextFieldRow(
                    bottomSpacing: 0,
                    controller: _ambientTimeCtrl,
                    label: '时间（可选）',
                    hint: '如：深夜、黄昏',
                    onSubmitted: (String v) =>
                        _updateDetails(_d.copyWith(ambientTime: _parseText(v))),
                  ),
                  AppSpacing.hXs,
                  StrategyTextFieldRow(
                    bottomSpacing: 0,
                    controller: _ambientWeatherCtrl,
                    label: '天气（可选）',
                    hint: '如：细雨、闷热',
                    onSubmitted: (String v) => _updateDetails(
                      _d.copyWith(ambientWeather: _parseText(v)),
                    ),
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            anchorSetting(
              widget.focusItemId,
              'npc',
              _FoldSection(
                initiallyExpanded: widget.focusItemId == 'npc',
                icon: Icons.groups_outlined,
                title: '配角与调度',
                description: '配角数量与 AI 代演',
                children: <Widget>[
                  StrategyTextFieldRow(
                    bottomSpacing: 0,
                    controller: _npcMaxCtrl,
                    label: '同场配角上限（留空不限）',
                    numeric: true,
                    onSubmitted: (String v) =>
                        _updateDetails(_d.copyWith(npcMax: _parseInt(v))),
                  ),
                  StrategyTriSwitchRow(
                    bottomSpacing: 0,
                    title: '允许 AI 代演配角',
                    value: _d.aiPlaysNpc,
                    onChanged: (bool? v) =>
                        _updateDetails(_d.copyWith(aiPlaysNpc: v)),
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            anchorSetting(
              widget.focusItemId,
              'writing',
              _FoldSection(
                initiallyExpanded: widget.focusItemId == 'writing',
                icon: Icons.text_fields_outlined,
                title: '文风与句式',
                description: '句长、比喻、幽默度与对白占比',
                children: <Widget>[
                  StrategyLevelRow(
                    title: '句长（1 短 → 5 长）',
                    selected: _d.sentenceLength,
                    onChanged: (int? v) =>
                        _updateDetails(_d.copyWith(sentenceLength: v)),
                  ),
                  StrategyLevelRow(
                    title: '每段比喻数',
                    selected: _d.metaphorPerParagraph,
                    onChanged: (int? v) =>
                        _updateDetails(_d.copyWith(metaphorPerParagraph: v)),
                  ),
                  StrategyLevelRow(
                    title: '幽默度',
                    selected: _d.humorLevel,
                    onChanged: (int? v) =>
                        _updateDetails(_d.copyWith(humorLevel: v)),
                  ),
                  StrategyLevelRow(
                    title: '对白占比（每档 +20%）',
                    selected: _d.dialogueRatio == null
                        ? null
                        : (_d.dialogueRatio! / 20).round(),
                    onChanged: (int? v) => _updateDetails(
                      _d.copyWith(dialogueRatio: v == null ? null : v * 20),
                    ),
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            anchorSetting(
              widget.focusItemId,
              'voice',
              _FoldSection(
                initiallyExpanded: widget.focusItemId == 'voice',
                icon: Icons.record_voice_over_outlined,
                title: '角色口吻',
                description: '称呼、口头禅与角色特质',
                children: <Widget>[
                  StrategyEnumRow<EmotionTone>(
                    bottomSpacing: 0,
                    values: EmotionTone.values,
                    selected: _d.emotionTone,
                    labelOf: (EmotionTone v) => v.label,
                    onChanged: (EmotionTone? v) =>
                        _updateDetails(_d.copyWith(emotionTone: v)),
                  ),
                  StrategyLevelRow(
                    title: '情绪强度',
                    selected: _d.emotionIntensity,
                    onChanged: (int? v) =>
                        _updateDetails(_d.copyWith(emotionIntensity: v)),
                  ),
                  StrategyEnumRow<AddressMode>(
                    bottomSpacing: 0,
                    values: AddressMode.values,
                    selected: _d.addressMode,
                    labelOf: (AddressMode v) => v.label,
                    onChanged: (AddressMode? v) =>
                        _updateDetails(_d.copyWith(addressMode: v)),
                  ),
                  AppSpacing.hXs,
                  StrategyTextFieldRow(
                    bottomSpacing: 0,
                    controller: _voiceCtrl,
                    label: '口吻样本（可选）',
                    hint: '输入角色的典型台词',
                    maxLines: 3,
                    onSubmitted: (String v) => _updateDetails(
                      _d.copyWith(anchorVoiceSample: _parseText(v)),
                    ),
                  ),
                  AppSpacing.hXs,
                  StrategyTextFieldRow(
                    bottomSpacing: 0,
                    controller: _catchCtrl,
                    label: '口头禅（逗号分隔）',
                    onSubmitted: (String v) => _updateDetails(
                      _d.copyWith(
                        catchphrases: _split(v).isEmpty ? null : _split(v),
                      ),
                    ),
                  ),
                  AppSpacing.hXs,
                  StrategyTextFieldRow(
                    bottomSpacing: 0,
                    controller: _anchorCtrl,
                    label: '固定特质（逗号分隔）',
                    onSubmitted: (String v) => _updateDetails(
                      _d.copyWith(
                        anchorTraits: _split(v).isEmpty ? null : _split(v),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            anchorSetting(
              widget.focusItemId,
              'motif',
              _FoldSection(
                initiallyExpanded: widget.focusItemId == 'motif',
                icon: Icons.spa_outlined,
                title: '意象母题',
                description: '重复意象与出现频率',
                children: <Widget>[
                  StrategyTextFieldRow(
                    bottomSpacing: 0,
                    controller: _motifCtrl,
                    label: '母题（可选）',
                    hint: '如：雨、钟表、旧照片',
                    onSubmitted: (String v) =>
                        _updateDetails(_d.copyWith(motifName: _parseText(v))),
                  ),
                  AppSpacing.hXs,
                  StrategyTextFieldRow(
                    bottomSpacing: 0,
                    controller: _motifEveryCtrl,
                    label: '出现间隔（段，留空不限）',
                    numeric: true,
                    onSubmitted: (String v) =>
                        _updateDetails(_d.copyWith(motifEveryN: _parseInt(v))),
                  ),
                ],
              ),
            ),
            AppSpacing.hLg,
            FilledButton.tonalIcon(
              onPressed: _showPreview,
              icon: const Icon(Icons.description_outlined, size: 18),
              label: const FitText('预览最终提示词'),
            ),
            AppSpacing.hLg,
          ],
        ),
      ),
    );
  }
}

/// 一块设置卡片：图标 + 标题 + 说明 + 内容。
class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.description,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme ts = theme.textTheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: cs.outlineVariant.withValues(alpha: AppAlpha.half),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, color: cs.primary, size: 20),
                const SizedBox(width: 8),
                FitText(
                  title,
                  style: ts.titleMedium?.copyWith(fontWeight: AppWeight.medium),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FitText(
              description,
              style: ts.bodySmall?.copyWith(color: cs.outline),
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// 冲突提示：只提示、不阻止。
class _ConflictCard extends StatelessWidget {
  const _ConflictCard({required this.conflicts});

  final List<String> conflicts;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme ts = theme.textTheme;
    return Card(
      elevation: 0,
      color: cs.errorContainer.withValues(alpha: AppAlpha.a35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: cs.error.withValues(alpha: AppAlpha.a35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.report_outlined, color: cs.error, size: 20),
                const SizedBox(width: 8),
                FitText(
                  '冲突提示',
                  style: ts.titleSmall?.copyWith(
                    fontWeight: AppWeight.medium,
                    color: cs.error,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final String line in conflicts)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: FitText('· $line', style: ts.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}

/// 折叠的分区：默认收起，展开才看到细项。
class _FoldSection extends StatelessWidget {
  final bool initiallyExpanded;
  const _FoldSection({
    required this.initiallyExpanded,
    required this.icon,
    required this.title,
    required this.description,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme ts = theme.textTheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: cs.outlineVariant.withValues(alpha: AppAlpha.half),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        leading: Icon(icon, color: cs.primary, size: 20),
        title: FitText(
          title,
          style: ts.titleMedium?.copyWith(fontWeight: AppWeight.medium),
        ),
        subtitle: FitText(
          description,
          style: ts.bodySmall?.copyWith(color: cs.outline),
        ),
        shape: const Border(),
        collapsedShape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

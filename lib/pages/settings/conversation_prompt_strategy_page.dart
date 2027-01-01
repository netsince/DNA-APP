import 'package:material_ui/material_ui.dart';

import 'package:dna/theme/tokens.dart';

import '../../models/prompt_strategy.dart';
import '../../state/app_controller.dart';
import 'prompt_strategy_advanced_page.dart';
import 'conversation_send_spec.dart';
import 'spec/settings_spec.dart';
import 'settings_anchor.dart';
import 'sampler_settings_page.dart';

import 'package:dna/widgets/app_content_frame.dart';
import 'package:dna/widgets/app_surface.dart';
import 'package:dna/widgets/fit_text.dart';

/// 对话与策略 → 说话风格（原「提示词策略」）。
///
/// 控制回复的推进方式、沉浸程度、字数范围、内容尺度与用词限制。
///
/// ## 信息设计（2026-11 评审）
///
/// * 段名与选项说人话：「剧情推进策略」→「推进」，「强制推进」→「主动推进」；
/// * 每段原来垫一整块灰底说明方块（3–4 行），改成一行 hint —— 页面从 1.9 屏
///   收到 0.9 屏左右；
/// * 内容尺度四组滑杆默认收起成一行（收起态显示当前档位），点开才编辑；
/// * 字数四档文案与 `chat_system_prompt.dart` 实际下发的规则对齐
///   （strict = 80–120 字，unlimited = 不限长度，原标签写的 50–150 / 250–500
///   与实际不符）；
/// * 顶部给一行「当前」组合，进页不用逐段找。
class PromptStrategyPage extends StatefulWidget {
  const PromptStrategyPage({
    super.key,
    required this.controller,
    this.focusItemId,
  });
  final String? focusItemId;
  final AppController controller;

  @override
  State<PromptStrategyPage> createState() => _PromptStrategyPageState();
}

class _PromptStrategyPageState extends State<PromptStrategyPage> {
  late PromptStrategy _strategy;
  late final TextEditingController _customMinCtrl;
  late final TextEditingController _customMaxCtrl;
  late final TextEditingController _bannedCtrl;

  /// 内容尺度 / 用词限制两段的展开状态。
  bool _scaleOpen = false;
  bool _bannedOpen = false;

  @override
  void initState() {
    super.initState();
    _scaleOpen = widget.focusItemId == 'scale';
    _bannedOpen = widget.focusItemId == 'words';
    _strategy = widget.controller.settings.promptStrategy;
    widget.controller.settingsChanges.addListener(_syncStrategy);
    _customMinCtrl = TextEditingController(
      text: _strategy.customMinChars?.toString() ?? '',
    );
    _customMaxCtrl = TextEditingController(
      text: _strategy.customMaxChars?.toString() ?? '',
    );
    _bannedCtrl = TextEditingController(text: _strategy.bannedWords.join('，'));
  }

  // 同一页的格式控件和叙事子页也会更新策略，不能用旧快照覆盖它们。
  void _syncStrategy() {
    final next = widget.controller.settings.promptStrategy;
    if (mounted && !identical(next, _strategy)) {
      setState(() => _strategy = next);
    }
  }

  @override
  void dispose() {
    widget.controller.settingsChanges.removeListener(_syncStrategy);
    _customMinCtrl.dispose();
    _customMaxCtrl.dispose();
    _bannedCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveStrategy() =>
      widget.controller.savePromptStrategy(_strategy);

  Future<void> _saveCustomRange() async {
    final int? min = int.tryParse(_customMinCtrl.text.trim());
    final int? max = int.tryParse(_customMaxCtrl.text.trim());
    setState(() {
      _strategy = _strategy.copyWith(customMinChars: min, customMaxChars: max);
    });
    await _saveStrategy();
  }

  /// 禁词支持用中英文逗号、顿号、空格或换行分隔，重复项自动去重。
  Future<void> _saveBannedWords() async {
    final List<String> words = _bannedCtrl.text
        .split(RegExp(r'[,，、\s]+'))
        .map((String e) => e.trim())
        .where((String e) => e.isNotEmpty)
        .toSet()
        .toList();
    setState(() {
      _strategy = _strategy.copyWith(bannedWords: words);
    });
    await _saveStrategy();
  }

  String get _advanceLabel =>
      _strategy.advance == AdvanceStrategy.forced ? '主动推进' : '延续当前情节';

  String get _immersionLabel =>
      _strategy.immersion == ImmersionStrategy.restrained ? '克制' : '细腻';

  String get _lengthShort {
    switch (_strategy.length) {
      case LengthStrategy.strict:
        return '短';
      case LengthStrategy.medium:
        return '中';
      case LengthStrategy.unlimited:
        return '长';
      case LengthStrategy.custom:
        return '自定义';
    }
  }

  /// 内容尺度里被调过的那几项（默认「不限」不列）。
  String get _scaleSummary {
    final List<String> parts = <String>[];
    void add(String name, IntensityLevel v) {
      if (v != IntensityLevel.unrestricted) parts.add('$name ${v.label}');
    }

    add('冲突', _strategy.conflictIntensity);
    add('暴力', _strategy.violenceIntensity);
    add('恐怖', _strategy.horrorIntensity);
    add('亲密', _strategy.intimacyIntensity);
    return parts.isEmpty ? '全部不限' : parts.join('、');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme ts = theme.textTheme;

    final format = conversationSendEntry.sections
        .singleWhere((s) => s.id == 'conversationSend.format')
        .items
        .cast<SettingAction>();
    return Scaffold(
      appBar: AppBar(title: const FitText('AI 回复')),
      body: AppContentFrame(
        maxWidth: AppSize.pageMaxWidth,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.xs,
                  bottom: AppSpacing.md,
                ),
                child: Text(
                  '全局偏好：$_advanceLabel · $_immersionLabel · $_lengthShort',
                  style: ts.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),

              anchorSetting(
                widget.focusItemId,
                'length',
                _SectionTitle(
                  '回复字数',
                  Icons.text_fields_outlined,
                  cs: cs,
                  ts: ts,
                ),
              ),
              AppSurfaceList(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: <Widget>[
                            _lengthChip('短 80–120', LengthStrategy.strict),
                            _lengthChip('中 150–250', LengthStrategy.medium),
                            _lengthChip('长（不限）', LengthStrategy.unlimited),
                            _lengthChip('自定义', LengthStrategy.custom),
                          ],
                        ),
                        AppSpacing.hSm,
                        Text(
                          '仅设定目标字数，实际长度可能不同',
                          style: ts.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        if (_strategy.length ==
                            LengthStrategy.custom) ...<Widget>[
                          AppSpacing.hMd,
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: TextField(
                                  controller: _customMinCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: '最少字数',
                                    isDense: true,
                                  ),
                                  onSubmitted: (_) => _saveCustomRange(),
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                ),
                                child: Text('至'),
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _customMaxCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: '最多字数',
                                    isDense: true,
                                  ),
                                  onSubmitted: (_) => _saveCustomRange(),
                                ),
                              ),
                              TextButton(
                                onPressed: _saveCustomRange,
                                child: const Text('应用'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              AppSpacing.hLg,

              anchorSetting(
                widget.focusItemId,
                'paragraphs',
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                  child: format
                      .singleWhere(
                        (item) =>
                            item.id == 'conversationSend.formatMaxParagraphs',
                      )
                      .builder(context, widget.controller),
                ),
              ),
              AppSpacing.hLg,

              anchorSetting(
                widget.focusItemId,
                'advance',
                _SectionTitle('剧情推进', Icons.trending_up, cs: cs, ts: ts),
              ),
              AppSurfaceList(
                children: <Widget>[
                  _ChoiceBlock(
                    cs: cs,
                    ts: ts,
                    options: const <String>['主动推进', '延续当前情节'],
                    selected: _strategy.advance == AdvanceStrategy.forced
                        ? 0
                        : 1,
                    onSelect: (int i) {
                      setState(() {
                        _strategy = _strategy.copyWith(
                          advance: i == 0
                              ? AdvanceStrategy.forced
                              : AdvanceStrategy.free,
                        );
                      });
                      _saveStrategy();
                    },
                    hint: '主动推进时，每轮引入新事件',
                  ),
                ],
              ),
              AppSpacing.hLg,

              anchorSetting(
                widget.focusItemId,
                'style',
                _SectionTitle(
                  '描写详略',
                  Icons.theater_comedy_outlined,
                  cs: cs,
                  ts: ts,
                ),
              ),
              AppSurfaceList(
                children: <Widget>[
                  _ChoiceBlock(
                    cs: cs,
                    ts: ts,
                    options: const <String>['克制', '细腻'],
                    selected:
                        _strategy.immersion == ImmersionStrategy.restrained
                        ? 0
                        : 1,
                    onSelect: (int i) {
                      setState(() {
                        _strategy = _strategy.copyWith(
                          immersion: i == 0
                              ? ImmersionStrategy.restrained
                              : ImmersionStrategy.strong,
                        );
                      });
                      _saveStrategy();
                    },
                    hint: '细腻模式增加动作、心理和场景描写',
                  ),
                ],
              ),
              AppSpacing.hLg,

              // 是**用户的接受度**，跨角色生效，所以放在全局设置而不是角色卡。
              anchorSetting(
                widget.focusItemId,
                'scale',
                _SectionTitle('内容尺度', Icons.shield_outlined, cs: cs, ts: ts),
              ),
              AppSurfaceList(
                children: <Widget>[
                  _ExpandableTile(
                    cs: cs,
                    ts: ts,
                    title: '冲突、暴力、恐怖、亲密',
                    value: _scaleSummary,
                    expanded: _scaleOpen,
                    onTap: () => setState(() => _scaleOpen = !_scaleOpen),
                    child: Column(
                      children: <Widget>[
                        _intensityRow(
                          '冲突与对抗',
                          '角色间的冲突强度',
                          _strategy.conflictIntensity,
                          (IntensityLevel v) {
                            setState(
                              () => _strategy = _strategy.copyWith(
                                conflictIntensity: v,
                              ),
                            );
                            _saveStrategy();
                          },
                        ),
                        _intensityRow(
                          '暴力描写',
                          '打斗与受伤场景的写实程度',
                          _strategy.violenceIntensity,
                          (IntensityLevel v) {
                            setState(
                              () => _strategy = _strategy.copyWith(
                                violenceIntensity: v,
                              ),
                            );
                            _saveStrategy();
                          },
                        ),
                        _intensityRow(
                          '恐怖与惊悚',
                          '惊悚氛围的强度',
                          _strategy.horrorIntensity,
                          (IntensityLevel v) {
                            setState(
                              () => _strategy = _strategy.copyWith(
                                horrorIntensity: v,
                              ),
                            );
                            _saveStrategy();
                          },
                        ),
                        _intensityRow(
                          '亲密描写',
                          '亲密互动的细节程度',
                          _strategy.intimacyIntensity,
                          (IntensityLevel v) {
                            setState(
                              () => _strategy = _strategy.copyWith(
                                intimacyIntensity: v,
                              ),
                            );
                            _saveStrategy();
                          },
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            0,
                            AppSpacing.lg,
                            AppSpacing.md,
                          ),
                          child: Text(
                            '仅影响生成偏好，不过滤已生成的内容',
                            style: ts.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              AppSpacing.hLg,

              anchorSetting(
                widget.focusItemId,
                'words',
                _SectionTitle('用词限制', Icons.block_outlined, cs: cs, ts: ts),
              ),
              AppSurfaceList(
                children: <Widget>[
                  _ExpandableTile(
                    cs: cs,
                    ts: ts,
                    title: '禁用词',
                    value: _strategy.bannedWords.isEmpty
                        ? '未设置'
                        : '${_strategy.bannedWords.length} 个词',
                    expanded: _bannedOpen,
                    onTap: () => setState(() => _bannedOpen = !_bannedOpen),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        0,
                        AppSpacing.lg,
                        AppSpacing.md,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          TextField(
                            controller: _bannedCtrl,
                            minLines: 1,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: '禁止输出词语',
                              hintText: '如：该死，随便，无所谓',
                              isDense: true,
                            ),
                            onSubmitted: (_) => _saveBannedWords(),
                          ),
                          AppSpacing.hSm,
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  '用逗号、顿号或空格分隔',
                                  style: ts.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _saveBannedWords,
                                child: const Text('应用'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              AppSpacing.hLg,

              anchorSetting(
                widget.focusItemId,
                'format',
                _SectionTitle('回复格式', Icons.format_quote, cs: cs, ts: ts),
              ),
              AppSurfaceList(
                children: [
                  for (final item in format)
                    if (item.id != 'conversationSend.formatMaxParagraphs')
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                        child: item.builder(context, widget.controller),
                      ),
                ],
              ),
              AppSpacing.hLg,
              // 叙事与采样分开管理。
              AppSurfaceList(
                children: <Widget>[
                  ListTile(
                    contentPadding: AppInsets.tile,
                    leading: Icon(
                      Icons.tune,
                      color: cs.primary,
                      size: AppSize.iconCard,
                    ),
                    title: FitText(
                      '叙事细节',
                      style: ts.bodyLarge?.copyWith(
                        fontWeight: AppWeight.medium,
                      ),
                    ),
                    subtitle: FitText(
                      '预设、视角、节奏、角色口吻',
                      style: ts.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (BuildContext context) =>
                            PromptStrategyAdvancedPage(
                              controller: widget.controller,
                            ),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: Icon(Icons.tune, color: cs.primary),
                    title: const FitText('随机性与重复控制'),
                    subtitle: const FitText('全局采样参数、场景预设'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            SamplerSettingsPage(controller: widget.controller),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _lengthChip(String label, LengthStrategy value) {
    return ChoiceChip(
      label: FitText(label),
      selected: _strategy.length == value,
      onSelected: (bool on) {
        if (!on) return;
        setState(() => _strategy = _strategy.copyWith(length: value));
        _saveStrategy();
      },
    );
  }

  /// 内容尺度的一行：名称 + 滑杆 + 当前档位。
  Widget _intensityRow(
    String label,
    String hint,
    IntensityLevel value,
    ValueChanged<IntensityLevel> onChanged,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final TextTheme ts = theme.textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: FitText(
                  label,
                  style: ts.bodyMedium?.copyWith(fontWeight: AppWeight.medium),
                ),
              ),
              FitText(
                value.label,
                style: ts.bodySmall?.copyWith(color: cs.primary),
              ),
            ],
          ),
          Slider(
            value: value.value.toDouble(),
            min: 0,
            max: 5,
            divisions: 5,
            label: value.label,
            onChanged: (double v) =>
                onChanged(IntensityLevel.fromValue(v.round())),
          ),
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.xs, bottom: 8),
            child: FitText(
              hint,
              style: ts.bodySmall?.copyWith(color: cs.outline),
            ),
          ),
        ],
      ),
    );
  }
}

/// 分组小标题：图标 + 分类词。
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(
    this.title,
    this.icon, {
    required this.cs,
    required this.ts,
  });

  final String title;
  final IconData icon;
  final ColorScheme cs;
  final TextTheme ts;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        bottom: AppSpacing.xs,
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: cs.onSurfaceVariant),
          AppSpacing.wSm,
          Expanded(
            child: FitText(
              title,
              style: ts.labelLarge?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

/// 两选一：胶囊分段按钮 + 一行 hint（替代原来整块的说明方框）。
class _ChoiceBlock extends StatelessWidget {
  const _ChoiceBlock({
    required this.cs,
    required this.ts,
    required this.options,
    required this.selected,
    required this.onSelect,
    required this.hint,
  });

  final ColorScheme cs;
  final TextTheme ts;
  final List<String> options;
  final int selected;
  final ValueChanged<int> onSelect;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              segments: <ButtonSegment<int>>[
                for (int i = 0; i < options.length; i++)
                  ButtonSegment<int>(value: i, label: FitText(options[i])),
              ],
              selected: <int>{selected},
              onSelectionChanged: (Set<int> v) => onSelect(v.first),
            ),
          ),
          AppSpacing.hSm,
          Text(hint, style: ts.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// 折叠行：收起态右侧带当前值。
class _ExpandableTile extends StatelessWidget {
  const _ExpandableTile({
    required this.cs,
    required this.ts,
    required this.title,
    required this.value,
    required this.expanded,
    required this.onTap,
    required this.child,
  });

  final ColorScheme cs;
  final TextTheme ts;
  final String title;
  final String value;
  final bool expanded;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ListTile(
          contentPadding: AppInsets.tile,
          title: FitText(
            title,
            style: ts.bodyLarge?.copyWith(fontWeight: AppWeight.medium),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: ts.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              AppSpacing.wSm,
              Icon(
                expanded ? Icons.expand_less : Icons.expand_more,
                color: cs.onSurfaceVariant,
              ),
            ],
          ),
          onTap: onTap,
        ),
        if (expanded) child,
      ],
    );
  }
}

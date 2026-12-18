import 'package:material_ui/material_ui.dart';

import 'fit_text.dart';

/// 策略设置的可复用行组件。
///
/// 设置页的「高级」、角色卡的「对话策略」、世界卡的「叙事策略」三处共用，
/// 保证同一个选项在三个地方的观感与操作完全一致。
///
/// 原先住在 `lib/pages/settings/widgets/`，但消费方已经不只是设置页
/// （角色卡、世界卡都改设置主页面来编辑），所以 2026-11 上移到共享层。
/// 每行自带 8dp 行底距；由父级统一控制排布的页面可传 `bottomSpacing: 0`
/// 保持原有像素。

/// 一组单选：包含「未设置」这一档。
class StrategyEnumRow<T extends Enum> extends StatelessWidget {
  const StrategyEnumRow({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.title,
    this.bottomSpacing = 8,
  });

  final List<T> values;
  final T? selected;
  final String Function(T) labelOf;
  final ValueChanged<T?> onChanged;
  final String? title;

  /// 行底间距。设置页的「高级」自己用 AppSpacing 排布，传 0 与旧实现像素一致。
  final double bottomSpacing;

  @override
  Widget build(BuildContext context) {
    final TextTheme ts = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (title != null) ...<Widget>[
            FitText(title!, style: ts.bodyMedium),
            const SizedBox(height: 6),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              ChoiceChip(
                label: const FitText('未设置'),
                selected: selected == null,
                onSelected: (bool v) {
                  if (v) onChanged(null);
                },
              ),
              for (final T v in values)
                ChoiceChip(
                  label: FitText(labelOf(v)),
                  selected: selected == v,
                  onSelected: (bool s) {
                    if (s) onChanged(v);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 1–5 档 +「未设置」。
class StrategyLevelRow extends StatelessWidget {
  const StrategyLevelRow({
    super.key,
    required this.title,
    required this.selected,
    required this.onChanged,
    this.max = 5,
    this.bottomSpacing = 8,
  });

  final String title;
  final int? selected;
  final ValueChanged<int?> onChanged;
  final int max;
  final double bottomSpacing;

  @override
  Widget build(BuildContext context) {
    final TextTheme ts = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          FitText(title, style: ts.bodyMedium),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              ChoiceChip(
                label: const FitText('未设置'),
                selected: selected == null,
                onSelected: (bool v) {
                  if (v) onChanged(null);
                },
              ),
              for (int i = 1; i <= max; i++)
                ChoiceChip(
                  label: FitText('$i'),
                  selected: selected == i,
                  onSelected: (bool v) {
                    if (v) onChanged(i);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 三态开关：未设置 / 开 / 关。
///
/// 用「未设置」这一档，是因为这些项的默认语义是「不写进提示词」，
/// 简单开关没法表达「我不管这件事」。
class StrategyTriSwitchRow extends StatelessWidget {
  const StrategyTriSwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.bottomSpacing = 8,
  });

  final String title;
  final bool? value;
  final ValueChanged<bool?> onChanged;
  final double bottomSpacing;

  @override
  Widget build(BuildContext context) {
    final TextTheme ts = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          FitText(title, style: ts.bodyMedium),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              ChoiceChip(
                label: const FitText('未设置'),
                selected: value == null,
                onSelected: (bool v) {
                  if (v) onChanged(null);
                },
              ),
              ChoiceChip(
                label: const FitText('开'),
                selected: value == true,
                onSelected: (bool v) {
                  if (v) onChanged(true);
                },
              ),
              ChoiceChip(
                label: const FitText('关'),
                selected: value == false,
                onSelected: (bool v) {
                  if (v) onChanged(false);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 单行/多行文本项：留空即「未设置」。
///
/// ## 为什么提交不只有 `onSubmitted` 一条路
///
/// 早先只在 `onSubmitted` 里提交，于是：
///
/// * 手机上打完字习惯「点空白收键盘」，那不是键盘动作键，**不会提交**；
/// * 多行框（口吻样本）里回车是**换行**，`onSubmitted` 永远不触发。
///
/// 结果是「填了没用、保存不了」。现在补两条：失焦提交 + 点框外收焦点。
/// 提交时机仍然只在「用户离开这个框」或按动作键时，不跟敲字绑（避免每按一键就落一次盘）。
class StrategyTextFieldRow extends StatefulWidget {
  const StrategyTextFieldRow({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.numeric = false,
    this.maxLines = 1,
    this.bottomSpacing = 8,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool numeric;
  final int maxLines;

  /// 行与行之间的下边距。默认 8；调用方自己已经用 `AppSpacing` 排布时传 0，
  /// 避免叠加出一段多余空白。
  final double bottomSpacing;

  /// 文本提交回调。**失焦与按动作键走同一条路**，调用方只需要处理一种。
  final ValueChanged<String> onSubmitted;

  @override
  State<StrategyTextFieldRow> createState() => _StrategyTextFieldRowState();
}

class _StrategyTextFieldRowState extends State<StrategyTextFieldRow> {
  final FocusNode _focus = FocusNode();

  late String _committed;

  /// 上一次已经交出去的值。失焦时拿它比对，没改动就不重复提交。
  ///
  /// **必须在 initState 里赋值**：写成 `late String _committed = ...` 的话，
  /// 初始化时机取决于「第一次读它是什么时候」，而第一次读通常就是失焦那一刻
  /// ——那时框里已经有用户打的字了，`_committed` 会被初始化成同一个值，比对
  /// 直接判「没变」，提交就永远不触发。

  @override
  void initState() {
    super.initState();
    _committed = widget.controller.text;
    _focus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant StrategyTextFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      _committed = widget.controller.text;
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!_focus.hasFocus) {
      _commitIfChanged();
    }
  }

  /// 把框里当前文字交出去（没变就什么都不做）。
  void _commitIfChanged() {
    final String text = widget.controller.text;
    if (text == _committed) return;
    _committed = text;
    widget.onSubmitted(text);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomSpacing),
      child: TextField(
        focusNode: _focus,
        controller: widget.controller,
        keyboardType: widget.numeric ? TextInputType.number : null,
        minLines: 1,
        maxLines: widget.maxLines,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        // 点框外收焦点 → 随后的失焦就是一次提交。手机上这是最主要的提交方式。
        onTapOutside: (PointerDownEvent _) {
          // 先提交再收焦点：点别的选项时先把这段文字交出去，
          // 否则那个选项会拿旧值覆盖掉刚打的字。
          _commitIfChanged();
          _focus.unfocus();
        },
        onSubmitted: (String v) {
          _committed = v;
          widget.onSubmitted(v);
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'package:dna/widgets/fit_text.dart';

/// 「剧情时间」面板。
///
/// 纯展示 + 回调，不持有会话状态：设定结果通过 [onApply] 交给聊天页落盘。
/// 从 `chat_page.dart` 抽出来的第一块，目的是把那 2400 行的文件拆小，
/// 同时保持状态边界不变（状态仍在 ChatPage）。
class StoryTimeSheet extends StatefulWidget {
  const StoryTimeSheet({
    super.key,
    required this.initial,
    required this.onApply,
  });

  final DateTime initial;
  final Future<void> Function(DateTime next) onApply;

  @override
  State<StoryTimeSheet> createState() => _StoryTimeSheetState();
}

class _StoryTimeSheetState extends State<StoryTimeSheet> {
  late DateTime _current = widget.initial;

  static const List<String> _weekdays = <String>['一', '二', '三', '四', '五', '六', '日'];

  String _fmt(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} '
        '周${_weekdays[t.weekday - 1]} ${two(t.hour)}:${two(t.minute)}';
  }

  Future<void> _apply(DateTime next) async {
    setState(() => _current = next);
    await widget.onApply(next);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;

    Widget jump(String label, Duration d) => OutlinedButton(
          onPressed: () => _apply(_current.add(d)),
          child: FitText(label),
        );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        16 + MediaQuery.of(context).viewPadding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.schedule, color: cs.primary),
              const SizedBox(width: 8),
              FitText('剧情时间', style: theme.textTheme.titleLarge),
            ],
          ),
          const SizedBox(height: 6),
          FitText(
            '角色会知道现在是几点、白天还是深夜；不设定就按现实时间。',
            style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: FitText(_fmt(_current), style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              jump('-1 小时', const Duration(hours: -1)),
              jump('-15 分', const Duration(minutes: -15)),
              jump('+15 分', const Duration(minutes: 15)),
              jump('+1 小时', const Duration(hours: 1)),
              jump('+1 天', const Duration(days: 1)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _apply(DateTime.now()),
                  icon: const Icon(Icons.restore, size: 18),
                  label: const FitText('设为现在'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _pickDateTime,
                  icon: const Icon(Icons.edit_calendar, size: 18),
                  label: const FitText('指定日期时间'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickDateTime() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _current,
      firstDate: DateTime(_current.year - 5),
      lastDate: DateTime(_current.year + 5),
    );
    if (picked == null || !mounted) return;
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_current),
    );
    final DateTime next = DateTime(
      picked.year,
      picked.month,
      picked.day,
      time?.hour ?? _current.hour,
      time?.minute ?? _current.minute,
    );
    await _apply(next);
  }
}

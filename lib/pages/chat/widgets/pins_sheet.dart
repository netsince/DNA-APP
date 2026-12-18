import 'package:flutter/material.dart';

import 'package:dna/theme/tokens.dart';
import 'package:dna/widgets/fit_text.dart';

/// 「记忆钉」面板：纯展示 + 回调，结果通过 [onChange] 交给聊天页落盘。
class PinsSheet extends StatefulWidget {
  const PinsSheet({
    super.key,
    required this.initial,
    required this.onChange,
  });

  final List<String> initial;
  final Future<void> Function(List<String> next) onChange;

  @override
  State<PinsSheet> createState() => _PinsSheetState();
}

class _PinsSheetState extends State<PinsSheet> {
  late List<String> _pins = List<String>.from(widget.initial);
  final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _commit(List<String> next) async {
    setState(() => _pins = next);
    await widget.onChange(next);
  }

  Future<void> _add() async {
    final String t = _ctrl.text.trim();
    if (t.isEmpty) return;
    _ctrl.clear();
    await _commit(<String>[..._pins, t]);
  }

  Future<void> _remove(int index) async {
    final List<String> next = List<String>.from(_pins)..removeAt(index);
    await _commit(next);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.push_pin_outlined, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: FitText('记忆钉',
                    style: TextStyle(
            fontSize: AppFontSize.subtitle, fontWeight: AppWeight.medium)),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          FitText(
            '钉住的事实每轮都会进上下文，摘要压缩也不会丢。适合写：设定、称呼、身体特征、约定。',
            style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          if (_pins.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: FitText('还没有记忆钉'),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _pins.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (BuildContext context, int i) {
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: FitText(_pins[i]),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20),
                      onPressed: () => _remove(i),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  decoration: const InputDecoration(
                    hintText: '例如：她左手腕有一道旧疤',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _add(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _add, child: const FitText('添加')),
            ],
          ),
        ],
      ),
    );
  }
}

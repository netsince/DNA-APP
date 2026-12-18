import 'package:flutter/material.dart';
import 'package:dna/widgets/fit_text.dart';
import '../services/memory_service.dart';
import '../theme/tokens.dart';

/// 某个角色的长期记忆管理页（从聊天右侧抽屉进入）。
class MemoryPage extends StatefulWidget {
  const MemoryPage({super.key, required this.taId, this.taName = ''});

  final String taId;
  final String taName;

  @override
  State<MemoryPage> createState() => _MemoryPageState();
}

class _MemoryPageState extends State<MemoryPage> {
  final TextEditingController _addCtrl = TextEditingController();
  bool _loading = true;
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await MemoryService.instance.ensureLoaded();
    if (!mounted) {
      return;
    }
    setState(() {
      _loading = false;
      _enabled = MemoryService.instance.enabled;
    });
  }

  @override
  void dispose() {
    _addCtrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final String text = _addCtrl.text.trim();
    if (text.isEmpty) {
      return;
    }
    await MemoryService.instance.add(widget.taId, text);
    _addCtrl.clear();
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _confirmClear() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const FitText('清空记忆？'),
        content: FitText('会删掉「${widget.taName.isEmpty ? '这个角色' : widget.taName}」记住的全部条目，不可撤销。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const FitText('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const FitText('清空'),
          ),
        ],
      ),
    );
    if (ok != true) {
      return;
    }
    await MemoryService.instance.clearTa(widget.taId);
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final ColorScheme cs = Theme.of(context).colorScheme;
    final List<MemoryEntry> entries = MemoryService.instance.forTa(widget.taId);
    return Scaffold(
      appBar: AppBar(
        title: FitText(widget.taName.isEmpty ? '长期记忆' : '${widget.taName} · 长期记忆'),
        actions: <Widget>[
          Switch(
            value: _enabled,
            onChanged: (bool v) async {
              await MemoryService.instance.setEnabled(v);
              if (mounted) {
                setState(() => _enabled = v);
              }
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                Text(
                  '每聊几轮自动从对话里摘出关于你的长期事实，也会在每轮对话里发给模型。可手动添加或删除。',
                  style: textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _addCtrl,
                        decoration: const InputDecoration(
                          hintText: '手动加一条，比如：养了一只猫叫年糕',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onSubmitted: (_) => _add(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton(onPressed: _add, child: const FitText('添加')),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                if (entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: FitText('还没有记忆。', style: textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                    ),
                  )
                else
                  for (final MemoryEntry e in entries)
                    Card(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: ListTile(
                        dense: true,
                        title: FitText(e.text),
                        trailing: IconButton(
                          tooltip: '删除',
                          icon: const Icon(Icons.close, size: AppSize.iconInline),
                          onPressed: () async {
                            await MemoryService.instance.remove(e.id);
                            if (mounted) {
                              setState(() {});
                            }
                          },
                        ),
                      ),
                    ),
                if (entries.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _confirmClear,
                        icon: const Icon(Icons.delete_outline, size: AppSize.iconInline),
                        label: const FitText('清空这个角色的记忆'),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

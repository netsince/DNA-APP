import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../services/tutorial_service.dart';
import '../theme/tokens.dart';

export '../services/tutorial_service.dart';

/// 自动弹教程是否启用：widget 测试里关掉。
///
/// 测试环境会有「A Timer is still pending」误报，而且弹层会打断
/// 侧栏/滑动等既有用例的布局断言，所以在 `flutter test` 下不自动弹
/// （设置页的「新手教程」里仍可手动打开）。
bool get tutorialAutoEnabled {
  if (kIsWeb) {
    return true;
  }
  return !Platform.environment.containsKey('FLUTTER_TEST');
}

/// 首次进入某页时自动弹出的教程卡。
///
/// 用法：放在页面 body 的第一个位置（自身零尺寸），例如
/// `TutorialFirstRun(topic: TutorialService.chat)`。
class TutorialFirstRun extends StatefulWidget {
  const TutorialFirstRun({
    super.key,
    required this.topic,
    this.delay = const Duration(milliseconds: 700),
  });

  final String topic;
  final Duration delay;

  @override
  State<TutorialFirstRun> createState() => _TutorialFirstRunState();
}

class _TutorialFirstRunState extends State<TutorialFirstRun> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!tutorialAutoEnabled) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _timer = Timer(widget.delay, _maybeShow);
    });
  }

  Future<void> _maybeShow() async {
    if (!mounted) {
      return;
    }
    final bool need = await TutorialService.shouldShow(widget.topic);
    if (!need || !mounted) {
      return;
    }
    await showTutorialSheet(context, widget.topic);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// 打开某个主题的教程卡；[force] 为 true 时忽略「已看过」直接展示。
Future<void> showTutorialSheet(
  BuildContext context,
  String topicId, {
  bool force = false,
}) async {
  final TutorialTopic? topic = TutorialService.byId(topicId);
  if (topic == null) {
    return;
  }
  if (!force) {
    final bool need = await TutorialService.shouldShow(topicId);
    if (!need) {
      return;
    }
  }
  if (!context.mounted) {
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext ctx) => TutorialSheet(topic: topic, markSeen: !force),
  );
}

/// 教程卡本体：一页一步，底部「上一步 / 下一步 / 知道了」。
class TutorialSheet extends StatefulWidget {
  const TutorialSheet({super.key, required this.topic, this.markSeen = true});

  final TutorialTopic topic;
  final bool markSeen;

  @override
  State<TutorialSheet> createState() => _TutorialSheetState();
}

class _TutorialSheetState extends State<TutorialSheet> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final TextTheme tt = Theme.of(context).textTheme;
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final List<TutorialStep> steps = widget.topic.steps;
    final TutorialStep step = steps[_index];
    final bool last = _index == steps.length - 1;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Container(
          decoration: BoxDecoration(
            color: dark ? const Color(0xF21A1D22) : const Color(0xF7FFFFFF),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: cs.primary.withValues(alpha: 0.22)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.tips_and_updates_outlined, size: 18, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.topic.title,
                        style: tt.titleMedium?.copyWith(fontWeight: AppWeight.medium),
                      ),
                    ),
                    Text(
                      '${_index + 1} / ${steps.length}',
                      style: tt.labelSmall?.copyWith(
                        color: cs.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  step.title,
                  style: tt.titleSmall?.copyWith(
                    fontWeight: AppWeight.medium,
                    height: AppLineHeight.title,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  step.body,
                  style: tt.bodyMedium?.copyWith(
                    height: AppLineHeight.body,
                    color: cs.onSurface.withValues(alpha: 0.82),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    if (_index > 0)
                      TextButton(
                        onPressed: () => setState(() => _index -= 1),
                        child: const Text('上一步'),
                      ),
                    const Spacer(),
                    if (!last)
                      FilledButton(
                        onPressed: () => setState(() => _index += 1),
                        child: const Text('下一步'),
                      )
                    else
                      FilledButton(
                        onPressed: () => _finish(),
                        child: const Text('知道了'),
                      ),
                  ],
                ),
                if (!last)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => _finish(),
                      child: const Text('跳过'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _finish() async {
    if (widget.markSeen) {
      await TutorialService.mark(widget.topic.id);
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }
}

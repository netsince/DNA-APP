import 'dart:async';

import 'package:flutter/material.dart';

/// 列表项入场：淡入 + 轻微上移，按 index 错开时间。
///
/// 同一个 [tag] 只播一次 —— 列表滚出屏幕再滚回来时不重播，
/// 否则每次回收重建都在动，看起来像卡顿而不是动画。
class EntranceFade extends StatefulWidget {
  const EntranceFade({
    super.key,
    required this.child,
    this.tag,
    this.index = 0,
  });

  final Widget child;

  /// 唯一标识：同一个 tag 只播一次。
  final String? tag;

  /// 列表里的序号，用来错开入场时间（最多错开 10 档）。
  final int index;

  static final Set<String> _played = <String>{};

  @override
  State<EntranceFade> createState() => _EntranceFadeState();
}

class _EntranceFadeState extends State<EntranceFade>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;
  Timer? _delay;
  bool _skip = false;

  @override
  void initState() {
    super.initState();
    final String? tag = widget.tag;
    if (tag != null && EntranceFade._played.contains(tag)) {
      _skip = true;
      return;
    }
    if (tag != null) {
      EntranceFade._played.add(tag);
    }
    final AnimationController c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _c = c;
    final int delayMs = widget.index.clamp(0, 10) * 45;
    if (delayMs == 0) {
      c.forward();
    } else {
      _delay = Timer(Duration(milliseconds: delayMs), () {
        if (mounted) {
          c.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AnimationController? c = _c;
    if (_skip || c == null) {
      return widget.child;
    }
    final CurvedAnimation curve =
        CurvedAnimation(parent: c, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.045),
          end: Offset.zero,
        ).animate(curve),
        child: widget.child,
      ),
    );
  }
}

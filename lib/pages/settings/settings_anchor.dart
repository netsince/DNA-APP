import 'package:material_ui/material_ui.dart';

/// 手写页面的搜索落点。只为命中的标题注册一次滚动，避免编辑时抢走焦点。
class SettingsAnchor extends StatefulWidget {
  const SettingsAnchor({super.key, required this.child});
  final Widget child;
  @override
  State<SettingsAnchor> createState() => _SettingsAnchorState();
}

class _SettingsAnchorState extends State<SettingsAnchor> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: 0.12);
    });
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0.6, end: 0),
    duration: const Duration(seconds: 2),
    child: widget.child,
    builder: (context, alpha, child) => Material(
      color: Theme.of(context).colorScheme.primaryContainer
          .withValues(alpha: alpha),
      child: child,
    ),
  );
}

Widget anchorSetting(String? target, String id, Widget child) =>
    target == id ? SettingsAnchor(child: child) : child;

/// 搜索定位时先挂载整页，避免屏幕外的分区因懒加载而无法滚动。
Widget settingsList({
  required String? target,
  required EdgeInsets padding,
  required List<Widget> children,
}) {
  if (target == null) return ListView(padding: padding, children: children);
  return SingleChildScrollView(
    padding: padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

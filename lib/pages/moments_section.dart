import 'package:flutter/material.dart';

import '../services/moment_store.dart';
import '../state/app_controller.dart';
import '../widgets/app_section.dart';
import '../widgets/fit_text.dart';
import 'moments_page.dart';

/// 「朋友圈」栏目装配（1.2.25 起从「我家」里的一个按钮升为底栏一格）。
///
/// * 标题栏：标题 + 「让角色发动态」（生成中转圈）+ 清空菜单；
/// * 内容区：[MomentsBody]；
/// * 生成中标记 [busy] 由装配闭包持有，标题栏与内容区共用一份。
SectionPageData momentsSection(AppController controller) {
  final ValueNotifier<bool> busy = ValueNotifier<bool>(false);
  final GlobalKey<MomentsBodyState> bodyKey = GlobalKey<MomentsBodyState>();
  MomentStore.instance.load();

  return SectionPageData(
    section: AppSection.moments,
    appBar: (BuildContext context) => AppBar(
      title: const FitText('朋友圈'),
      actions: <Widget>[
        ValueListenableBuilder<bool>(
          valueListenable: busy,
          builder: (BuildContext context, bool isBusy, Widget? _) {
            if (isBusy) {
              return const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            return IconButton(
              tooltip: '让角色发动态',
              icon: const Icon(Icons.auto_awesome),
              onPressed: () => bodyKey.currentState?.generate(),
            );
          },
        ),
        PopupMenuButton<String>(
          onSelected: (String v) async {
            if (v == 'auto') {
              await MomentStore.instance
                  .setAutoDaily(!MomentStore.instance.autoDaily);
            } else if (v == 'clear') {
              await MomentStore.instance.clear();
            }
          },
          itemBuilder: (BuildContext c) => <PopupMenuEntry<String>>[
            PopupMenuItem<String>(
              value: 'auto',
              child: Text(
                MomentStore.instance.autoDaily ? '关掉每天自动一条' : '每天自动一条',
              ),
            ),
            const PopupMenuItem<String>(value: 'clear', child: Text('清空朋友圈')),
          ],
        ),
      ],
    ),
    body: (BuildContext context) =>
        MomentsBody(key: bodyKey, controller: controller, busy: busy),
  );
}

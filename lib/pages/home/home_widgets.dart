import 'package:material_ui/material_ui.dart';

import '../../widgets/state_views.dart';

import '../../models/conversation.dart';
import '../../models/ta.dart';
import '../../models/world.dart';
import '../../services/image_storage.dart';
import '../../state/app_controller.dart';
import '../../theme/tokens.dart';
import '../../utils/action_table.dart';
import '../../utils/conversation_sort.dart';
import '../../utils/error_display.dart';
import '../../widgets/app_container.dart';
import '../../widgets/app_surface.dart';
import '../chat_page.dart';
import '../conversation_edit_page.dart';
import '../delete_confirm_page.dart';
import '../delete_preview_builders.dart';
import 'package:dna/widgets/fit_text.dart';
import 'package:dna/utils/ui_feedback.dart';

class ConversationListBody extends StatelessWidget {
  const ConversationListBody({
    super.key,
    required this.controller,
    required this.showArchived,
    required this.onCreateConversation,
  });

  final AppController controller;
  final bool showArchived;
  final VoidCallback onCreateConversation;

  @override
  Widget build(BuildContext context) {
    return AppStateTransition(child: _buildBody(context));
  }

  Widget _buildBody(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[controller.dataChanges, controller.settingsChanges]),
      builder: (BuildContext context, Widget? _) {
        // 顺序由排序模式决定（最近更新 / 自由排列），见 utils/conversation_sort.dart。
        // 置顶不参与排序：三种模式都按时间或槽位排，pinned 只在列表项上显示图钉。
        final List<Conversation> visible = controller.sortedConversations
            .where((Conversation c) => c.archived == showArchived)
            .toList();
        final bool sortable =
            controller.settings.conversationSortMode ==
            ConversationSortMode.manual;

        if (visible.isEmpty) {
          // 空态统一走共享组件（审计 3.5「空态三套实现」）。
          return AppEmptyState(
            icon: showArchived
                ? Icons.archive_outlined
                : Icons.chat_bubble_outline,
            title: showArchived ? '还没有归档会话。' : '还没有会话。',
            description: showArchived ? null : '点右上角「＋」或下面的按钮新建一个。',
            actionLabel: showArchived ? null : '新建会话',
            actionIcon: showArchived ? null : Icons.add,
            onAction: showArchived ? null : onCreateConversation,
          );
        }

        // 拖拽只在「自由排列」下可用：在「最近更新」里拖动没有意义（下一次排序
        // 就会按时间把它排回去），所以直接不给拖拽手势，而不是让它拖了却没效果。
        // 槽位顺序不会因为切模式而丢失，切回自由排列仍按上次拖出来的顺序显示。
        Widget itemAt(BuildContext context, int index) {
          final Conversation conversation = visible[index];
          return _ConversationItem(
            key: ValueKey<String>(conversation.id),
            controller: controller,
            conversation: conversation,
            draggable: sortable,
            dragIndex: index,
          );
        }

        if (!sortable) {
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: visible.length,
            itemBuilder: itemAt,
          );
        }

        return ReorderableListView.builder(
          padding: const EdgeInsets.all(16),
          buildDefaultDragHandles: false,
          itemCount: visible.length,
          // onReorderItem 的 newIndex 已按"移除之后"算好，这里不再手动 -1。
          onReorderItem: (int oldIndex, int newIndex) async {
            if (oldIndex < 0 || oldIndex >= visible.length) {
              return;
            }
            final List<Conversation> reordered = <Conversation>[...visible];
            final Conversation moved = reordered.removeAt(oldIndex);
            final int targetIndex = newIndex.clamp(0, reordered.length);
            reordered.insert(targetIndex, moved);
            await controller.reorderConversationSubset(
              reordered.map((Conversation c) => c.id).toList(),
            );
          },
          itemBuilder: itemAt,
        );
      },
    );
  }
}

class _ConversationItem extends StatelessWidget {
  const _ConversationItem({
    super.key,
    required this.controller,
    required this.conversation,
    required this.draggable,
    required this.dragIndex,
  });

  final AppController controller;
  final Conversation conversation;

  /// 只有「自由排列」模式给拖拽手柄；其它模式连手柄都不显示。
  final bool draggable;

  /// 在 [ReorderableListView] 里的下标。之前这里是写死的 0，等于全靠
  /// 列表「只拖动第一项」的巧合工作，换到别的行就拖错。
  final int dragIndex;

  @override
  Widget build(BuildContext context) {
    final TA? ta = controller.getTaById(conversation.taId);
    final World? world = controller.getWorldById(conversation.worldId);
    // 本列表的数据源是 [AppController.activeConversations] ——**只含单聊**，
    // 群聊在「群聊」栏目里由 group_home_page 渲染。这里曾经写着一整套
    // GroupAvatar 分支，永远走不到，还会让「点进来会显示群」看上去像是坏了。
    final String title = conversation.note.isNotEmpty
        ? conversation.note
        : (ta?.name.isNotEmpty == true ? ta!.name : '未命名会话');
    final String subtitle = world == null
        ? 'TA：${ta?.name.isNotEmpty == true ? ta!.name : '未命名TA'}'
        : 'TA：${ta?.name.isNotEmpty == true ? ta!.name : '未命名TA'} · 世界：${world.name}';

    final Widget leading;
    if (ta != null) {
      final ImageProvider? provider =
          ImageStorage.instance.providerFor(ta, 'square');
      if (provider != null) {
        leading = ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image(
            // 只限宽度：两边都给会把图拉伸成正方形（同 ta_avatar）。
          image: ResizeImage.resizeIfNeeded(88, null, provider),
            width: 44,
            height: 44,
            fit: BoxFit.cover,
          ),
        );
      } else {
        leading = CircleAvatar(
          radius: 22,
          child: FitText(ta.name.isNotEmpty ? ta.name[0] : '?'),
        );
      }
    } else {
      leading = const CircleAvatar(
        radius: 22,
        child: Icon(Icons.person_outline),
      );
    }

    // OpenContainer 不吃 cardTheme 的外边距:手动补偿原 Card 的底边距。
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: AppContainer<bool>(
        closedBuilder: (BuildContext context, VoidCallback open) => AppSurface(
          padding: EdgeInsets.zero,
          radius: AppRadius.sm,
          child: ListTile(
        leading: leading,
        title: FitText(title),
        subtitle: FitText(subtitle),
        onTap: open,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (conversation.pinned) ...<Widget>[
              Icon(Icons.push_pin,
                  size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
            ],
            if (draggable) ...<Widget>[
              ReorderableDragStartListener(
                index: dragIndex,
                child: const Icon(Icons.drag_handle),
              ),
              const SizedBox(width: 8),
            ],
            rowActionMenu(
              tooltip: '更多操作',
              child: const Icon(Icons.more_vert),
              // 归档态 / 未归档态共用这一张动作表：可见项由 visible 区分。
              // 菜单项沿用本页原来的 Row(Icon, 间距, FitText) 画法：
              // 图标 24、图标与文字之间 12（= AppSpacing.md）。
              iconSize: 24,
              iconGap: AppSpacing.md,
              actions: <RowAction>[
                RowAction(
                  id: 'pin',
                  label: conversation.pinned ? '取消置顶' : '置顶',
                  icon: conversation.pinned
                      ? Icons.push_pin_outlined
                      : Icons.push_pin,
                  visible: !conversation.archived,
                  onSelected: () async {
                    await controller.setConversationPinned(
                      id: conversation.id,
                      pinned: !conversation.pinned,
                    );
                  },
                ),
                RowAction(
                  id: 'duplicate',
                  label: '复制会话',
                  icon: Icons.copy_outlined,
                  visible: !conversation.archived,
                  onSelected: () async {
                    try {
                      await controller.duplicateConversation(conversation.id);
                    } catch (e) {
                      if (context.mounted) {
                        showSnack(context, '复制会话失败：${describeError(e)}');
                      }
                    }
                  },
                ),
                RowAction(
                  id: 'edit',
                  label: '更改信息',
                  icon: Icons.edit_outlined,
                  visible: !conversation.archived,
                  onSelected: () async {
                    if (!context.mounted) return;
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (BuildContext context) => ConversationEditPage(
                          controller: controller,
                          conversation: conversation,
                        ),
                      ),
                    );
                  },
                ),
                RowAction(
                  id: 'archive',
                  label: '归档',
                  icon: Icons.archive_outlined,
                  visible: !conversation.archived,
                  onSelected: () async {
                    await controller.setConversationArchived(
                      id: conversation.id,
                      archived: true,
                    );
                  },
                ),
                RowAction(
                  id: 'unarchive',
                  label: '恢复',
                  icon: Icons.unarchive_outlined,
                  visible: conversation.archived,
                  // 原来「恢复」与「删除」之间的那条分隔线。
                  dividerAfter: true,
                  onSelected: () async {
                    await controller.setConversationArchived(
                      id: conversation.id,
                      archived: false,
                    );
                  },
                ),
                RowAction(
                  id: 'delete',
                  label: '删除',
                  icon: Icons.delete_outline,
                  visible: conversation.archived,
                  onSelected: () async {
                    if (!context.mounted) return;
                    final TA? ta = controller.getTaById(conversation.taId);
                    final String taName = ta?.name ?? '';
                    final List<String> validNames =
                        taName.isNotEmpty ? <String>[taName] : <String>[];
                    final String promptHint = taName.isNotEmpty
                        ? '请完整输入你对话的角色名「$taName」以确认删除'
                        : '该对话关联角色名缺失，请输入任意文字以确认删除';
                    await Navigator.of(context).push<bool>(
                      MaterialPageRoute<bool>(
                        builder: (BuildContext context) => DeleteConfirmPage(
                          controller: controller,
                          title: '删除对话',
                          entityName: taName.isNotEmpty ? taName : '该对话',
                          validNames: validNames,
                          promptHint: promptHint,
                          contentBuilder: (BuildContext ctx) =>
                              buildConversationPreviewSections(
                                  ctx, controller, conversation),
                          onDelete: () =>
                              controller.deleteConversationWithBackup(
                                  conversation.id),
                          requireName: controller.settings.requireNameToDelete,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right),
          ],
        ),
        ),
      ),
      openBuilder: (BuildContext context, VoidCallback close) => ChatPage(
        controller: controller,
          conversationId: conversation.id,
        ),
      ),
    );
  }
}

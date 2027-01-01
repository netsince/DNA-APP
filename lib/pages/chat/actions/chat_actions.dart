part of '../chat_surface.dart';

mixin ChatActions on ChatStateMixin {
  // ignore: unused_element
  void _insertMessageAfter(String anchorId, ConversationMessage message) {
    final List<ConversationMessage> updated = <ConversationMessage>[..._conversation.messages];
    final int index = updated.indexWhere((ConversationMessage m) => m.id == anchorId);
    if (index == -1) {
      updated.add(message);
    } else {
      updated.insert(index + 1, message);
    }
    _conversation = _conversation.copyWith(messages: updated);
  }

  // ignore: unused_element
  void _removeMessageById(String messageId) {
    _conversation = _conversation.copyWith(
      messages: _conversation.messages.where((ConversationMessage m) => m.id != messageId).toList(),
    );
  }

  /// 「剧情时间」面板：设定故事里现在几点，或快速前后跳。
  Future<void> _openStoryTimeSheet() async {
    final DateTime current = _conversation.storyTime ?? DateTime.now();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) => StoryTimeSheet(
        initial: current,
        onApply: (DateTime next) async {
          _conversation = _conversation.copyWith(storyTime: next);
          await widget.controller.upsertConversation(_conversation);
        },
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _toggleBackground() async {
    final String next = _conversation.backgroundMode == 'image' ? 'none' : 'image';
    _conversation = _conversation.copyWith(backgroundMode: next);
    await widget.controller.upsertConversation(_conversation);
    if (!mounted) {
      return;
    }
    setState(() {});
  }
}

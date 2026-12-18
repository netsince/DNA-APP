import 'package:dna/models/conversation.dart';

/// 会话列表的排序模式。
///
/// ## 为什么「最近更新」和「自由排列」要分成两份数据
///
/// 两种排序的**读取口径**不同：
///
/// * 「最近更新」读的是每个会话自己的时间戳，全部由数据算出来；
/// * 「自由排列」读的是用户拖出来的槽位顺序（[ConversationStore.manualOrder]）。
///
/// 如果只留一份数组当显示顺序（改动前的做法），切到「最近更新」后拖拽结果要么
/// 把时间排序冲掉、要么被时间排序冲掉，两者必有一方失效。所以槽位顺序单独存、
/// 只在自由排列模式下被改写，切模式时原地保留 —— 切回来还是原样。
enum ConversationSortMode {
  /// 最近更新，新的在上。
  recentFirst,

  /// 最近更新，新的在下。
  recentLast,

  /// 自由排列：用户拖出来的顺序，新建的追加到末尾。
  manual,
}

/// 设置的 JSON 键 ↔ [ConversationSortMode]。未知值一律退回默认，不抛错。
const String kConversationSortModeKey = 'conversationSortMode';

/// 默认排序：最近更新、新的在上。
const ConversationSortMode kDefaultConversationSortMode =
    ConversationSortMode.recentFirst;

ConversationSortMode conversationSortModeFromName(String? name) {
  switch (name) {
    case 'recentFirst':
      return ConversationSortMode.recentFirst;
    case 'recentLast':
      return ConversationSortMode.recentLast;
    case 'manual':
      return ConversationSortMode.manual;
    default:
      return kDefaultConversationSortMode;
  }
}

/// 取一个会话的「最近活动时间」。
///
/// 口径是**消息时间**：只跟随消息变动，不因「打开过这个会话」而刷新 ——
/// 否则打开一下列表就重排，比不排序还难找。
///
/// 没有任何消息的新建会话用 [Conversation.createdAt] 顶上。没有这个兜底，
/// 刚建的空会话时间恒为 0，会沉到列表最底下 —— 正是用户报「新建的找不到」的成因。
int conversationActivityTime(Conversation c) {
  if (c.updatedAt > 0) return c.updatedAt;
  return c.createdAt;
}

/// 按 [mode] 排出一份显示用的会话列表。
///
/// [manualOrder] 只给自由排列用：id 在其中的按它排，**不在其中的一律追加到末尾**
/// （导入、老数据、外部工具写进来的会话都可能没进过槽位表，丢掉它们就是丢会话）。
///
/// 置顶（`pinned`）**不参与**这三种排序 —— 用户明确定了置顶不算，所以这里
/// 一行都不读 `pinned`，免得以后有人以为它生效。
List<Conversation> sortConversations(
  List<Conversation> input, {
  required ConversationSortMode mode,
  List<String> manualOrder = const <String>[],
}) {
  final List<Conversation> list = <Conversation>[...input];
  if (mode == ConversationSortMode.manual) {
    final Map<String, int> slot = <String, int>{};
    for (int i = 0; i < manualOrder.length; i++) {
      // 同一个 id 在槽位表里出现两次时以第一次为准，后面的忽略。
      slot.putIfAbsent(manualOrder[i], () => i);
    }
    final int fallbackBase = manualOrder.length;
    int spill = 0;
    final Map<String, int> rank = <String, int>{};
    for (final Conversation c in list) {
      rank[c.id] = slot[c.id] ?? (fallbackBase + spill++);
    }
    // 排名里已经把这批 id 的先后定死了，直接排，不需要再找稳定兜底。
    list.sort((Conversation a, Conversation b) =>
        rank[a.id]!.compareTo(rank[b.id]!));
    return list;
  }

  final bool desc = mode == ConversationSortMode.recentFirst;
  // 用「原下标」做稳定兜底：Dart 的 List.sort 不保证稳定，时间相同的会话
  // （批量导入、同一毫秒新建多个）每次重排都可能互换位置，看起来像随机乱序。
  final Map<String, int> originalIndex = <String, int>{
    for (int i = 0; i < list.length; i++) list[i].id: i,
  };
  list.sort((Conversation a, Conversation b) {
    final int cmp =
        conversationActivityTime(a).compareTo(conversationActivityTime(b));
    if (cmp != 0) return desc ? -cmp : cmp;
    // 时间相同：**永远**按原顺序，不跟着 desc 翻。翻了就等于把「并列项」
    // 也一起倒过来，同一毫秒建的五个会话会以完全相反的顺序出现。
    return (originalIndex[a.id] ?? 0).compareTo(originalIndex[b.id] ?? 0);
  });
  return list;
}

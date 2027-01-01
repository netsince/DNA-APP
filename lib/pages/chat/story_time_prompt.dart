/// 剧情时间：把虚构时钟换算成给模型看的文本与推进量。
///
/// 纯函数（不依赖 Flutter / 会话状态），便于单测；调用点在
/// `chat_payload_builders.dart`（拼提示）与 `chat_actions_send.dart`（每轮推进）。
library;

/// 把剧情时间写成一条系统提示：角色据此知道现在几点、星期几。
///
/// 没设过剧情时间时调用方传 `DateTime.now()`，按现实时间。
String storyTimePromptText(DateTime t) {
  const List<String> weekdays = <String>[
    '周一', '周二', '周三', '周四', '周五', '周六', '周日',
  ];
  final String weekday = weekdays[(t.weekday - 1).clamp(0, 6)];
  final String period = switch (t.hour) {
    >= 5 && < 8 => '清晨',
    >= 8 && < 11 => '上午',
    >= 11 && < 13 => '中午',
    >= 13 && < 17 => '下午',
    >= 17 && < 19 => '傍晚',
    >= 19 && < 23 => '夜晚',
    _ => '深夜',
  };
  String two(int v) => v.toString().padLeft(2, '0');
  return '【当前剧情时间】${t.year}年${t.month}月${t.day}日 $weekday '
      '${two(t.hour)}:${two(t.minute)}（$period）。'
      '你的反应要与这个时间点相符（比如深夜更安静、清晨刚醒）；'
      '不要主动复述时间戳，除非剧情需要。';
}

/// 一轮对话让剧情时间往前走的分钟数：按字数估算，1~30 分钟。
int storyTimeAdvanceMinutes(String text) => (1 + text.length ~/ 40).clamp(1, 30);

/// 这个会话里剧情时间到底开没开。
///
/// 会话级覆盖（`Conversation.storyTimeEnabled`）优先；没覆盖（null）就跟随
/// 设置里的全局开关。全局开关默认关闭，且持久化的是「上一次的选择」——
/// 这就是新会话的「继承」；用户重新打开后，下一个新会话又是打开状态。
bool storyTimeEffective({
  required bool? conversationOverride,
  required bool globalSetting,
}) =>
    conversationOverride ?? globalSetting;

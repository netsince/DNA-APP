import 'package:shared_preferences/shared_preferences.dart';

/// 一条教程步骤：标题 + 正文。
class TutorialStep {
  const TutorialStep(this.title, this.body);

  final String title;
  final String body;
}

/// 一个教程主题：对应一个页面 / 一块功能。
class TutorialTopic {
  const TutorialTopic({
    required this.id,
    required this.title,
    required this.summary,
    required this.steps,
  });

  final String id;
  final String title;
  final String summary;
  final List<TutorialStep> steps;
}

/// 新手教程：主题表 + 首次进入的「已看」标记。
///
/// 标记存在 SharedPreferences，key = [_kPrefix] + 主题 id。
/// 全部重看：设置 → 新手教程 → 底部「全部重置」。
class TutorialService {
  TutorialService._();

  static const String _kPrefix = 'tut_seen_';

  static const String chat = 'chat';
  static const String group = 'group';
  static const String moments = 'moments';
  static const String taEdit = 'ta_edit';
  static const String world = 'world';
  static const String aiSetup = 'ai_setup';
  static const String tts = 'tts';
  static const String backup = 'backup';
  static const String settings = 'settings';

  static Future<bool> shouldShow(String topicId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(_kPrefix + topicId) ?? false);
  }

  static Future<void> mark(String topicId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kPrefix + topicId, true);
  }

  static Future<void> reset(String topicId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kPrefix + topicId);
  }

  static Future<void> resetAll() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final TutorialTopic t in topics) {
      await prefs.remove(_kPrefix + t.id);
    }
  }

  static TutorialTopic? byId(String id) {
    for (final TutorialTopic t in topics) {
      if (t.id == id) {
        return t;
      }
    }
    return null;
  }

  /// 全部教程。新增页面时在这里加主题，再在页面里放 TutorialFirstRun(topic: ...)。
  static const List<TutorialTopic> topics = <TutorialTopic>[
    TutorialTopic(
      id: chat,
      title: '聊天页怎么用',
      summary: '发消息、改设置、看长按菜单',
      steps: <TutorialStep>[
        TutorialStep('打字发送', '下方输入框打字，按发送。想改成回车发送去「设置 → 回复与发送」。'),
        TutorialStep('长按一条消息', '复制、编辑、重新生成、删除、朗读都在长按菜单里。'),
        TutorialStep('左右滑切换会话', '横向滑动切换相邻会话；上下滑只滚动消息，不会误切。'),
        TutorialStep('灵感按钮', '输入框右侧的灯泡让 AI 给几句能直接发出的回复，点中即发送。'),
        TutorialStep('图片与语音', '加号里可以发图（先做图片理解再交给模型），也可以让角色念出来。'),
        TutorialStep('右侧「角色速调」', '顶栏的滑杆按钮打开右边抽屉：改人设、加作者注、开关朗读、换音色、切角色思考，改完下一句就生效。'),
        TutorialStep('剧情摘要', '会话变长变慢时，用顶部菜单的「剧情摘要」把前文压成一段，省上下文也省额度。'),
      ],
    ),
    TutorialTopic(
      id: group,
      title: '群聊怎么用',
      summary: '加成员、点名、让角色互相接话',
      steps: <TutorialStep>[
        TutorialStep('先建群再加人', '群编辑页勾选角色，至少两位；每个角色保持自己的性格与说话方式。'),
        TutorialStep('点名才抢答', '想让某位角色回答，就在消息里带她的名字；没点名时由在场角色自然接话。'),
        TutorialStep('角色之间会互评', '群模式会让角色互相接话、吐槽、补充，不用你一条条催。'),
        TutorialStep('成员名册', '每轮都会把在场角色的人设精简版发给他们，所以她们知道彼此与你的关系。'),
        TutorialStep('退群不影响单聊', '群里的对话和单人会话各自独立，退出群聊不会删掉私聊记录。'),
      ],
    ),
    TutorialTopic(
      id: moments,
      title: '朋友圈怎么用',
      summary: '发动态、配图、筛选、置顶、每日自动一条',
      steps: <TutorialStep>[
        TutorialStep('发一条', '右上角写动态：选角色、写内容、可选配图，发出后角色会来点赞评论。'),
        TutorialStep('按角色筛选', '顶部作者条左右滑，点某个名字只看她的动态。'),
        TutorialStep('置顶与配图', '卡片右上角「…」里可以置顶、换图、删除。'),
        TutorialStep('每天自动一条', '同一个「…」菜单里打开「每天自动一条」，每天随机两位在场角色各发一条。'),
        TutorialStep('点赞与评论', '点角色头像看她的动态；评论会按角色性格回你。'),
      ],
    ),
    TutorialTopic(
      id: taEdit,
      title: '角色卡怎么填',
      summary: '人设、开场、立绘、语气、作者注',
      steps: <TutorialStep>[
        TutorialStep('人设是根', '人设写性格、经历、说话习惯；越具体越稳，别只写「温柔」。'),
        TutorialStep('开场白', '第一句由角色说出，定调子；写两三句就够，别提前把剧情演完。'),
        TutorialStep('立绘与背景', '上传竖图当角色背景，聊天页背景会优先用角色卡这张。'),
        TutorialStep('语气风格', '控制句长、口头禅、称呼；和设置里的提示词策略叠加生效。'),
        TutorialStep('作者注', '长会话里定期提醒角色「保持人设」，防止演着演着跑偏。'),
      ],
    ),
    TutorialTopic(
      id: world,
      title: '世界卡怎么用',
      summary: '世界观条目与绑定',
      steps: <TutorialStep>[
        TutorialStep('先建世界', '写世界观总述：时代、规则、地点。'),
        TutorialStep('加条目', '把人物、组织、地点拆成条目，角色会按需引用。'),
        TutorialStep('绑定会话', '在世界卡里绑定会话或角色，才会注入到提示词。'),
      ],
    ),
    TutorialTopic(
      id: aiSetup,
      title: 'AI 接入怎么填',
      summary: '地址、密钥、模型、图片理解',
      steps: <TutorialStep>[
        TutorialStep('先填主模型', '接口地址填到 /v1 为止，粘 API Key，选或手填模型名，点「测试连接」。'),
        TutorialStep('图片理解可选', '同页下方是视觉模型；模型自己就能看图的，打开「直接发图」省一次调用。'),
        TutorialStep('纯文本模型', '不能看图的模型走间接链路：图片先被视觉模型描述成文字，再喂给聊天模型。'),
        TutorialStep('多个配置', '高级里可以存多套服务商，切换不用重填。'),
      ],
    ),
    TutorialTopic(
      id: tts,
      title: '语音怎么用',
      summary: '引擎、协议、音色、缓存',
      steps: <TutorialStep>[
        TutorialStep('选引擎', '云端语音需要先填地址与密钥，再点「试听」。'),
        TutorialStep('选协议', 'Breeze 自有协议和 OpenAI 兼容（/audio/speech）二选一，填错会 404。'),
        TutorialStep('选音色', '试听列表里挑一个，长句会自动分段合成。'),
        TutorialStep('清缓存', '合成过的句子会缓存，占空间时在语音设置里清。'),
      ],
    ),
    TutorialTopic(
      id: backup,
      title: '备份与还原',
      summary: '导出、导入、别把数据弄丢',
      steps: <TutorialStep>[
        TutorialStep('先导出一次', '「导出备份」生成一个文件，存到网盘或电脑。'),
        TutorialStep('换手机', '新机装好后先「导入备份」，再填密钥。'),
        TutorialStep('密钥不在备份里', 'API Key 出于安全不写进备份，换机后重新填一次。'),
      ],
    ),
    TutorialTopic(
      id: settings,
      title: '设置页怎么找东西',
      summary: '搜索与分组',
      steps: <TutorialStep>[
        TutorialStep('先搜再翻', '顶部搜索框打两个字就能跳到对应设置，不用一层层翻。'),
        TutorialStep('分组顺序', 'AI 接入 → 对话风格 → 记忆与上下文 → 角色语音 → 界面与显示 → 数据与安全 → 社区 → 关于。'),
      ],
    ),
  ];
}

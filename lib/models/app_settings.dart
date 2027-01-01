import '../utils/conversation_sort.dart';
import '../utils/message_processor.dart';
import 'llm_model_config.dart';
import 'llm_provider_config.dart';
import 'prompt_strategy.dart';
import 'quick_reply.dart';

/// 底部提示（SnackBar）的默认停留时长（毫秒）。
///
/// 1 秒读不完一句中文提示，短于 2~4 秒的提示等于没提示（审计 3.5 / 4.3）。
/// 这里是**默认值的唯一来源**：AppSettings.empty()、fromJson 兜底、
/// SettingsService 读盘兜底、以及「清空数据」后的重置都引用它。
/// 注意 utils/ui_feedback.dart 的 kDefaultSnackDuration 必须与它一致
/// （那边是 UI 侧兜底，不反向依赖模型层）。
const int kDefaultSnackDurationMs = 4000;

class AppSettings {
  const AppSettings({
    required this.provider,
    required this.themeMode,
    this.fontFamilyMode = 'system',
    this.chatInputStyle = 'capsule',
    this.enableCommunity = true,
    this.freeImageCrop = false,
    required this.baseUrl,
    required this.apiKey,
    required this.selectedModel,
    required this.completedOobe,
    required this.autoSummaryPrompt,
    required this.summaryTurnInterval,
    this.summaryWordThreshold = 6000,
    this.requestTimeoutSeconds = 20,
    required this.retrySequential,
    required this.inspirationIncludeSummary,
    required this.promptStrategy,
    required this.requireAuthForArchive,
    required this.requireAuthForApp,
    required this.developerOptionsUnlocked,
    required this.requireNameToDelete,
    required this.allowDeleteMessage,
    required this.autoBackup,
    this.splashAnimation = 'logoDraw',
    this.autoOpenLastChat = false,
    this.unboundedModelList = false,
    this.fontSizeStep = 0,
    required this.showBottomNav,
    this.showExitToMainApp = true,
    required this.chatQuickSidebar,
    required this.chatQuickSidebarCollapsed,
    required this.chatSwipeSwitch,
    this.updateCheckEnabled = true,
    this.showTokenDashboard = false,
    this.enableForking = false,
    this.storyTimeEnabled = false,
    this.enableCommandMacros = true,
    this.enableRegexReplacement = true,
    this.regexRules = const <RegexRule>[],
    required this.appIcon,
    required this.snackDurationMs,
    required this.accentMode,
    this.customAccentColor,
    required this.ttsEnabled,
    this.ttsGlobalSeed,
    this.ttsQuoteOnly = true,
    this.showParenButton = true,
    this.showUploadButton = true,
    this.showMessageAvatar = true,
    this.showMessageRetry = true,
    this.showMessageCopy = true,
    this.showMessageContinue = true,
    this.enterToSend = true,
    this.bgmVolume = 50,
    this.bgmSizeLimitUnlocked = false,
    required this.chatMaskStrength,
    this.chatBubbleOpacity = 100,
    this.halfScreenChat = false,
    bool dynamicHalfScreen = false,
    this.maxContextMessages = 120,
    this.maxContextTokens = 8000,
    this.temperature = 0.7,
    this.frequencyPenalty = 0.0,
    this.presencePenalty = 0.0,
    this.topP = 1.0,
    this.topK = 0.0,
    this.minP = 0.0,
    this.repetitionPenalty = 1.0,
    this.repetitionPenaltySlope = 0.0,
    this.loreStickyRounds = 3,
    this.loreMaxEntries = 8,
    this.loreBudgetTokens = 0,
    this.quickReplies = const <QuickReply>[],
    this.deepseekThinkingEnabled = true,
    this.deepseekThinkingEffort = 'high',
    bool simpleModelMode = true,
    this.activeModelId = LlmModelConfig.defaultId,
    this.providers = const <LlmProviderConfig>[],
    this.models = const <LlmModelConfig>[],
    this.conversationSortMode = kDefaultConversationSortMode,
  })  : _dynamicHalfScreen = dynamicHalfScreen,
        _simpleModelMode = simpleModelMode;

  factory AppSettings.empty() {
    return AppSettings(
      provider: LlmProviderConfig.defaultProviderType,
      themeMode: 'system',
      baseUrl: '',
      apiKey: '',
      selectedModel: '',
      completedOobe: false,
      autoSummaryPrompt: true,
      summaryTurnInterval: 200,
      summaryWordThreshold: 6000,
      requestTimeoutSeconds: 20,
      retrySequential: false,
      inspirationIncludeSummary: false,
      promptStrategy: PromptStrategy.defaults(),
      requireAuthForArchive: false,
      requireAuthForApp: false,
    developerOptionsUnlocked: false,
      requireNameToDelete: true,
      allowDeleteMessage: false,
      autoBackup: true,
      splashAnimation: 'logoDraw',
      autoOpenLastChat: false,
      unboundedModelList: false,
      fontSizeStep: 0,
      showBottomNav: true,
      showExitToMainApp: true,
      chatQuickSidebar: true,
      chatQuickSidebarCollapsed: false,
      chatSwipeSwitch: true,
      showTokenDashboard: false,
      enableForking: false,
      storyTimeEnabled: false,
      enableCommandMacros: true,
      enableRegexReplacement: true,
      regexRules: <RegexRule>[],
      appIcon: 'default',
      snackDurationMs: kDefaultSnackDurationMs,
      accentMode: 'auto',
      customAccentColor: null,
      ttsEnabled: false,
      ttsGlobalSeed: null,
      ttsQuoteOnly: true,
      showParenButton: true,
      showUploadButton: true,
      showMessageAvatar: true,
      showMessageRetry: true,
      showMessageCopy: true,
      showMessageContinue: true,
      enterToSend: true,
      bgmVolume: 50,
      bgmSizeLimitUnlocked: false,
      chatMaskStrength: 75,
      chatBubbleOpacity: 100,
      halfScreenChat: false,
      dynamicHalfScreen: false,
      maxContextMessages: 120,
      maxContextTokens: 8000,
      temperature: 0.7,
      frequencyPenalty: 0.0,
      presencePenalty: 0.0,
      topP: 1.0,
      topK: 0.0,
      minP: 0.0,
      repetitionPenalty: 1.0,
      repetitionPenaltySlope: 0.0,
      loreStickyRounds: 3,
      loreMaxEntries: 8,
      loreBudgetTokens: 0,
      quickReplies: const <QuickReply>[],
      deepseekThinkingEnabled: true,
      deepseekThinkingEffort: 'high',
      simpleModelMode: true,
      conversationSortMode: kDefaultConversationSortMode,
      activeModelId: LlmModelConfig.defaultId,
      providers: <LlmProviderConfig>[LlmProviderConfig.defaultConfig()],
      models: <LlmModelConfig>[LlmModelConfig.defaultConfig()],
    );
  }

  final String provider;
  final String themeMode;

  /// 字体模式：`'system'`（跟随系统字体，默认）或 `'sourcehan'`（内置思源黑体）。
  ///
  /// 手机主题引擎会改写系统字体，内置字体曾经把它整块盖掉 —— 用户自己挑的
  /// 字体失效。所以默认跟随系统，想要「中英混排不跳字体」的用户可以切到
  /// 思源黑体（见 [AppFont]，实际映射在 `AppFont.familyFor`）。
  final String fontFamilyMode;

  /// 聊天底部输入栏样式：`'capsule'`（胶囊输入岛，默认）或 `'classic'`（0.2.0 旧样式）。
  ///
  /// 胶囊把输入框与按钮包在同一个圆角容器里；旧样式是 0.2.0 那套
  /// 「下划线输入框 + 框外独立图标按钮」。两种都保留，用户自己挑。
  final String chatInputStyle;

  /// 是否启用「社区」（内嵌的 DNAISLAND）。
  ///
  /// 关闭后底部导航栏、侧边栏与横向滑动顺序里都不再出现社区，且**不做**
  /// 社区的启动预热（不读站点配置、不拉推荐），一切当作没有这个功能。
  final bool enableCommunity;

  /// 是否开启「自由剪图」：开启后**所有图片编辑器**的裁剪比例限制一律失效
  /// （角色卡形象、TA 形象、社区头像），想剪成什么比例就剪什么比例。默认关闭。
  ///
  /// 由「高级 → 命令」输入 `freeimage` 打开设置页切换。裁剪层通过
  /// `FreeImageCrop.bind` 读这里，不存副本（见 lib/widgets/card_crop_page.dart）。
  final bool freeImageCrop;

  final String baseUrl;
  final String apiKey;
  final String selectedModel;
  final bool completedOobe;

  /// 已经释放过的预置清单版本号（0 = 从未释放）。
  ///
  /// 用版本号而不是布尔：清单里的卡换了内容，版本 +1，下次启动/完成引导时
  /// 会补释放缺的那几张 —— 布尔标记会让「换卡」永远不生效（踩过）。
  /// 同 id 的卡仍然跳过，不会覆盖用户改过的内容。
  final bool autoSummaryPrompt;
  final int summaryTurnInterval;

  /// 距上次摘要后新增内容的字符数阈值（0 表示禁用），用于按词数触发摘要，
  /// 与 [summaryTurnInterval] 的消息数触发构成「双触发」。默认 6000。
  final int summaryWordThreshold;

  /// 单次补全请求的超时秒数（默认 20，范围 5–600）。
  ///
  /// 语义随调用方式不同：
  /// * **非流式**（剧情摘要 / 灵感 / 重说）是**总时长上限** —— 模型思考超过这个秒数就会
  ///   直接失败并报 `TimeoutException`；
  /// * **流式**（正常发消息）只守护到「响应头到达」为止，之后由空闲看门狗看护
  ///   （取值不小于 120 秒）。
  ///
  /// 带思考的模型（reasoning）思考 20 秒以上很常见，所以这个值需要能调大。
  final int requestTimeoutSeconds;
  final bool retrySequential;
  final bool inspirationIncludeSummary;
  final PromptStrategy promptStrategy;
  final bool requireAuthForArchive;
  final bool requireAuthForApp;

  /// 是否已解锁「开发者选项」（在关于页连点版本号 10 次）。
  ///
  /// 默认关闭：开发者选项里有命令控制台与「清空全部数据」这类操作，
  /// 不该让普通用户顺手点进去。解锁状态跟着设置一起存/备份。
  final bool developerOptionsUnlocked;

  /// 删除前是否强制输入完整名称。
  /// 开启时：输入对应名称（角色名 / 世界名 / 对话角色名 / 群成员名）→ 5 秒滚动确认（可反悔）。
  /// 关闭时：改为长按右下角按钮 5 秒删除（滚动同步进行）。对四类可归档实体统一生效。
  final bool requireNameToDelete;

  /// 是否允许在聊天页删除单条对话消息（长按/右键菜单显示「删除本条」）。
  final bool allowDeleteMessage;

  /// 是否开启每日自动备份（默认开启）。开启后每天首次进入应用时在软件外部
  /// 静默生成一份全量备份，保留最近 5 天，全程无提示。
  final bool autoBackup;

  /// 是否播放启动开屏动画。
  /// 开场动画 id（见 `pages/splash/splash_animations.dart` 的 kSplashAnimations）。
  ///
  /// 存 id 而不是布尔：换一种动画不需要改数据结构和迁移。未知 id 会回退到默认。
  final String splashAnimation;

  /// 兼容旧调用点：是否要播开场动画（`none` = 关）。
  bool get showSplashAnimation => splashAnimation != 'none';

  /// 打开应用时是否**自动回到上一次打开的那场会话**（续玩型）。
  ///
  /// 默认关闭：这个动作会打断「开应用去干别的事」的场景，交给用户自己开。
  ///
  /// 它只控制**启动时自动跳转**这一件事。指针（上次会话 id）总是记录，
  /// 关掉的人将来也能用别的入口消费它（比如「我家」顶部的继续条）。
  final bool autoOpenLastChat;

  /// 模型选择组件里的列表是否**不封顶**（高度随模型数量增长）。
  ///
  /// 关闭（默认）时列表限高 240px、内部滚动 —— 模型选择区始终是页面里
  /// 一小块，不会把下面的设置顶到屏幕外。
  /// 打开后列表完整铺开、由整页滚动：模型多的时候不用在一个小窗口里翻。
  final bool unboundedModelList;

  /// 全局字号档位（0 = 跟随系统，1..5 从最小到最大）。
  ///
  /// 取值语义见 AppFontScale。这里刻意存**档位序号**而不是倍率：
  /// 倍率表将来可能调整，档位名（小/标准/大）才是用户签下的约。
  final int fontSizeStep;

  /// 是否在启动时自动检查更新。默认开启。
  ///
  /// 关闭后启动不再请求 GitHub API;「关于」页的手动「检查更新」不受影响。
  final bool updateCheckEnabled;

  /// 是否在主页等页面底部显示「主页 / 群聊 / 我家 / 世界」导航栏。默认关闭。
  final bool showBottomNav;

  /// 是否在「社区」顶栏右上角显示「返回主应用」。**默认开启**。
  ///
  /// 关掉后顶栏和侧边栏都不再出现该入口 —— 社区是主项目里的一个全屏栏目，
  /// 没有主项目的底栏/抽屉，退出就只能靠横向滑动或系统返回。
  final bool showExitToMainApp;

  /// 横屏宽窗口的聊天页是否显示「快速切换侧栏」。
  final bool chatQuickSidebar;

  /// 快速切换侧栏是否处于收起状态(记住用户上次的选择)。
  final bool chatQuickSidebarCollapsed;

  /// 聊天页左右滑动是否切换角色(默认开)。
  final bool chatSwipeSwitch;

  /// 是否在聊天界面显示上下文 Token 实时仪表盘（当前上下文占用 vs 预算）。
  /// 默认关闭，可在「外观与体验」中开启。
  final bool showTokenDashboard;

  /// 是否启用「从此处分叉」功能。开启后，在聊天页右键对方的气泡会显示
  /// 「从此处分叉」入口，可将该处之后的内容另起一个新会话继续。
  /// 默认关闭，可在「对话与策略」中开启。
  final bool enableForking;

  /// 剧情时间：会话级的虚构时钟，让角色知道「现在几点」。
  ///
  /// **默认关闭**。这是「上次的选择」的持久化落点：新会话没有自己的
  /// 覆盖值（`Conversation.storyTimeEnabled == null`）时就用这个开关，
  /// 所以上次开了新会话就默认开，上次关了默认关。
  /// 会话设定里可以单独覆盖（见 `Conversation.storyTimeEnabled`）。
  final bool storyTimeEnabled;

  /// 是否启用命令宏（{{char}}/{{user}}/{{roll}}/{{random}} 等）。默认启用，可禁用。
  final bool enableCommandMacros;

  /// 是否启用正则替换。默认启用，可禁用。
  final bool enableRegexReplacement;

  /// 正则替换规则列表。
  final List<RegexRule> regexRules;

  final String appIcon;
  final int snackDurationMs;


  /// 强调色（莫奈取色）模式：'auto' 跟随系统/角色卡；'custom' 使用自定义色。
  final String accentMode;

  /// 自定义强调色（ARGB 整数），仅当 [accentMode] 为 'custom' 时生效。
  final int? customAccentColor;


  /// 是否启用端侧语音合成（TTS）。
  final bool ttsEnabled;

  /// 全局 TTS seed：角色未单独设置 seed 时使用（保证音色稳定）。
  final int? ttsGlobalSeed;

  /// 合成时是否「引号内容优先」：开启时优先只读引号内的内容，
  /// 无引号内容则读全文；关闭时始终读全文。两者都永远排除括号内容。
  final bool ttsQuoteOnly;

  /// 聊天输入框旁是否显示「添加括号」按钮（点击在末尾追加（）并把光标置于中间）。
  final bool showParenButton;

  /// 聊天输入栏是否显示「上传文件」按钮。
  ///
  /// 默认开启；关掉后只是隐藏入口，已发送消息里的附件照常显示。
  final bool showUploadButton;

  /// 对方气泡左上角是否显示角色头像（配合 TTS 朗读按钮，群聊中用于区分发言者）。
  final bool showMessageAvatar;

  /// 对方气泡上是否显示「重说」快捷按钮（仅最近一条 AI 消息显示）。
  final bool showMessageRetry;

  /// 对方气泡上是否显示「复制」快捷按钮。
  final bool showMessageCopy;

  /// 对方气泡上是否显示「继续说」快捷按钮（仅最近一条 AI 消息显示）。
  final bool showMessageContinue;

  /// 回车键行为：true = 回车发送、Shift+回车换行；false = 回车换行、Shift+回车发送。
  final bool enterToSend;

  /// 角色卡背景音乐音量，范围 0~100。默认 50。
  final int bgmVolume;

  /// 是否解锁背景音乐的 10MB 大小上限（默认 false：超 10MB 拒收）。
  final bool bgmSizeLimitUnlocked;

  /// 聊天界面背景遮罩强度，范围 0~100。
  /// 0 表示完全不遮罩（背景完全透出），100 表示遮罩最强（背景几乎被盖住）。
  final int chatMaskStrength;

  /// 聊天消息气泡（对话框）不透明度，范围 0~100。
  /// 100 完全不透明（默认）；数值越小气泡越透明、背景透出越多。
  final int chatBubbleOpacity;

  /// 半屏聊天：开启后聊天记录只显示在页面下半部分，
  /// 上半部分留空以便查看背景，两者之间以渐变过渡衔接。
  final bool halfScreenChat;

  /// 半屏动态自适应滚动：向上翻看历史消息时自动展开为全屏，向下滑动或滚到底部时自动收敛回半屏。
  /// 旧名「滚动时自动全半屏」。
  ///
  /// 自动跟随滚动切换布局的行为已按审计删除（滚动不该改变界面结构）；
  /// 这个开关现在只决定**聊天顶栏是否显示「展开为全屏」按钮**。
  /// key 名称保留是为了不丢老用户的持久化值。
  final bool? _dynamicHalfScreen;
  bool get dynamicHalfScreen => _dynamicHalfScreen ?? false;

  /// 单次请求最多携带的历史消息条数（含用户与AI），0 表示不限制。
  /// 用于防止长对话超出模型上下文窗口导致模型退化（复读、答非所问）。
  final int maxContextMessages;

  /// 单次请求历史消息的 token 预算（精确逐条裁剪），0 表示不限制。
  /// 用当前模型的 tokenizer 估算，从最新往最老逐条累积，超出即裁掉更早消息。
  final int maxContextTokens;

  /// 采样温度。值越高越随机，越低越确定。默认 0.7。
  final double temperature;

  /// 频率惩罚（frequency_penalty）。越大越抑制重复出现过的词语，缓解复读。0~2。
  final double frequencyPenalty;

  /// 存在惩罚（presence_penalty）。越大越鼓励谈论新话题，缓解复读。0~2。
  final double presencePenalty;

  /// 核采样（top_p）：只从累积概率达到该阈值的词中采样。1.0 表示关闭。
  final double topP;

  /// Top-K 采样：只从概率最高的前 K 个词中采样。0 表示关闭。
  final double topK;

  /// 最小概率（min_p）：过滤掉概率低于「最高概率 × min_p」的词。0 表示关闭。
  final double minP;

  /// 重复惩罚（repetition_penalty）：对重复出现过的词施加惩罚。1.0 表示关闭。
  final double repetitionPenalty;

  /// 重复惩罚斜率（repetition_penalty_slope）：对最近重复词的额外加权。0 表示关闭。
  final double repetitionPenaltySlope;

  /// 世界词条 sticky 轮数：词条被激活后持续保留的轮数，0 表示禁用。
  final int loreStickyRounds;

  /// 世界词条注入条数上限：一次请求最多注入多少条命中词条，0 表示不限。
  final int loreMaxEntries;

  /// 世界词条注入 token 预算：命中词条描述累计 token 超过即裁剪，0 表示不限。
  final int loreBudgetTokens;

  /// 快速回复列表：聊天输入栏上方的一键发送按钮。支持宏与分组。
  final List<QuickReply> quickReplies;

  /// DeepSeek 思考模式开关（仅 DeepSeek 服务商生效）。
  /// 开启时请求携带 `{"thinking": {"type": "enabled"}}`，关闭时携带 `disabled`。
  /// 默认开启（与 DeepSeek 官方默认行为一致）。
  final bool deepseekThinkingEnabled;

  /// DeepSeek 思考强度：'low' / 'high' / 'max'（仅 DeepSeek 服务商生效）。
  /// 通过请求的 `reasoning_effort` 字段传递，默认 'high'。
  final String deepseekThinkingEffort;

  /// 简易模式开关（新手模式）：true 时仅展示原版单页面表单并操作默认实体；false 时展示多服务商与多模型列表。
  final bool? _simpleModelMode;
  bool get simpleModelMode => _simpleModelMode ?? true;

  /// 会话列表的排序方式。默认「最近更新，新的在上」。
  ///
  /// 存的是枚举名的字符串（`recentFirst` / `recentLast` / `manual`），由
  /// `SettingsService._writeSpec` 按 text 写入。读的时候走
  /// `conversationSortModeFromName`，未知值退回默认，不抛错。
  final ConversationSortMode conversationSortMode;

  /// 当前激活生效的模型 ID（默认指向 DNAAPP.MODELSETTING.MODEL.DEFAULT）。
  final String activeModelId;

  /// 服务商配置列表。
  final List<LlmProviderConfig> providers;

  /// 模型配置列表。
  final List<LlmModelConfig> models;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'provider': provider,
      'themeMode': themeMode,
      'fontFamilyMode': fontFamilyMode,
      'chatInputStyle': chatInputStyle,
      'enableCommunity': enableCommunity,
      'freeImageCrop': freeImageCrop,
      'baseUrl': baseUrl,
      'apiKey': apiKey,
      'selectedModel': selectedModel,
      'completedOobe': completedOobe,
      'autoSummaryPrompt': autoSummaryPrompt,
      'summaryTurnInterval': summaryTurnInterval,
      'summaryWordThreshold': summaryWordThreshold,
      'requestTimeoutSeconds': requestTimeoutSeconds,
      'retrySequential': retrySequential,
      'inspirationIncludeSummary': inspirationIncludeSummary,
      'promptStrategy': promptStrategy.toJson(),
      'requireAuthForArchive': requireAuthForArchive,
      'requireAuthForApp': requireAuthForApp,
      'developerOptionsUnlocked': developerOptionsUnlocked,
      'requireNameToDelete': requireNameToDelete,
      'allowDeleteMessage': allowDeleteMessage,
      'autoBackup': autoBackup,
      'splashAnimation': splashAnimation,
      'autoOpenLastChat': autoOpenLastChat,
      'unboundedModelList': unboundedModelList,
      'fontSizeStep': fontSizeStep,
      'updateCheckEnabled': updateCheckEnabled,
      'showBottomNav': showBottomNav,
      'showExitToMainApp': showExitToMainApp,
      'chatQuickSidebar': chatQuickSidebar,
      'chatQuickSidebarCollapsed': chatQuickSidebarCollapsed,
      'chatSwipeSwitch': chatSwipeSwitch,
      'showTokenDashboard': showTokenDashboard,
      'enableForking': enableForking,
      'storyTimeEnabled': storyTimeEnabled,
      'enableCommandMacros': enableCommandMacros,
      'enableRegexReplacement': enableRegexReplacement,
      'regexRules': regexRules.map((RegexRule r) => r.toJson()).toList(),
      'appIcon': appIcon,
      'snackDurationMs': snackDurationMs,
                'accentMode': accentMode,
      'customAccentColor': customAccentColor,
        'ttsEnabled': ttsEnabled,
      'ttsGlobalSeed': ttsGlobalSeed,
      'ttsQuoteOnly': ttsQuoteOnly,
      'showParenButton': showParenButton,
      'showUploadButton': showUploadButton,
      'showMessageAvatar': showMessageAvatar,
      'showMessageRetry': showMessageRetry,
      'showMessageCopy': showMessageCopy,
      'showMessageContinue': showMessageContinue,
      'enterToSend': enterToSend,
      'bgmVolume': bgmVolume,
      'bgmSizeLimitUnlocked': bgmSizeLimitUnlocked,
      'chatMaskStrength': chatMaskStrength,
      'chatBubbleOpacity': chatBubbleOpacity,
      'halfScreenChat': halfScreenChat,
      'dynamicHalfScreen': dynamicHalfScreen,
      'maxContextMessages': maxContextMessages,
      'maxContextTokens': maxContextTokens,
      'temperature': temperature,
      'frequencyPenalty': frequencyPenalty,
      'presencePenalty': presencePenalty,
      'topP': topP,
      'topK': topK,
      'minP': minP,
      'repetitionPenalty': repetitionPenalty,
      'repetitionPenaltySlope': repetitionPenaltySlope,
      'loreStickyRounds': loreStickyRounds,
      'loreMaxEntries': loreMaxEntries,
      'loreBudgetTokens': loreBudgetTokens,
      'quickReplies': quickReplies
          .map((QuickReply r) => r.toJson())
          .toList(),
      'deepseekThinkingEnabled': deepseekThinkingEnabled,
      'deepseekThinkingEffort': deepseekThinkingEffort,
      'simpleModelMode': simpleModelMode,
      'conversationSortMode': conversationSortMode.name,
      'activeModelId': activeModelId,
      'providers': providers.map((LlmProviderConfig p) => p.toJson()).toList(),
      'models': models.map((LlmModelConfig m) => m.toJson()).toList(),
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final PromptStrategy promptStrategy = json['promptStrategy'] is Map
        ? PromptStrategy.fromJson(
            (json['promptStrategy'] as Map).cast<String, dynamic>(),
          )
        : PromptStrategy.defaults();
    return AppSettings(
      provider:
          (json['provider'] as String?) ?? LlmProviderConfig.defaultProviderType,
      themeMode: (json['themeMode'] as String?) ?? 'system',
      fontFamilyMode: (json['fontFamilyMode'] as String?) ?? 'system',
      chatInputStyle: (json['chatInputStyle'] as String?) ?? 'capsule',
      enableCommunity: (json['enableCommunity'] as bool?) ?? true,
      freeImageCrop: (json['freeImageCrop'] as bool?) ?? false,
      baseUrl: (json['baseUrl'] as String?) ?? '',
      apiKey: (json['apiKey'] as String?) ?? '',
      selectedModel: (json['selectedModel'] as String?) ?? '',
      completedOobe: (json['completedOobe'] as bool?) ?? false,
      autoSummaryPrompt: (json['autoSummaryPrompt'] as bool?) ?? true,
      summaryTurnInterval: (json['summaryTurnInterval'] as int?) ?? 200,
      summaryWordThreshold: (json['summaryWordThreshold'] as int?) ?? 6000,
      requestTimeoutSeconds: (json['requestTimeoutSeconds'] as int?) ?? 20,
      retrySequential: (json['retrySequential'] as bool?) ?? false,
      inspirationIncludeSummary:
          (json['inspirationIncludeSummary'] as bool?) ?? false,
      promptStrategy: promptStrategy,
      requireAuthForArchive: (json['requireAuthForArchive'] as bool?) ?? false,
      requireAuthForApp: (json['requireAuthForApp'] as bool?) ?? false,
      developerOptionsUnlocked:
          (json['developerOptionsUnlocked'] as bool?) ?? false,
      requireNameToDelete: (json['requireNameToDelete'] as bool?) ?? true,
      allowDeleteMessage: (json['allowDeleteMessage'] as bool?) ?? false,
      autoBackup: (json['autoBackup'] as bool?) ?? true,
      splashAnimation:
          (json['splashAnimation'] as String?) ??
          ((json['showSplashAnimation'] as bool?) == false ? 'none' : 'logoDraw'),
      autoOpenLastChat: (json['autoOpenLastChat'] as bool?) ?? false,
      unboundedModelList: (json['unboundedModelList'] as bool?) ?? false,
      fontSizeStep: (json['fontSizeStep'] as int?) ?? 0,
      updateCheckEnabled: (json['updateCheckEnabled'] as bool?) ?? true,
      showBottomNav: (json['showBottomNav'] as bool?) ?? true,
      showExitToMainApp: (json['showExitToMainApp'] as bool?) ?? true,
      chatQuickSidebar: (json['chatQuickSidebar'] as bool?) ?? true,
      chatQuickSidebarCollapsed:
          (json['chatQuickSidebarCollapsed'] as bool?) ?? false,
      chatSwipeSwitch: (json['chatSwipeSwitch'] as bool?) ?? true,
      showTokenDashboard: (json['showTokenDashboard'] as bool?) ?? false,
      enableForking: (json['enableForking'] as bool?) ?? false,
      storyTimeEnabled: (json['storyTimeEnabled'] as bool?) ?? false,
      enableCommandMacros: (json['enableCommandMacros'] as bool?) ?? true,
      enableRegexReplacement: (json['enableRegexReplacement'] as bool?) ?? true,
      regexRules: (json['regexRules'] as List<dynamic>?)
              ?.map((dynamic e) =>
                  RegexRule.fromJson(e as Map<String, dynamic>))
              .toList() ??
          <RegexRule>[],
      appIcon: (json['appIcon'] as String?) ?? 'default',
      snackDurationMs:
          (json['snackDurationMs'] as int?) ?? kDefaultSnackDurationMs,
      accentMode: (json['accentMode'] as String?) ?? 'auto',
      customAccentColor: json['customAccentColor'] as int?,
      ttsEnabled: (json['ttsEnabled'] as bool?) ?? false,
      ttsGlobalSeed: json['ttsGlobalSeed'] as int?,
      ttsQuoteOnly: (json['ttsQuoteOnly'] as bool?) ?? true,
      showParenButton: (json['showParenButton'] as bool?) ?? true,
      showUploadButton: (json['showUploadButton'] as bool?) ?? true,
      showMessageAvatar: (json['showMessageAvatar'] as bool?) ?? true,
      showMessageRetry: (json['showMessageRetry'] as bool?) ?? true,
      showMessageCopy: (json['showMessageCopy'] as bool?) ?? true,
      showMessageContinue: (json['showMessageContinue'] as bool?) ?? true,
      enterToSend: (json['enterToSend'] as bool?) ?? true,
      bgmVolume: (json['bgmVolume'] as int?) ?? 50,
      bgmSizeLimitUnlocked: (json['bgmSizeLimitUnlocked'] as bool?) ?? false,
      chatMaskStrength: (json['chatMaskStrength'] as int?) ?? 75,
      chatBubbleOpacity: (json['chatBubbleOpacity'] as int?) ?? 100,
      halfScreenChat: (json['halfScreenChat'] as bool?) ?? false,
      dynamicHalfScreen: (json['dynamicHalfScreen'] as bool?) ?? false,
      maxContextMessages: (json['maxContextMessages'] as int?) ?? 120,
      maxContextTokens: (json['maxContextTokens'] as int?) ?? 8000,
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.7,
      frequencyPenalty: (json['frequencyPenalty'] as num?)?.toDouble() ?? 0.0,
      presencePenalty: (json['presencePenalty'] as num?)?.toDouble() ?? 0.0,
      topP: (json['topP'] as num?)?.toDouble() ?? 1.0,
      topK: (json['topK'] as num?)?.toDouble() ?? 0.0,
      minP: (json['minP'] as num?)?.toDouble() ?? 0.0,
      repetitionPenalty: (json['repetitionPenalty'] as num?)?.toDouble() ?? 1.0,
      repetitionPenaltySlope:
          (json['repetitionPenaltySlope'] as num?)?.toDouble() ?? 0.0,
      // 此前漏读 loreStickyRounds（toJson 写了、fromJson 不读），于是
      // 「从备份还原」会把「词条命中后持续几轮」重置成默认 3。补上，并由
      // test/settings_spec_test.dart 的「toJson/fromJson 往返完备」守住。
      loreStickyRounds: (json['loreStickyRounds'] as int?) ?? 3,
      loreMaxEntries: (json['loreMaxEntries'] as int?) ?? 8,
      loreBudgetTokens: (json['loreBudgetTokens'] as int?) ?? 0,
      quickReplies: (json['quickReplies'] as List?)
              ?.whereType<Map>()
              .map((Map r) =>
                  QuickReply.fromJson(r.cast<String, dynamic>()))
              .toList() ??
          const <QuickReply>[],
      deepseekThinkingEnabled:
          (json['deepseekThinkingEnabled'] as bool?) ?? true,
      deepseekThinkingEffort:
          (json['deepseekThinkingEffort'] as String?) ?? 'high',
      simpleModelMode: (json['simpleModelMode'] as bool?) ?? true,
      conversationSortMode: conversationSortModeFromName(
        json['conversationSortMode'] as String?,
      ),
      activeModelId:
          (json['activeModelId'] as String?) ?? LlmModelConfig.defaultId,
      providers: (json['providers'] as List<dynamic>?)
              ?.map((dynamic e) =>
                  LlmProviderConfig.fromJson(e as Map<String, dynamic>))
              .toList() ??
          <LlmProviderConfig>[
            LlmProviderConfig.defaultConfig(
              providerType: (json['provider'] as String?) ??
                  LlmProviderConfig.defaultProviderType,
              baseUrl: (json['baseUrl'] as String?) ?? '',
              apiKey: (json['apiKey'] as String?) ?? '',
            ),
          ],
      models: (json['models'] as List<dynamic>?)
              ?.map((dynamic e) =>
                  LlmModelConfig.fromJson(e as Map<String, dynamic>))
              .toList() ??
          <LlmModelConfig>[
            LlmModelConfig.defaultConfig(
              modelName: (json['selectedModel'] as String?) ?? '',
            ),
          ],
    );
  }

  AppSettings copyWith({
    String? provider,
    String? themeMode,
    String? fontFamilyMode,
    String? chatInputStyle,
    bool? enableCommunity,
    bool? freeImageCrop,
    String? baseUrl,
    String? apiKey,
    String? selectedModel,
    bool? completedOobe,
    bool? autoSummaryPrompt,
    int? summaryTurnInterval,
    int? summaryWordThreshold,
    int? requestTimeoutSeconds,
    bool? retrySequential,
    bool? inspirationIncludeSummary,
    PromptStrategy? promptStrategy,
    bool? requireAuthForArchive,
    bool? requireAuthForApp,
    bool? developerOptionsUnlocked,
    bool? requireNameToDelete,
    bool? allowDeleteMessage,
    bool? autoBackup,
    String? splashAnimation,
    bool? autoOpenLastChat,
    bool? unboundedModelList,
    int? fontSizeStep,
    bool? updateCheckEnabled,
    bool? showBottomNav,
    bool? showExitToMainApp,
    bool? chatQuickSidebar,
    bool? chatQuickSidebarCollapsed,
    bool? chatSwipeSwitch,
    bool? showTokenDashboard,
    bool? enableForking,
    bool? storyTimeEnabled,
    bool? enableCommandMacros,
    bool? enableRegexReplacement,
    List<RegexRule>? regexRules,
    String? appIcon,
    int? snackDurationMs,
    String? accentMode,
    int? customAccentColor,
    bool? ttsEnabled,
    int? ttsGlobalSeed,
    bool? ttsQuoteOnly,
    bool? showParenButton,
    bool? showUploadButton,
    bool? showMessageAvatar,
    bool? showMessageRetry,
    bool? showMessageCopy,
    bool? showMessageContinue,
    bool? enterToSend,
    int? bgmVolume,
    bool? bgmSizeLimitUnlocked,
    int? chatMaskStrength,
    int? chatBubbleOpacity,
    bool? halfScreenChat,
    bool? dynamicHalfScreen,
    int? maxContextMessages,
    int? maxContextTokens,
    double? temperature,
    double? frequencyPenalty,
    double? presencePenalty,
    double? topP,
    double? topK,
    double? minP,
    double? repetitionPenalty,
    double? repetitionPenaltySlope,
    int? loreStickyRounds,
    int? loreMaxEntries,
    int? loreBudgetTokens,
    List<QuickReply>? quickReplies,
    bool? deepseekThinkingEnabled,
    String? deepseekThinkingEffort,
    bool? simpleModelMode,
    ConversationSortMode? conversationSortMode,
    String? activeModelId,
    List<LlmProviderConfig>? providers,
    List<LlmModelConfig>? models,
  }) {
    return AppSettings(
      provider: provider ?? this.provider,
      themeMode: themeMode ?? this.themeMode,
      fontFamilyMode: fontFamilyMode ?? this.fontFamilyMode,
      chatInputStyle: chatInputStyle ?? this.chatInputStyle,
      enableCommunity: enableCommunity ?? this.enableCommunity,
      freeImageCrop: freeImageCrop ?? this.freeImageCrop,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      selectedModel: selectedModel ?? this.selectedModel,
      completedOobe: completedOobe ?? this.completedOobe,
      autoSummaryPrompt: autoSummaryPrompt ?? this.autoSummaryPrompt,
      summaryTurnInterval: summaryTurnInterval ?? this.summaryTurnInterval,
      summaryWordThreshold: summaryWordThreshold ?? this.summaryWordThreshold,
      requestTimeoutSeconds: requestTimeoutSeconds ?? this.requestTimeoutSeconds,
      retrySequential: retrySequential ?? this.retrySequential,
      inspirationIncludeSummary: inspirationIncludeSummary ?? this.inspirationIncludeSummary,
      promptStrategy: promptStrategy ?? this.promptStrategy,
      requireAuthForArchive: requireAuthForArchive ?? this.requireAuthForArchive,
      requireAuthForApp: requireAuthForApp ?? this.requireAuthForApp,
      developerOptionsUnlocked:
          developerOptionsUnlocked ?? this.developerOptionsUnlocked,
      requireNameToDelete: requireNameToDelete ?? this.requireNameToDelete,
      allowDeleteMessage: allowDeleteMessage ?? this.allowDeleteMessage,
      autoBackup: autoBackup ?? this.autoBackup,
      splashAnimation: splashAnimation ?? this.splashAnimation,
      autoOpenLastChat: autoOpenLastChat ?? this.autoOpenLastChat,
      unboundedModelList: unboundedModelList ?? this.unboundedModelList,
      fontSizeStep: fontSizeStep ?? this.fontSizeStep,
    updateCheckEnabled: updateCheckEnabled ?? this.updateCheckEnabled,
      showBottomNav: showBottomNav ?? this.showBottomNav,
      showExitToMainApp: showExitToMainApp ?? this.showExitToMainApp,
      chatQuickSidebar: chatQuickSidebar ?? this.chatQuickSidebar,
      chatQuickSidebarCollapsed:
          chatQuickSidebarCollapsed ?? this.chatQuickSidebarCollapsed,
      chatSwipeSwitch: chatSwipeSwitch ?? this.chatSwipeSwitch,
      showTokenDashboard: showTokenDashboard ?? this.showTokenDashboard,
      enableForking: enableForking ?? this.enableForking,
      storyTimeEnabled: storyTimeEnabled ?? this.storyTimeEnabled,
      enableCommandMacros: enableCommandMacros ?? this.enableCommandMacros,
      enableRegexReplacement:
          enableRegexReplacement ?? this.enableRegexReplacement,
      regexRules: regexRules ?? this.regexRules,
      appIcon: appIcon ?? this.appIcon,
      snackDurationMs: snackDurationMs ?? this.snackDurationMs,
      accentMode: accentMode ?? this.accentMode,
      customAccentColor: customAccentColor ?? this.customAccentColor,
      ttsEnabled: ttsEnabled ?? this.ttsEnabled,
      ttsGlobalSeed: ttsGlobalSeed ?? this.ttsGlobalSeed,
      ttsQuoteOnly: ttsQuoteOnly ?? this.ttsQuoteOnly,
      showParenButton: showParenButton ?? this.showParenButton,
      showUploadButton: showUploadButton ?? this.showUploadButton,
      showMessageAvatar: showMessageAvatar ?? this.showMessageAvatar,
      showMessageRetry: showMessageRetry ?? this.showMessageRetry,
      showMessageCopy: showMessageCopy ?? this.showMessageCopy,
      showMessageContinue: showMessageContinue ?? this.showMessageContinue,
      enterToSend: enterToSend ?? this.enterToSend,
      bgmVolume: bgmVolume ?? this.bgmVolume,
      bgmSizeLimitUnlocked: bgmSizeLimitUnlocked ?? this.bgmSizeLimitUnlocked,
      chatMaskStrength: chatMaskStrength ?? this.chatMaskStrength,
      chatBubbleOpacity: chatBubbleOpacity ?? this.chatBubbleOpacity,
      halfScreenChat: halfScreenChat ?? this.halfScreenChat,
      dynamicHalfScreen: dynamicHalfScreen ?? this.dynamicHalfScreen,
      maxContextMessages: maxContextMessages ?? this.maxContextMessages,
      maxContextTokens: maxContextTokens ?? this.maxContextTokens,
      temperature: temperature ?? this.temperature,
      frequencyPenalty: frequencyPenalty ?? this.frequencyPenalty,
      presencePenalty: presencePenalty ?? this.presencePenalty,
      topP: topP ?? this.topP,
      topK: topK ?? this.topK,
      minP: minP ?? this.minP,
      repetitionPenalty: repetitionPenalty ?? this.repetitionPenalty,
      repetitionPenaltySlope:
          repetitionPenaltySlope ?? this.repetitionPenaltySlope,
      loreStickyRounds: loreStickyRounds ?? this.loreStickyRounds,
      loreMaxEntries: loreMaxEntries ?? this.loreMaxEntries,
      loreBudgetTokens: loreBudgetTokens ?? this.loreBudgetTokens,
      quickReplies: quickReplies ?? this.quickReplies,
      deepseekThinkingEnabled:
          deepseekThinkingEnabled ?? this.deepseekThinkingEnabled,
      deepseekThinkingEffort:
          deepseekThinkingEffort ?? this.deepseekThinkingEffort,
      simpleModelMode: simpleModelMode ?? this.simpleModelMode,
      conversationSortMode:
          conversationSortMode ?? this.conversationSortMode,
      activeModelId: activeModelId ?? this.activeModelId,
      providers: providers ?? this.providers,
      models: models ?? this.models,
    );
  }

  /// 清空自定义强调色。
  ///
  /// copyWith 一律用 param ?? this.param 合并，**无法表达「置空」**：
  /// 传 null 等于「不修改」。而「切回自动取色」需要真的清掉自定义色，所以
  /// 单开一个语义明确的入口；写通道 app_settings_patch.dart 收到 null 时调这里。
  ///
  /// 这里借 fromJson 只为「保留其余 81 个字段、改 1 个」，
  /// 由 settings_spec_test 的往返测试保证它不会吃掉别的字段。
  AppSettings clearCustomAccentColor() => AppSettings.fromJson(
        <String, dynamic>{...toJson(), 'customAccentColor': null},
      );

  /// 清空 TTS 全局随机种子。理由同 [clearCustomAccentColor]。
  AppSettings clearTtsGlobalSeed() => AppSettings.fromJson(
        <String, dynamic>{...toJson(), 'ttsGlobalSeed': null},
      );
}

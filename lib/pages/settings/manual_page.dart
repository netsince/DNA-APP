import 'package:flutter/material.dart';

import 'package:dna/theme/tokens.dart';

/// 内置使用说明：与随包分发的「使用说明.txt」同源（1.2.34）。
///
/// 对测试可见（[kManualText]）：`test/manual_page_consistency_test.dart` 会拿它跟
/// `pubspec.yaml` 的版本对一遍，并校验章节序号连续 —— 免得下次改版只改了正文、
/// 标题/页脚/安装包文件名还留在旧版本上。
const String kManualText = r'''
DNA ULTRA 1.2.34 · 使用说明
========================================

一、这是什么
  在「与汝共奏 DNA」0.3.5 基础上做的定制版本，把「写得像、活得久、拿得走」三件事补齐：

  写作与角色
  · 提示词策略 v2：5 个预设（电影感/网文爽/乙女向/悬疑本/日常向）+ 6 条主轴
    + 20 多组高级细项，带冲突自动降级与「预览最终提示词」
  · 世界参与度三档：两人世界 / 有环境（默认）/ 世界活着——「世界活着」会注入
    「角色有自己的生活、不围着玩家转」的完整行为规则
  · 世界卡开放：新增「世界设定集」（常驻，每轮注入）与「常驻词条」
    （势力/地理/时代不用等关键词命中）
  · 剧情时间：会话级的虚构时钟，可自由设定/快速跳转，角色会自动知道「现在几点」
    每说一轮自动推进 1~30 分钟
  · 引入事件：一键插入旁白（下雨/敲门/停电/楼下争吵…），并让角色立刻接话
  · 记忆钉：把关键事实钉住，每轮都进上下文，不会被摘要冲掉
  · 多版本回复：重说时保留全部候选，气泡左右滑切换（带 2/3 指示）

  语音
  · 云端语音合成（直连 TTS 厂商接口，按角色匹配音色）
  · 桌面端用 Windows 自带 MCI 播放，不再需要 node 语音桥
  · 图片理解：可选填一个视觉模型（默认智谱 glm-4v-flash，免费），
    发图后角色会知道画面里有什么，并自动接话

  界面与性能
  · 液态玻璃界面：几何版 + Paint.shader 真折射版，画质可切「高/中/关」+ 强度滑杆
  · 性能模式：玻璃退化为纯色，老机器/低端机专用（内存占用大幅下降）
  · 18 套界面配色，可自定画布/玻璃底色
   · 开场动画：内置「心形 DNA」+ 4 段可选动画，点屏幕任意处跳过

  数据与安全
  · 导出 Markdown / EPUB（按 40 条一章，带目录）
  · 三种导出入口：JSON 备份（换机恢复用）/ Markdown / EPUB
  · API Key 落盘加密：Windows 用系统 DPAPI（换机器/换账号解不开）
  · 应用内更新：填一个更新地址即可检查、下载、安装

  体积
  · 已移除离线语音输入（sherpa-onnx 那 27MB 原生库），APK 从 71MB 降到 45.6MB


二、电脑版（Windows 10/11 64 位）
  1. 把「电脑版」整个文件夹放在任意位置。
  2. 双击「启动 DNA.cmd」直接启动 DNA\dna.exe。
  3. 若提示缺少 msvcp140.dll / vcruntime140.dll，装微软 VC++ 2015-2022 运行库
     （https://aka.ms/vs/17/release/vc_redist.x64.exe）。
  4. 语音播放用 Windows 自带 MCI（winmm），Win10/11 开箱即用。
  5. 首次启动较慢（约 4 秒，杀毒软件要扫 flutter_windows.dll），之后就快了。

  性能建议
  · 设置 → 界面与显示 → 性能模式：打开（老机器强烈建议）
  · 玻璃画质：高（真折射）/ 中（几何高光）/ 关（纯色），觉得花就往下调
  · 玻璃强度滑杆：0.5~1.5，影响折射位移与色散


三、注册语音 API 并填进 DNA（想做朗读才需要）
  DNA 本身不带语音引擎，朗读是调在线语音接口（默认 Breeze Blue）。
  没配 Key 也能聊天，只是点朗读没声音。

  1) 注册
     浏览器打开  https://breezeblue.ai
     点右上角 Log in / Start for free，用邮箱注册，不需要信用卡。

  2) 领免费额度
     免费版每天 400 credits，需要手动领（https://breezeblue.ai/pricing）。
     1 credit = 10 个字符，中文每字算 2 个字符 → 400 credits ≈ 2000 汉字/天。

  3) 创建 API Key
     https://breezeblue.ai/app/developer/api-keys → Create API key
     Key 形如 brz__xxxx，只显示一次，复制好。

  4) 填进 DNA
     设置 → 角色语音 → 云端语音合成
     · 语音 API 地址： https://api.breeze.blue
     · API Key：粘贴上面的 brz__ 串
     · 点「试听」确认出声

  5) 给角色配音色
     https://breezeblue.ai/voice-library 里挑音色，复制 voc_ 开头的 id，
     填到「角色音色」里（本包预设：比安卡 voc_848ke6mwrvdr、约克夏 voc_syfjjqbxm3vw、
     清宵 voc_75tab95bshbm、深思先生 voc_reys5un5t4ed）。

  6) 常见报错
     · 401 AUTH_REQUIRED：Key 错/被删/被禁用
     · 402 CREDIT_LIMIT：当天额度用完，去控制台领或充值
     · 403 FORBIDDEN：Key 没有该音色权限

  想换别的厂商：只要兼容 xi-api-key 头 + POST /v1/text-to-speech/{voice_id}?output_format=mp3
  就填它的接口根地址即可。


四、图片理解（让角色"看见"你发的图）
  1. 注册智谱开放平台 https://open.bigmodel.cn （手机号即可）
  2. 控制台 → API Keys → 新建，复制形如 xxxx.yyyy 的 Key
  3. DNA 里：设置 → 角色语音 → 图片理解
     · 启用
     · 接口地址： https://open.bigmodel.cn/api/paas/v4
     · 模型： glm-4v-flash（免费）
     · 填 Key → 点「测试连接」
  4. 之后发图：先由视觉模型写一句描述，再喂给聊天模型，角色就能接话

  说明：聊天模型（如 DeepSeek）本身不吃图片，这一步是「先描述、再对话」，
  描述会显示在图片下方并存进记录。换任何 OpenAI 兼容的多模态模型都能用。


五、提示词策略怎么用
  设置 → 记忆与上下文 → 提示词策略（也可在设置里搜「策略」）

  第一层：预设胶囊
    电影感 / 网文爽 / 乙女向 / 悬疑本 / 日常向 —— 点一下自动配好 20 多组细项，
    再点一次取消（细项不会丢）。

  第二层：六条主轴
    尺度（冲突/暴力/恐怖/亲密上限）、张力强度、关系速度、台词占比、
    描写浓度、字数。

  第三层：高级（折叠）
    视角人称、情绪基调、张力曲线、关系闸门、称呼系统、硬约束（禁用词/口癖/
    不得替用户行动）、感官六通道、场景时序 + 环境锚点、信息揭示、主动性、
    一致性锚点、排版、内容强度分项、叙事结构、冲突来源、语言密度/幽默/时代、
    物件焦点、用户扩写、收束钩子、群像 NPC、自定义字数、世界参与度。

  互相冲突的组合会自动降级并给一句解释（例：选了极简字数 + 高台词占比 →
  自动压到 60%）。右上角眼睛图标可预览「这套策略最终拼进系统提示的那一段」。

  想解决「每轮都绕回女主」：
    ① 世界参与度 → 世界活着
    ② 世界卡填「世界设定集」（势力/地理/时代/规矩）
    ③ 把「教廷、北境」这类编成词条并打开「常驻」
    ④ 必要时点「··· → 引入事件」把场景推出去


六、世界卡怎么填才"活"
  世界编辑器里现在有两层：

  · 世界背景（summary / description）：一句话/一段话概括，每轮都注入
  · 世界设定集（新增）：300-1500 字自由文本，每轮原样注入
    → 写势力关系、地理、时代、社会规则、常识禁忌
  · 词条（Lorebook）：
    - 默认「关键词命中才注入」：适合人物、物品这类"提到才出现"的东西
    - 打开「常驻」开关：适合势力、地理、时代这类"一直都在"的设定

  建议：设定集写"世界本来是什么样"，词条写"具体名词的解释"，常驻只给
  确实一直成立的东西，否则会挤占对话预算。


七、这一版做了什么（1.0.24 累计）
  · 玻璃界面：几何版 + Paint.shader 真折射版，画质三档 + 强度滑杆
  · 性能模式：玻璃退纯色，Private 内存从 1.95GB 降到 719MB
  · 导出：Markdown / EPUB，另有 JSON 备份
  · 记忆钉、多版本回复、剧情时间、引入事件
  · 发图片 + 视觉描述（GLM-4V 等）
  · 世界参与度三档 + 世界自转框架 + 世界设定集 + 常驻词条
  · API Key 落盘加密（Windows DPAPI）
  · 移除离线语音输入依赖：APK 71MB → 45.6MB
  · 消息列表加 RepaintBoundary；chat_page 拆出媒体/导出动作
  · 修复：手机端输入栏变黑/消失（shader 单位错误）、玻璃纹理崩溃、
    版本号显示不同步

  1.1.0（Glass 2.0）
  · 聊天页顶栏：角色头像 + 世界名/剧情时间副标题
  · 消息气泡圆角收紧（18/6），会话列表行显示最后一条消息、行距更紧凑
  · 内置配色从 6 套扩到 18 套（夜樱/薄荷/海盐蓝/赤铜/苔原/酒红/雾钢/极光/暮橙/鸢尾/暖砂/深青）
  · 桌面增强：Ctrl+Alt+D 从后台唤回窗口
  · 版号改为 1.x，与上游 0.3.x / 0.4.x 明确区分


  1.2.0 – 1.2.4
   · 开场动画：设置 → 界面与显示 → 开场动画，可选「心形 DNA（内置）」或「动画 1~4」
     （原生 1920 宽、q88、30fps），点屏幕任意处跳过
   · 安卓包名改为 com.netsince.dnaultra：可与旧版并存安装，存档各自独立

八、手机端
  · 安装包：安卓版\DNA ULTRA 1.2.34 (arm64).apk（仅 arm64，安卓 7.0+）
  · 与旧版共存：包名 com.netsince.dnaultra，可与旧版并存安装；存档各自独立、不共享
  · 语音：手机默认「直连厂商 API」，填 Key 即可；不再有离线语音输入
  · 性能：手机觉得卡就开「性能模式」，或把玻璃画质调到中


九、应用内更新
  设置 → 关于 → 应用内更新
  · 默认更新地址：https://panel.bianca-lfex.icu/pub （里面有 update.json；设置里可改）
  · 填更新地址（站点根目录，里面有 update.json）
  · 安卓比 versionCode，电脑比 version 字符串
  · update.json 格式：
    {
      "android": {"versionCode": 4124, "versionName": "1.0.24",
                  "url": "https://你的站点/update/xxx.apk", "notes": "说明"},
      "windows": {"version": "1.0.24",
                  "url": "https://你的站点/update/xxx-windows.zip", "notes": "说明"}
    }
  · 电脑包要求：解压后根目录或一层目录内即是 dna.exe
  · 主界面左下角有一颗更新按钮：有新版本时自己出现，点一下开始下载，
    按钮上实时显示百分比与网速，下完点「安装」直接调系统安装器；
    长按看更新说明；切页面、进聊天都不会丢进度（「这次不提醒」可收起）


十、内容尺度（成人向）
  · 默认已开「无限制写作」：设置 → 记忆与上下文 → 提示词策略 → 高级 →
    内容强度 → 无限制写作（开着就是"按你写的推进直接写，不淡出、不拒绝、不说教"）。
  · 参与人员固定为两位：你（我）与 roko。不写第三人、不写围观、不写多人；
    称谓只认 roko，不改名不换人。
  · 「内容强度」下面新增「成人向尺度」，四档：关闭 / 前戏 / 直白（默认）/ 重口。
    直白档写全流程、性器与体液直呼其名；重口档另加调教、束缚、道具、多人、痛感；
    前戏档只写到临界点、不写插入。改完从下一轮回复生效。
  · 内容强度里的「亲密」默认 5/5；调到 4 以上时系统提示会明确要求"直接写，
    不转场、不省略、不自审"，只有你要求跳过才留白。
  · 如果角色仍然回避、跳段、写"一夜过去"，八成不是你设置的问题，是模型自身
    的安全对齐在拒绝。DeepSeek 官方模型（deepseek-chat / deepseek-flash）
    对露骨内容会拒答或自我审查——这是模型侧行为，App 改不了。
  · 解决办法：换一个不做内容审查的模型，把「接口地址 / 模型名 / Key」填成
    对应服务即可（OpenAI 兼容接口都行），例如：
      - OpenRouter 上不带审查的模型
      - 自建的本地模型（Ollama / vLLM，接口 http://127.0.0.1:11434/v1）
      - 其他第三方 OpenAI 兼容中转
  · 换模型后建议先在「设置 → AI 服务」点一次「测试连接」，再回聊天里试。

十一、注意
  · 本项目为第三方定制版，基于 nSPPL 许可；字体/图标许可见 LICENSE 文件
  · 聊天记录存在「文档」目录下的 .hive 文件，设置存在 %APPDATA%\com.netsince\dna
  · API Key 已加密存储（Windows DPAPI）。直接拷贝 prefs 到别的电脑会读不出 Key，
    换机请用「导出 JSON 备份」——备份里是明文，导入后会自动重新加密
  · 清理缓存不会删聊天记录；删角色/会话才会
  · 遇到崩溃：%TEMP%\dna_crash.log；启动耗时：设 DNA_STARTUP_TRACE=1

十二、1.2.9 – 1.2.34 又补了什么
  · 描写浓度滑杆修到 100%（原来最高只到 64%，分档表与分母对不上）
  · 内置使用说明：设置 → 关于 → 使用说明（可搜可跳目录）
  · 成人向尺度四档：关闭 / 前戏 / 直白 / 重口（默认直白）
  · 参与人员名单固定为 YG 与 ·roko，任何档位都不临时加人；重口档去掉多人
  · 版本与开源 → 项目参与人员名册精简为两位（终LFFX / Yang Borui）
  · 应用内更新默认指向 https://panel.bianca-lfex.icu/pub
  · 1.2.11：老安装里残留的更新地址（站点根、少了 /pub）会在读取时自动迁到
    /pub，并在取不到清单时兜底再试一次；「检查更新」会显示实际请求的地址
  · 1.2.12：社区角色卡支持删除 —— 详情页「⋯」与「我的角色卡」菜单里都能删自己
    发的卡，二次确认后撤回（服务端软删除，别人立即看不到了，自己仍能看到一条
    「已撤回」记录）。删除接口是新增的，旧服务端会返回 405，需要同步更新服务端
  · 1.2.13：主界面左下角的更新按钮 —— 有新版本自动出现，点一下开始下载，
    按钮上实时显示百分比与网速（MB/s），下完点「安装」直接唤起系统安装器；
    长按看更新说明，「这次不提醒」可收起；切栏目/进聊天不丢进度
  · 1.2.13：设置 → 关于 → 玻璃观感对照 —— WebView 内嵌的 CSS 液态玻璃演示
    （1.2.16 已移除：玻璃直接做进原生界面，不用再拿网页对照了）
  · 1.2.14：聊天页玻璃重做 —— 气泡填充降到白 5.5%（原 7.5%）、不透明度 58%
    （原 88%）；纯色背景时底下铺一层缓慢流动的光斑与斜射光带（选了立绘背景
    就不叠），玻璃终于有东西可糊；输入岛填充 95%→55%，背后的光能透进来
  · 1.2.14：玻璃 token 全局调整 —— 填充白 11%→7.5%、浮层 16%→11%、描边
    白 14%→18%；厚度感交给边缘与高光，不再靠填充堆出来
  · 1.2.15：聊天背景图可以自己换 —— 从相册选一张当聊天页背景，GIF 仍然动
  · 1.2.16：液态玻璃真套进原生界面 —— 应用外壳不再是两块纯色渐变，而是真正的
    背景层（自定义图或内置光斑），卡片、设置分组、会话行、底栏都调
    BackdropFilter 直接糊它；LiquidGlass 默认开启模糊，滚动时背后的颜色跟着走，
    边缘高光与厚度仍在。原来只有聊天页气泡吃背景，现在是全应用
  · 1.2.16：应用背景图 —— 设置 → 界面与显示 → 应用背景图，一张图全应用通用；
    「恢复默认」回内置光斑。旧的「聊天背景图」叫法与关于页两个 WebView 演示
    入口一起收掉了
  · 1.2.17：玻璃默认改「高透」，膜厚白 30%→18%；这一版把模糊也归零了，结果只剩
    一块灰板，玻璃味丢了。搜索框改成 body 顶部独立一条胶囊，不再跟标题叠两行
  · 1.2.18：玻璃管线按 CSS 的 backdrop-filter 对齐 —— 高透档恢复真模糊（sigma 8）
    配薄膜（白 8%），糊完再叠一层 saturate(1.08)+brightness(1.02) 色彩增益，顶部补
    1px 亮线、底部补内阴影做厚度。三档模糊：高透 8 / 标准 12 / 磨砂 20。这一版才
    接近浏览器里那套 CSS 液态玻璃
  · 1.2.19：侧边栏改成整块高透玻璃（原来底下垫的是不透明 surfaceContainerLow，
    玻璃叠多少层都像实心色块）；搜索行不再套两层玻璃，跟「首页/群聊」那些行
    同一个框；底部导航栏也换成液态玻璃板，顶部 22 圆角，模糊跟着质感档走
  · 1.2.20：把「一个胶囊里再套一个方框」彻底清掉 —— 侧栏搜索行原来同时有
    AppContainer 的外框（cardTheme 圆角 12 + 1px 描边）和 _glassShell 的玻璃，
    现在只留一层 999 胶囊；搜索页那圈方框来自全局 inputDecorationTheme 的
    填充 + 焦点态描边，这一栏单独摘掉，只剩胶囊玻璃
  · 1.2.21：应用内更新改成 8 段并发下载 —— 境外单条连接到 Cloudflare 只有
    160 KB/s 左右，切成 8 段同时下合计约 900 KB/s，75 MB 的包从 8 分钟降到
    1 分半；服务器不支持 Range 时自动退回单流
  · 1.2.21：聊天页背景回到「这张卡自己的立绘」—— 设置里的应用背景图不再
    盖掉角色卡，只在没立绘的卡上兜底；应用背景图按屏宽解码、顶部对齐，
    启动和滚动不再每帧重绘整张大图
  · 1.2.22：侧栏与封面跟随明暗主题取色 —— 亮色主题下侧栏文字原来是近白色，
    压在浅玻璃上基本看不见；现在暗色用白系、亮色用深墨系，封面那行英文小标、
    星点、LOGO 描边与下沿渐变也一起反色
  · 1.2.23：图片理解支持多厂商预设 —— 设置 → AI 服务 → 图片理解里可以直接选
    智谱 GLM-4V / GLM-4.5V、通义千问 qwen-vl-plus、火山豆包 vision、Gemini、
    OpenRouter 或自定义，选中自动填好接口地址与模型名；新增「描述提示词」可改
    （改的是发给视觉模型的那段话，不是聊天提示词）
  · 1.2.23：语音合成不再只认 Breeze —— 增加「OpenAI 兼容（/audio/speech）」
    协议，填到 /v1 为止就能接各家兼容接口（voice 用 alloy），老配置自动识别
  · 1.2.23：群聊每个智能体都拿到一份精简名册 —— 群成员各自的人设压到 180 字、
    标签与性别一起给，标明「你在扮演谁」，附四条相处规则（只知道公开人设、
    态度可不同、只写自己的台词、不复述别人的话），几张卡同台不再互相抢戏
  · 1.2.23：感官描写改成按配比分配笔墨 —— 原来只给一串权重数字，模型照样
    平均摊；现在换算成百分比，并要求每个感官细节落在具体的身体或物件上
    （温度、湿度、质地、压力），不写悬空的气味句，景物只当背景
  · 1.2.24：设置页整理 —— 「图片理解」从「角色语音」挪到「AI 接入」（它本来就是
    视觉模型，跟接口密钥是一家人），副标题改写成「视觉模型与描述提示词」；
    设置搜索里补上原来漏掉的「图片理解」与「使用说明」，搜「识图」「手册」也能找到
  · 1.2.24：会话列表加入场动画 —— 打开首页时列表依次淡入上移，一个会话只播一次，
    滚出屏幕再滚回来不会重播
  · 1.2.24：朋友圈 —— 我家右上角相册图标进去，点右上角星选几位角色、可填个主题，
    模型会给每人写一条日常动态（30–90 字，第一人称、带场景）；可以点赞、评论、
    长按删单条、右上角菜单清空。动态只存在本机，不上传
  · 1.2.25：朋友圈挪进底栏 —— 从「我家」右上角搬到主导航，主页/群聊/我家/朋友圈/
    世界/社区一格一格排过去，侧边栏和横向滑动也同步多一页，不用再翻两层
  · 1.2.26：上下文会自动压缩 —— 对话长到装不下时，不再把最早那批消息直接丢掉，
    而是先让模型把它们续写进剧情摘要，再一起带上；摘要里已经有的事不会重复丢。
    默认开启，聊天页右上角菜单里有「压缩上下文」可以手动压一次；
    设置 → 剧情摘要 → 「超出预算时自动压缩」关掉，就退回旧行为（只留最近窗口）
  · 1.2.26：字号与行高全部收进令牌 —— 之前散落在各页面的写死字号/行高/合成加粗
    清理干净，系统字号放大时不再有哪一段特别挤或者特别松
  · 1.2.27：消息与页面动效 —— 新消息淡入上移（同一批只播一次），页面切换改成淡入
    加轻微位移；群聊里的角色会互相接话、插话、互评，不用每句都对着你
  · 1.2.27：识图收尾 —— 新增智谱 GLM-5.5 预设；一次可选 4 张图，多张一起交给视觉
    模型写成一段描述；设置 → AI 接入把「用哪个 AI」和「图片理解」合成一张表单
  · 1.2.27：朋友圈能配图、按角色筛选、置顶，还能每天自动发一条；清理了端侧 TTS
    的死代码；应用内更新并发从 8 段提到 16 段，境外下载更快
  · 1.2.28：灵感列表选中即发出 —— 「使用」按钮改成「发送」，点一下直接把你选的那句
    话发出去，不再回填输入框等二次确认（发送前仍走命令宏与正则替换）
  · 1.2.29：新手教程 —— 需要自己动手的地方第一次进入时会自动弹出一张说明卡
    （聊天、群聊、朋友圈、角色卡、世界卡、AI 接入、语音、备份），可以「下一步」看完，
    也可以「跳过」；设置 → 关于 → 新手教程 里能随时重看任一主题，底部「重置全部提示」
    会把「已读过」清空，下次进各页面重新提示
  · 1.2.30：推荐角色卡 —— 首页右上角 ✨ 或新建会话页顶部「从推荐里挑一个」，
    直接翻社区里现成的角色卡：点开看人设与开场白，「装上并开始聊天」一步装进
    本地并建好会话，不用再去社区找、导出、导入；没登录会就地问账号密码，
    没配服务器会直接给「去设置」按钮
  · 1.2.31：修重影 —— 搜索、新建会话、推荐角色卡、新建群聊、新建身份、新建世界这些
    从图标/卡片「飞过来」的页面，落定后能透出上一页的文字，看着像两页叠在一起；
    现在这类页面自己在最底下补一层同款画布（渐变或你的背景图），不再穿透
  · 1.2.32：角色思考 —— 每轮回复之前，角色先在心里想 40–120 字（此刻的情绪、
    你这句话的真实意思、打算说几分真话、想做什么），再开口说正文。想的这段不进正文、
    也不进上下文，长按消息 →「查看思考」能看到；重启后仍然在。
    开关在 设置 → 对话风格 → 提示词策略 →「角色思考」，默认开
  · 1.2.33：聊天页右侧「角色速调」抽屉 —— 顶栏滑杆按钮打开，不用离开对话就能改：
    人设（多行）、作者注与注入间隔、朗读回复与「只念引号里的台词」、试听/换音色、
    角色思考开关。存盘走防抖，关抽屉时补写一次；改完下一轮提示词就换了
  · 1.2.34：六项新玩法 ——
    ① 长期记忆：角色记住你说过的事，每 6 条消息自动抽一次；抽屉 →「长期记忆」可看、可加、可删
    ② 群聊 @ 指定发言：输入栏「@」按钮或手打 @角色名，只让被点到的角色接话
    ③ AI 帮写角色卡：角色卡编辑页右上菜单 → AI 帮写，一句话设定生成名字/人设/开场白
    ④ 语音输入：安卓改用系统语音识别，输入栏麦克风说话转文字
    ⑤ 主动私聊：开启后空闲 3 小时以上，角色会在 8:00–23:00 主动发来一条消息
    ⑥ 导出聊天记录：抽屉 →「导出聊天记录（图片 / PDF）」，长图或 PDF 走系统分享

========================================
DNA ULTRA 1.2.34 · 2026-12-18
''';

class ManualPage extends StatefulWidget {
  const ManualPage({super.key});

  @override
  State<ManualPage> createState() => _ManualPageState();
}

class _ManualPageState extends State<ManualPage> {
  static final RegExp _heading = RegExp(r'^[一二三四五六七八九十]+、');

  late final List<_Section> _sections = _parse(kManualText);
  final ScrollController _scroll = ScrollController();
  final TextEditingController _query = TextEditingController();
  bool _searching = false;
  String _q = '';

  @override
  void dispose() {
    _scroll.dispose();
    _query.dispose();
    super.dispose();
  }

  List<_Section> _parse(String raw) {
    final List<_Section> out = <_Section>[];
    final List<String> pre = <String>[];
    String? title;
    List<String> buf = <String>[];

    void flush() {
      if (title == null) return;
      out.add(_Section(title, List<String>.from(buf)));
      buf = <String>[];
    }

    for (final String rawLine in raw.split('\n')) {
      final String line = rawLine.trimRight();
      final String t = line.trimLeft();
      if (_heading.hasMatch(t)) {
        if (title == null && pre.isNotEmpty) {
          out.add(_Section('快速上手', List<String>.from(pre)));
        }
        flush();
        title = t;
      } else if (line.trim().startsWith('=====')) {
        continue;
      } else if (title == null) {
        pre.add(line);
      } else {
        buf.add(line);
      }
    }
    flush();
    if (title == null && pre.isNotEmpty) out.add(_Section('快速上手', pre));
    return out;
  }

  List<_Section> get _visible {
    if (_q.isEmpty) return _sections;
    final String q = _q.toLowerCase();
    return _sections.where((_Section s) {
      if (s.title.toLowerCase().contains(q)) return true;
      for (final String l in s.lines) {
        if (l.toLowerCase().contains(q)) return true;
      }
      return false;
    }).toList();
  }

  void _jumpTo(_Section s) {
    final BuildContext? ctx = s.key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic, alignment: 0.02);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final List<_Section> list = _visible;

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _query,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '搜功能、关键词…',
                ),
                style: theme.textTheme.bodyLarge,
                onChanged: (String v) => setState(() => _q = v.trim()),
              )
            : const Text('使用说明'),
        actions: <Widget>[
          IconButton(
            tooltip: _searching ? '关闭搜索' : '搜索',
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () {
              setState(() {
                _searching = !_searching;
                if (!_searching) {
                  _query.clear();
                  _q = '';
                }
              });
            },
          ),
          IconButton(
            tooltip: '回到顶部',
            icon: const Icon(Icons.vertical_align_top_rounded),
            onPressed: () => _scroll.animateTo(0,
                duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic),
          ),
        ],
      ),
      floatingActionButton: list.length > 2
          ? FloatingActionButton.small(
              tooltip: '目录',
              onPressed: () => _showToc(context, list),
              child: const Icon(Icons.list_rounded),
            )
          : null,
      body: SafeArea(
        child: SelectionArea(
          child: list.isEmpty
              ? Center(
                  child: Text('没有匹配「$_q」的内容',
                      style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 96),
                  itemCount: list.length,
                  itemBuilder: (BuildContext context, int i) =>
                      _SectionCard(section: list[i], index: i, headingTest: _heading),
                ),
        ),
      ),
    );
  }

  void _showToc(BuildContext context, List<_Section> list) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext ctx) {
        final ThemeData t = Theme.of(ctx);
        return SafeArea(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: list.length,
            itemBuilder: (BuildContext c, int i) {
              final _Section s = list[i];
              return ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 13,
                  backgroundColor: t.colorScheme.primaryContainer,
                  child: Text('${i + 1}',
                      style: t.textTheme.labelSmall
                          ?.copyWith(color: t.colorScheme.onPrimaryContainer)),
                ),
                title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () {
                  Navigator.of(ctx).pop();
                  WidgetsBinding.instance.addPostFrameCallback((_) => _jumpTo(s));
                },
              );
            },
          ),
        );
      },
    );
  }
}

class _Section {
  _Section(this.title, this.lines);
  final String title;
  final List<String> lines;
  final GlobalKey key = GlobalKey();
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.section, required this.index, required this.headingTest});

  final _Section section;
  final int index;
  final RegExp headingTest;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final List<Widget> body = <Widget>[];
    for (final String raw in section.lines) {
      final String line = raw.trimRight();
      if (line.trim().isEmpty) {
        body.add(const SizedBox(height: 6));
        continue;
      }
      final String t = line.trimLeft();
      final int indent = line.length - t.length;
      if (t.startsWith('·')) {
        body.add(Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 7, right: 8),
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
                ),
              ),
              Expanded(
                child: Text(t.substring(1).trimLeft(),
                    style: theme.textTheme.bodyMedium
                    ?.copyWith(height: AppLineHeight.body)),
              ),
            ],
          ),
        ));
      } else if (t.startsWith('-') || indent >= 3) {
        body.add(Padding(
          padding: EdgeInsets.only(left: 14 + (indent >= 5 ? 10 : 0), top: 4),
          child: Text(t.startsWith('-') ? t.substring(1).trimLeft() : t,
              style: theme.textTheme.bodySmall
                  ?.copyWith(height: AppLineHeight.body, color: cs.onSurfaceVariant)),
        ));
      } else {
        body.add(Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(t,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(height: AppLineHeight.body)),
        ));
      }
    }

    return Container(
      key: section.key,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text('${index + 1}',
                    style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.primary, fontWeight: AppWeight.medium)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(section.title,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: AppWeight.medium)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...body,
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

/// 应用支持的界面语言。
///
/// **`MaterialApp.locale` 保持为 null**（三个 MaterialApp 都不设）：那样 Flutter
/// 会按系统语言在 [kSupportedLocales] 里挑，找不到就退回第一项 —— 这就是「跟随系统」。
///
/// 没有这份声明时，Flutter 只能拿到 `DefaultMaterialLocalizations`，它**只有英文**：
/// 表现就是长按文字弹出的「Cut / Copy / Select all」在中文系统上仍然是英文，
/// 中文界面里其它内建文案（返回提示、粘贴菜单、无障碍朗读标签等）同理。
const List<Locale> kSupportedLocales = <Locale>[
  Locale('zh'),
  Locale('en'),
];

/// 全局本地化委托（Material + Widgets + Cupertino 三件套）。
///
/// 直接用 `material_ui` 自带的这一份：它已经把三个委托打好了，
/// 缺任何一个，对应体系的文案都会退回英文默认值。
const List<LocalizationsDelegate<dynamic>> kLocalizationsDelegates =
    GlobalMaterialLocalizations.delegates;

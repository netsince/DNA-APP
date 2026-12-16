import 'package:dna/theme/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// 界面内建文案要跟随系统语言。
///
/// 工单：中文系统上长按文字，弹出的是 Cut / Copy / Share / Select all。
/// 根因是 MaterialApp 没声明 localizationsDelegates，Flutter 只能用
/// `DefaultMaterialLocalizations`（只有英文）。
///
/// 这里钉住三件事：
/// 1. 系统是中文 → 拿到中文按钮文案；
/// 2. 系统是英文 → 英文（不能被我们写死成中文）；
/// 3. 系统是不支持的语言 → 落回 supportedLocales 的第一项。
void main() {
  Future<MaterialLocalizations> pumpWithLocale(
    WidgetTester tester,
    Locale systemLocale,
  ) async {
    tester.platformDispatcher.localeTestValue = systemLocale;
    tester.platformDispatcher.localesTestValue = <Locale>[systemLocale];
    addTearDown(() {
      tester.platformDispatcher.clearLocaleTestValue();
      tester.platformDispatcher.clearLocalesTestValue();
    });

    late MaterialLocalizations localizations;
    await tester.pumpWidget(
      MaterialApp(
        // 刻意不设 locale：跟随系统。
        localizationsDelegates: kLocalizationsDelegates,
        supportedLocales: kSupportedLocales,
        home: Builder(
          builder: (BuildContext context) {
            localizations = MaterialLocalizations.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return localizations;
  }

  testWidgets('系统中文：长按菜单文案是中文', (WidgetTester tester) async {
    final MaterialLocalizations l = await pumpWithLocale(tester, const Locale('zh'));
    expect(l.cutButtonLabel, '剪切');
    expect(l.copyButtonLabel, '复制');
    expect(l.selectAllButtonLabel, '全选');
    expect(l.pasteButtonLabel, '粘贴');
  });

  testWidgets('系统中文（带地区）：同样落到中文', (WidgetTester tester) async {
    final MaterialLocalizations l =
        await pumpWithLocale(tester, const Locale('zh', 'CN'));
    expect(l.cutButtonLabel, '剪切');
  });

  testWidgets('系统英文：保持英文，不被写死成中文', (WidgetTester tester) async {
    final MaterialLocalizations l = await pumpWithLocale(tester, const Locale('en'));
    expect(l.cutButtonLabel, 'Cut');
    expect(l.copyButtonLabel, 'Copy');
  });

  testWidgets('系统是不支持的语言：落回 supportedLocales 第一项',
      (WidgetTester tester) async {
    final MaterialLocalizations l = await pumpWithLocale(tester, const Locale('fr'));
    expect(l.cutButtonLabel, '剪切');
  });

  test('委托里 Material / Widgets / Cupertino 三件都在', () {
    expect(kLocalizationsDelegates.length, greaterThanOrEqualTo(3));
  });
}

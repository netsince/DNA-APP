import 'package:dna/models/prompt_strategy.dart';
import 'package:dna/pages/settings/widgets/strategy_override_editor.dart';
import 'package:dna/widgets/fit_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// 角色卡 / 世界卡的「对话策略」文本项**必须能提交**。
///
/// 工单：用户在手机上填了对话策略，保存不了。核实下来是提交路径只有
/// `onSubmitted` 一条：手机点空白收键盘不触发，多行框回车是换行也不触发。
/// 这里把「什么操作必须算提交」钉死。
Finder label(String s) => find.byWidgetPredicate(
    (Widget w) => w is Text && w.data == s && w is! FitText);

Finder field(String labelText) => find.byWidgetPredicate(
    (Widget w) => w is TextField && w.decoration?.labelText == labelText);

String textIn(WidgetTester tester, String labelText) =>
    tester.widget<TextField>(field(labelText)).controller!.text;

void main() {
  late StrategyDetails? captured;
  late GlobalKey<StrategyOverrideEditorState> key;

  setUp(() {
    captured = null;
    key = GlobalKey<StrategyOverrideEditorState>();
  });

  /// 真实父级：onChanged 之后把新值传回编辑器（与 ta_editor_form 一致）。
  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (BuildContext ctx, StateSetter setSt) => ListView(
              children: <Widget>[
                StrategyOverrideEditor(
                  key: key,
                  scope: StrategyScope.character,
                  value: captured,
                  onChanged: (StrategyDetails? v) =>
                      setSt(() => captured = v),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('文本项提交', () {
    testWidgets('打完字不按回车不算提交，但一失焦就提交', (WidgetTester tester) async {
      await pump(tester);

      await tester.enterText(field('固定称呼（可选）'), '老师');
      await tester.pumpAndSettle();
      expect(captured?.addressValue, isNull, reason: '还没离开这个框');

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(captured?.addressValue, '老师', reason: '失焦必须算提交（手机收键盘走这条）');
    });

    testWidgets('打完字直接点别的选项：字不丢，两项都生效', (WidgetTester tester) async {
      await pump(tester);

      await tester.enterText(field('固定称呼（可选）'), '老师');
      await tester.pumpAndSettle();
      await tester.tap(label('第三人称'));
      await tester.pumpAndSettle();

      expect(captured?.addressValue, '老师', reason: '点别的选项前应先提交文本');
      expect(captured?.pov, Pov.third);
      expect(textIn(tester, '固定称呼（可选）'), '老师', reason: '输入框不该被回填清空');
    });

    testWidgets('多行框（口吻样本）回车不提交，失焦会提交', (WidgetTester tester) async {
      await pump(tester);

      await tester.enterText(field('口吻样本（可选）'), '我不会走的。');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.newline);
      await tester.pumpAndSettle();
      expect(captured?.anchorVoiceSample, isNull, reason: '多行框回车只是换行');

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(captured?.anchorVoiceSample, '我不会走的。');
    });

    testWidgets('取件时能拿到还没提交的文字（点保存直接走这条路）',
        (WidgetTester tester) async {
      await pump(tester);

      await tester.enterText(field('固定称呼（可选）'), '老师');
      await tester.pumpAndSettle();
      // 不失焦、不按回车，直接取件
      expect(key.currentState?.currentDetails()?.addressValue, '老师');
    });
  });
}

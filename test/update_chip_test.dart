import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dna/services/app_update_service.dart';
import 'package:dna/services/update_notice.dart';
import 'package:dna/widgets/update_chip.dart';

/// 主界面更新按钮的可见性与文案。
///
/// 只测"状态 → 界面"这一层：下载与网速由 [UpdateNotice] 自己算，
/// 这里直接摆状态，不碰网络。
void main() {
  final UpdateNotice n = UpdateNotice.instance;

  tearDown(() {
    n.phase = UpdatePhase.idle;
    n.manifest = null;
    n.dismissed = false;
    n.progress = 0;
    n.speed = 0;
    n.received = 0;
    n.total = 0;
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Stack(children: <Widget>[UpdateChip()])),
      ),
    );
    await tester.pump();
  }

  testWidgets('没有任何更新时按钮不存在', (WidgetTester tester) async {
    n.phase = UpdatePhase.idle;
    await pump(tester);
    expect(find.byType(UpdateChip), findsOneWidget);
    expect(find.textContaining('新版本'), findsNothing);
    expect(find.byIcon(Icons.system_update_alt), findsNothing);
  });

  testWidgets('有新版本时显示版本号与点按提示', (WidgetTester tester) async {
    n.manifest = const AppUpdateManifest(
      version: '1.2.13',
      url: 'https://example.com/a.apk',
      versionCode: 8146,
    );
    n.phase = UpdatePhase.available;
    n.total = 75 * 1024 * 1024;
    await pump(tester);
    expect(find.text('新版本 1.2.13'), findsOneWidget);
    expect(find.textContaining('点按下载'), findsOneWidget);
    expect(find.byIcon(Icons.system_update_alt), findsOneWidget);
  });

  testWidgets('下载中显示百分比与网速', (WidgetTester tester) async {
    n.manifest = const AppUpdateManifest(
      version: '1.2.13',
      url: 'https://example.com/a.apk',
      versionCode: 8146,
    );
    n.phase = UpdatePhase.downloading;
    n.progress = 0.46;
    n.received = 34 * 1024 * 1024;
    n.total = 75 * 1024 * 1024;
    n.speed = 3.4 * 1024 * 1024;
    await pump(tester);
    expect(find.text('正在下载 46%'), findsOneWidget);
    expect(find.textContaining('MB/s'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    // 下载中不给关闭按钮：半个文件留在临时目录里，用户回不来更慌。
    expect(find.byIcon(Icons.close), findsNothing);
  });

  testWidgets('下载完成提示安装', (WidgetTester tester) async {
    n.manifest = const AppUpdateManifest(
      version: '1.2.13',
      url: 'https://example.com/a.apk',
      versionCode: 8146,
    );
    n.phase = UpdatePhase.ready;
    await pump(tester);
    expect(find.text('下载完成'), findsOneWidget);
    expect(find.textContaining('点按安装'), findsOneWidget);
  });

  testWidgets('关掉之后这一轮不再出现', (WidgetTester tester) async {
    n.manifest = const AppUpdateManifest(
      version: '1.2.13',
      url: 'https://example.com/a.apk',
      versionCode: 8146,
    );
    n.phase = UpdatePhase.available;
    await pump(tester);
    expect(find.textContaining('新版本'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(find.textContaining('新版本'), findsNothing);
  });
}

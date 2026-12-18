import 'dart:io';

import 'package:dna/pages/settings/manual_page.dart';
import 'package:flutter_test/flutter_test.dart';

/// 一 → 1，十二 → 12。只覆盖「十」附近的中文序号。
int _cn(String s) {
  const Map<String, int> d = <String, int>{
    '一': 1, '二': 2, '三': 3, '四': 4, '五': 5, '六': 6, '七': 7, '八': 8, '九': 9,
  };
  if (s == '十') return 10;
  if (s.startsWith('十')) return 10 + (d[s.substring(1)] ?? 0);
  final int i = s.indexOf('十');
  if (i > 0) return (d[s.substring(0, i)] ?? 0) * 10 + (d[s.substring(i + 1)] ?? 0);
  return d[s] ?? -1;
}

void main() {
  late String version;
  late List<String> lines;

  setUpAll(() {
    final String pub = File('pubspec.yaml').readAsStringSync();
    final Match? m = RegExp(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+', multiLine: true).firstMatch(pub);
    expect(m, isNotNull, reason: 'pubspec.yaml 里没找到 version: x.y.z+build');
    version = m!.group(1)!;
    lines = kManualText.split('\n').map((String l) => l.trimRight()).toList();
  });

  test('标题与页脚都写当前版本', () {
    final String title = lines.firstWhere((String l) => l.contains('· 使用说明'));
    expect(title, contains('DNA ULTRA $version · 使用说明'));

    final String footer = lines.lastWhere((String l) => l.trim().startsWith('DNA ULTRA '));
    expect(footer, contains('DNA ULTRA $version ·'));
  });

  test('章节序号从 一 起连续递增，不跳号也不乱序', () {
    final RegExp heading = RegExp(r'^([一二三四五六七八九十]+)、(.+)$');
    final List<int> nums = <int>[];
    final List<String> titles = <String>[];
    for (final String l in lines) {
      final Match? m = heading.firstMatch(l.trim());
      if (m == null) continue;
      nums.add(_cn(m.group(1)!));
      titles.add(m.group(2)!);
    }
    expect(nums.length, greaterThan(6), reason: '只解析到少数章节，说明标题格式变了');
    expect(nums.first, 1, reason: '第一章应当是「一、」');
    for (int i = 1; i < nums.length; i++) {
      expect(nums[i], nums[i - 1] + 1,
          reason: '章节顺序错了：「${titles[i - 1]}」后面接的是「${titles[i]}」');
    }
  });

  test('正文里不再残留旧版本号', () {
    final RegExp v = RegExp(r'DNA ULTRA (\d+\.\d+\.\d+)');
    final Set<String> found = <String>{};
    for (final String l in lines) {
      for (final Match m in v.allMatches(l)) {
        found.add(m.group(1)!);
      }
    }
    expect(found, isNotEmpty, reason: '正文里一处版本号都没找到，正则可能失配');
    expect(found, <String>{version});
  });

  test('安装包文件名与当前版本一致', () {
    final String apk = lines.firstWhere(
      (String l) => l.contains('.apk'),
      orElse: () => throw StateError('说明里没有安装包文件名'),
    );
    expect(apk, contains(version));
  });
}

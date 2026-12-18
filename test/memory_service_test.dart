import 'package:dna/services/memory_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await MemoryService.instance.clearTa('ta_a');
    await MemoryService.instance.clearTa('ta_b');
    await MemoryService.instance.setEnabled(true);
  });

  test('add 去重（大小写/空白无关），addMany 返回真实新增数', () async {
    final MemoryEntry? first = await MemoryService.instance.add('ta_a', '  他讨厌香菜 ');
    expect(first, isNotNull);
    expect(await MemoryService.instance.add('ta_a', '他讨厌香菜'), isNull);
    expect(await MemoryService.instance.add('ta_a', 'HELLO'), isNotNull);
    expect(await MemoryService.instance.add('ta_a', 'hello'), isNull);
    final int added = await MemoryService.instance
        .addMany('ta_a', <String>['养了只猫', '养了只猫', '喜欢下雨天']);
    expect(added, 2);
    expect(MemoryService.instance.forTa('ta_a').length, 4);
  });

  test('promptTextFor 只带本角色的记忆，关掉开关就不注入', () async {
    await MemoryService.instance.add('ta_a', '他讨厌香菜');
    await MemoryService.instance.add('ta_b', '他喜欢蓝色');
    final String a = MemoryService.instance.promptTextFor('ta_a');
    expect(a, contains('【长期记忆】'));
    expect(a, contains('- 他讨厌香菜'));
    expect(a, isNot(contains('蓝色')));
    expect(MemoryService.instance.promptTextFor('ta_c'), '');
    await MemoryService.instance.setEnabled(false);
    expect(MemoryService.instance.promptTextFor('ta_a'), '');
    await MemoryService.instance.setEnabled(true);
    expect(MemoryService.instance.promptTextFor('ta_a'), isNotEmpty);
  });

  test('超长条目注入时截断到 60 字', () async {
    final String long = '这是一条很长的记忆' * 10;
    await MemoryService.instance.add('ta_a', long);
    final String line = MemoryService.instance
        .promptTextFor('ta_a')
        .split('\n')
        .firstWhere((String s) => s.startsWith('- '));
    expect(line.length, 62);
  });

  test('remove / clearTa 后不再注入', () async {
    final MemoryEntry? e = await MemoryService.instance.add('ta_a', '养了只猫');
    await MemoryService.instance.remove(e!.id);
    expect(MemoryService.instance.promptTextFor('ta_a'), '');
    await MemoryService.instance.add('ta_a', '喜欢下雨天');
    await MemoryService.instance.clearTa('ta_a');
    expect(MemoryService.instance.promptTextFor('ta_a'), '');
  });
}

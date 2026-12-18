import 'package:dna/services/app_update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const String def = AppUpdateService.kDefaultBase;

  test('空地址回落到默认清单目录', () {
    expect(AppUpdateService.normalizeBaseUrl(''), def);
    expect(AppUpdateService.normalizeBaseUrl('   '), def);
  });

  test('老的「站点根」默认值被补成 /pub', () {
    expect(AppUpdateService.normalizeBaseUrl('https://panel.bianca-lfex.icu'), def);
    expect(AppUpdateService.normalizeBaseUrl('https://panel.bianca-lfex.icu/'), def);
    expect(AppUpdateService.normalizeBaseUrl('  https://PANEL.bianca-lfex.icu  '), def);
    expect(AppUpdateService.normalizeBaseUrl('http://panel.bianca-lfex.icu'), def);
  });

  test('末尾斜杠与误贴的 update.json 都被吃掉', () {
    expect(AppUpdateService.normalizeBaseUrl('https://panel.bianca-lfex.icu/pub/'), def);
    expect(AppUpdateService.normalizeBaseUrl('https://panel.bianca-lfex.icu/pub/update.json'), def);
  });

  test('自建地址原样保留', () {
    expect(AppUpdateService.normalizeBaseUrl('https://example.com/upd'), 'https://example.com/upd');
    expect(AppUpdateService.normalizeBaseUrl('http://127.0.0.1:8080/pub/'), 'http://127.0.0.1:8080/pub');
    expect(AppUpdateService.normalizeBaseUrl('https://example.com/upd/update.json'), 'https://example.com/upd');
  });

  test('官方域名下的其它路径不被动', () {
    expect(
      AppUpdateService.normalizeBaseUrl('https://panel.bianca-lfex.icu/beta'),
      'https://panel.bianca-lfex.icu/beta',
    );
  });
}

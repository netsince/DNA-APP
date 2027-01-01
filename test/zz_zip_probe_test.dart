import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void probe(String label, String path) {
    if (!File(path).existsSync()) {
      // ignore: avoid_print
      print('[' + label + '] 文件不存在');
      return;
    }
    final int size = File(path).lengthSync();
    try {
      final InputFileStream input = InputFileStream(path);
      final Archive archive = ZipDecoder().decodeStream(input);
      final int hits = archive.files
          .where((ArchiveFile f) => f.name == 'manifest.json')
          .length;
      // ignore: avoid_print
      print('[' + label + '] size=' + size.toString() +
          ' files=' + archive.files.length.toString() +
          ' manifest=' + hits.toString());
      input.close();
    } catch (e) {
      // ignore: avoid_print
      print('[' + label + '] size=' + size.toString() + ' 抛异常: ' + e.toString());
    }
  }

  test('compare two backups', () {
    probe('旧包 0030', r'C:\Users\aixiaoji\Downloads\DNA_20261126_030040.zip');
    probe('新包 2340', r'C:\Users\aixiaoji\Downloads\DNA_20261126_234036.zip');
  });
}

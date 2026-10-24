import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kwil/services/file_service.dart';

void main() {
  late Directory temp;
  setUp(() async => temp = await Directory.systemTemp.createTemp('kwil-files-'));
  tearDown(() async { if (await temp.exists()) await temp.delete(recursive: true); });

  test('reads UTF-8 BOM and UTF-16 text, including a non-BMP character', () async {
    final utf8File = File('${temp.path}/utf8.txt');
    await utf8File.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode('hello')]);
    expect((await FileService.readFile(utf8File.path, 'utf8.txt')).text, 'hello');

    final utf16File = File('${temp.path}/utf16.txt');
    await utf16File.writeAsBytes([0xFF, 0xFE, 0x41, 0, 0x3D, 0xD8, 0x00, 0xDE]);
    expect((await FileService.readFile(utf16File.path, 'utf16.txt')).text, 'A😀');
  });

  test('rejects missing, binary, malformed and oversized files', () async {
    await expectLater(FileService.readFile('${temp.path}/missing.txt', 'missing.txt'), throwsA(isA<Exception>()));
    final binary = File('${temp.path}/binary.txt');
    await binary.writeAsBytes([65, 0, 66]);
    await expectLater(FileService.readFile(binary.path, 'binary.txt'), throwsA(isA<Exception>()));
    final malformed = File('${temp.path}/malformed.txt');
    await malformed.writeAsBytes([0xFF, 0xFE, 0x41]);
    await expectLater(FileService.readFile(malformed.path, 'malformed.txt'), throwsA(isA<FormatException>()));
    final huge = File('${temp.path}/large.txt');
    await huge.writeAsString('x' * (FileService.maxFileBytes + 1));
    await expectLater(FileService.readFile(huge.path, 'large.txt'), throwsA(isA<Exception>()));
  });

  test('lists folders first, hides dotfiles and sorts names', () async {
    await Directory('${temp.path}/z-folder').create();
    await File('${temp.path}/b.txt').create();
    await File('${temp.path}/A.txt').create();
    await File('${temp.path}/.hidden').create();
    final items = await FileService.listDirectory(temp.path);
    expect(items.map((e) => e.name), ['z-folder', 'A.txt', 'b.txt']);
  });

  test('create/rename/delete reject traversal, collisions and missing items', () async {
    await expectLater(FileService.createItem(temp.path, '../escape'), throwsArgumentError);
    await FileService.createItem(temp.path, 'a.txt');
    await expectLater(FileService.createItem(temp.path, 'a.txt'), throwsA(isA<FileSystemException>()));
    await expectLater(FileService.renameItem('${temp.path}/absent', 'x'), throwsA(isA<FileSystemException>()));
    await FileService.renameItem('${temp.path}/a.txt', 'a.txt');
    await FileService.createItem(temp.path, 'b.txt');
    await expectLater(FileService.renameItem('${temp.path}/a.txt', 'b.txt'), throwsA(isA<FileSystemException>()));
    final renamed = await FileService.renameItem('${temp.path}/a.txt', 'renamed.txt');
    expect(await File(renamed).exists(), isTrue);
    await FileService.deleteItem(renamed);
    await expectLater(FileService.deleteItem(renamed), throwsA(isA<FileSystemException>()));
  });
}

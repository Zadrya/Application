// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zadrya/features/backup/data/import_file_picker.dart';

/// The picker port over file_picker (docs/adr/0044-export-and-import-files.md)
/// on a real directory.
void main() {
  late Directory root;
  late _Plugin plugin;
  late SystemImportFilePicker picker;

  setUp(() {
    root = Directory.systemTemp.createTempSync('import_file_picker_test');
    addTearDown(() => root.deleteSync(recursive: true));
    final before = FilePickerPlatform.instance;
    addTearDown(() => FilePickerPlatform.instance = before);
    FilePickerPlatform.instance = plugin = _Plugin();
    picker = SystemImportFilePicker(roots: () async => [root]);
  });

  File put(String path) => File('${root.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync('{}');

  test('one file of any type is asked for, and its copy can be read', () async {
    final copy = put('file_picker/uuid/journal.json');
    plugin.answer = () => _Picked(copy.uri);
    final picked = await picker.pick();
    expect(plugin.types, [FileType.any]);
    expect(await picked!.file.length(), 2);
    expect(await picked.file.read(), '{}'.codeUnits);
  });

  test('no choice is null, not an error', () async {
    plugin.answer = () => null;
    expect(await picker.pick(), isNull);
  });

  test('the start of the copy is told, its end is not', () async {
    var copying = 0;
    plugin
      ..statuses = [FilePickerStatus.picking, FilePickerStatus.done]
      ..answer = () => null;
    await picker.pick(onCopying: () => copying++);
    expect(copying, 1);
    await picker.pick();
  });

  for (final (name, answer) in <(String, PlatformFile? Function())>[
    ('a platform error', () => throw _error('/secret/journal.json')),
    ('an answer the plugin cannot read', () => throw ArgumentError('secret')),
    ('a file with no path', () => _Picked(Uri.parse('content://secret/1'))),
  ]) {
    test('$name is typed, without its text', () async {
      plugin.answer = answer;
      await expectLater(
        picker.pick(),
        throwsA(
          isA<ImportPickException>().having(
            (e) => '$e',
            'text',
            isNot(contains('secret')),
          ),
        ),
      );
    });
  }

  test('a copy is deleted with its directory, and no other copy', () async {
    final copy = put('flutter_file_picker/one/journal.json');
    final other = put('flutter_file_picker/two/journal.json');
    plugin.answer = () => _Picked(copy.uri);
    final picked = await picker.pick();
    await picked!.delete();
    expect(copy.parent.existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
    await picked.delete(); // Gone: not an error.
  });

  test(
    'a file outside the directories of the copies is never deleted',
    () async {
      final original = put('documents/mine/journal.json');
      plugin.answer = () => _Picked(original.uri);
      await (await picker.pick())!.delete();
      expect(original.existsSync(), isTrue);
    },
  );

  test('every copy goes, the iOS inbox included, and nothing else', () async {
    put('file_picker/uuid/a');
    put('flutter_file_picker/uuid/b');
    put('io.github.zadrya.app-Inbox/c');
    final other = put('export-staging/export-1/d');
    expect(await picker.deleteCopies(), isTrue);
    expect(root.listSync().single.path, other.parent.parent.path);
    expect(await picker.deleteCopies(), isTrue);
  });

  test('copies that cannot be deleted, or looked for, are said', () async {
    put('file_picker/locked/a');
    final locked = '${root.path}/file_picker/locked';
    Process.runSync('chmod', ['500', locked]);
    addTearDown(() => Process.runSync('chmod', ['700', locked]));
    put('flutter_file_picker/uuid/b');
    expect(await picker.deleteCopies(), isFalse);
    expect(Directory('${root.path}/flutter_file_picker').existsSync(), isFalse);

    final failing = SystemImportFilePicker(
      roots: () async => throw StateError('no directory'),
    );
    expect(await failing.deleteCopies(), isFalse);
  });
}

Exception _error(String message) => FileSystemException(message);

/// The plugin, which answers what the test says.
final class _Plugin extends FilePickerPlatform {
  PlatformFile? Function() answer = () => null;
  List<FilePickerStatus> statuses = const [];
  final types = <FileType>[];

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    types.add(type);
    if (onFileLoading != null) statuses.forEach(onFileLoading);
    return answer();
  }
}

final class _Picked extends PlatformFile {
  new(this.uri);

  @override
  final Uri uri;

  @override
  String get name => 'journal.json';

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

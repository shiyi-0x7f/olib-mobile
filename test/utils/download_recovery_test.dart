import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:olib_mobile/providers/download_provider.dart';
import 'package:olib_mobile/services/storage_service.dart';
import 'package:olib_mobile/services/weread/weread_mobile_client.dart';

class _Api implements ZLibraryApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory dir;
  late StorageService storage;
  late bool accessible;

  setUpAll(() async {
    await Hive.openBox('settings', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('olib-recovery-');
    storage = StorageService();
    accessible = true;
    await Hive.box('settings').clear();
  });
  tearDown(() async => dir.delete(recursive: true));

  DownloadNotifier open() {
    final notifier = DownloadNotifier(
      _Api(),
      storage,
      () async => false,
      publicDirectory: () async => accessible ? dir : null,
    );
    addTearDown(notifier.dispose);
    return notifier;
  }

  Future<File> save(String name) =>
      File('${dir.path}${Platform.pathSeparator}$name').writeAsString('book');

  test(
    'rebuilds the public download history after reinstall without a login',
    () async {
      final file = await save('书名 - 第 2 卷 - 201.EPUB');
      await save('笔记 - 33.djvu');
      await save('other.epub');
      await save('unrelated - 77.exe');
      await save('pending - 5.pdf.2364.part');
      await save('.hidden - 11.pdf');
      await File('${dir.path}/empty - 22.epub').create();
      await Directory('${dir.path}/folder - 24.pdf').create();
      await storage.addToDownloadHistory(
        '201',
        'original',
        'author',
        file.path,
      );
      await Hive.box('settings').clear();
      final n = open();
      await n.ready;
      expect(n.state.map((t) => t.id), unorderedEquals(['201', '33']));
      final task = n.state.firstWhere((t) => t.id == '201');
      expect(task.book.title, '书名 - 第 2 卷');
      expect(task.book.extension, 'epub');
      expect(task.onLocalShelf, isFalse);
      expect(task.downloadedAt, await file.lastModified());
      expect(task.status, DownloadStatus.completed);
      expect(
        WereadMobileClient.canImport(task.filePath, task.fileSize),
        isTrue,
      );
      expect(await storage.getDownloadedFilePath('201'), file.path);
      expect(await n.checkFileExists(task.book), file.path);
      await n.verifyLocalFiles();
      expect(n.state, hasLength(2));
      await n.removeTask('201');
      await n.verifyLocalFiles();
      expect(n.state.single.id, '33');
      expect(await File('${dir.path}/other.epub').exists(), isTrue);
    },
  );

  test(
    'refresh after permission grant merges records, preserving local metadata',
    () async {
      accessible = false;
      final file = await save('Short - 12.pdf');
      await storage.addToDownloadHistory(
        '12',
        'Long title',
        'Author',
        file.path,
        cover: 'cover',
        onLocalShelf: true,
      );
      final newer = await save('new - 32.txt');
      final n = open();
      await n.ready;
      expect(n.state.single.book.title, 'Long title');
      accessible = true;
      await Future.wait([n.verifyLocalFiles(), n.verifyLocalFiles()]);
      final saved = n.state.firstWhere((t) => t.id == '12');
      expect(saved.book.author, 'Author');
      expect(saved.book.cover, 'cover');
      expect(saved.onLocalShelf, isTrue);
      expect(saved.book.extension, 'pdf');
      expect(n.state, hasLength(2));
      await newer.writeAsString('');
      await n.verifyLocalFiles();
      expect(n.state.firstWhere((t) => t.id == '32').missingFile, isTrue);
      await newer.writeAsString('valid');
      await n.verifyLocalFiles();
      expect(
        n.state.firstWhere((t) => t.id == '32').status,
        DownloadStatus.completed,
      );
      expect(
        (await storage.getDownloadHistory())['12']['onLocalShelf'],
        isTrue,
      );
    },
  );

  test('weread checks the actual filename and import limit', () {
    for (final extension in ['EPUB', 'pdf', 'Mobi', 'TXT', 'azw3']) {
      expect(
        WereadMobileClient.canImport('test.$extension', 200 * 1024 * 1024),
        isTrue,
      );
    }
    for (final size in [null, 0, -1, 200 * 1024 * 1024 + 1]) {
      expect(WereadMobileClient.canImport('test.pdf', size), isFalse);
    }
    for (final path in [null, '', 'epub', 'test.pdf.part', 'test.chm']) {
      expect(WereadMobileClient.canImport(path, 20), isFalse);
    }
  });
}

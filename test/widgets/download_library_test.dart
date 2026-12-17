import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/providers/auth_provider.dart';
import 'package:olib_mobile/providers/books_provider.dart';
import 'package:olib_mobile/providers/download_provider.dart';
import 'package:olib_mobile/providers/shelf_provider.dart';
import 'package:olib_mobile/providers/weread_provider.dart';
import 'package:olib_mobile/screens/downloads/local_downloads_screen.dart';
import 'package:olib_mobile/screens/favorites/favorites_screen.dart';
import 'package:olib_mobile/services/storage_service.dart';
import 'package:olib_mobile/theme/app_theme.dart';

const _user = User(
  id: '1',
  name: '拾壹',
  email: 'reader@example.com',
  remixUserkey: '',
  downloadsToday: 3,
  downloadsLimit: 10,
);

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth() : super(AuthState(user: _user));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api implements ZLibraryApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Books extends StateNotifier<AsyncValue<List<Book>>>
    implements SavedBooksNotifier {
  _Books() : super(const AsyncData([]));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _books = [
  Book(id: 1, title: '边城', author: '沈从文', extension: 'epub', filesize: 1240000),
  Book(
    id: 2,
    title: '海边的卡夫卡',
    author: '村上春树',
    extension: 'pdf',
    filesize: 2560000,
  ),
  Book(id: 3, title: '时间简史', author: '霍金', extension: 'pdf', filesize: 4660000),
];

class _Picker extends FilePickerPlatform {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
    bool cancelUploadOnWindowBlur = true,
    AndroidSAFOptions? androidSafOptions,
  }) async {
    expect(allowMultiple, isTrue);
    expect(withData, isFalse);
    return FilePickerResult([
      for (final name in ['手册.CHM', '手册.chm', '笔记.md', '书单.json', '边城.epub'])
        PlatformFile(path: name, name: name, size: 12000),
    ]);
  }
}

class _Downloads extends StateNotifier<List<DownloadTask>>
    implements DownloadNotifier {
  @override
  final Future<void> ready = Future.value();

  @override
  Future<DownloadTask?> importLocalFile(File source, String name) async {
    final task = DownloadTask(
      id: '-1',
      book: Book(
        id: -1,
        title: DownloadNotifier.localTitle(name)!,
        extension: 'chm',
      ),
      filePath: source.path,
      status: DownloadStatus.completed,
      onLocalShelf: true,
    );
    state = [task, ...state];
    return task;
  }

  _Downloads()
    : super([
        for (final book in _books.take(2))
          DownloadTask(
            id: '${book.id}',
            book: book,
            status: DownloadStatus.completed,
            fileSize: book.filesize,
            filePath: '${book.id}.epub',
            onLocalShelf: true,
          ),
      ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<ProviderContainer> _mount(
  WidgetTester tester, {
  bool shelf = false,
  bool cloud = false,
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((_) => _Auth()),
        savedBooksProvider.overrideWith((_) => _Books()),
        wereadShelfProvider.overrideWith((_) async => null),
        downloadProvider.overrideWith((_) => _Downloads()),
        downloadedBooksProvider.overrideWith((_) async => _books),
      ],
      child: MaterialApp(
        theme: cloud ? AppTheme.darkTheme : AppTheme.lightTheme,
        locale: const Locale('zh'),
        supportedLocales: supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: shelf
            ? const FavoritesScreen()
            : LocalDownloadsScreen(initialCloud: cloud),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Hive.openBox('settings', bytes: Uint8List(0));
    await Hive.openBox('auth', bytes: Uint8List(0));
  });
  setUp(() => Hive.box('settings').clear());
  tearDownAll(Hive.close);

  test(
    'local copy survives reload and unshelving, deletion preserves the source',
    () async {
      final dir = await Directory.systemTemp.createTemp('olib-books-');
      addTearDown(() => dir.delete(recursive: true));
      final source = await File(
        '${dir.path}/book.txt',
      ).writeAsString('chapter one');
      final storage = StorageService();
      DownloadNotifier open() {
        final n = DownloadNotifier(
          _Api(),
          storage,
          () async => false,
          documents: dir,
        );
        addTearDown(n.dispose);
        return n;
      }

      final first = open();
      final task = (await first.importLocalFile(source, 'Book.TXT'))!;
      expect(task.book.id, isNegative);
      expect(task.filePath, isNot(source.path));
      expect(await File(task.filePath!).readAsString(), 'chapter one');
      expect(await first.importLocalFile(source, 'book.txt'), isNull);
      await expectLater(
        first.importLocalFile(source, 'book.json'),
        throwsFormatException,
      );
      final empty = await File('${dir.path}/empty.pdf').create();
      await expectLater(
        first.importLocalFile(empty, 'empty.pdf'),
        throwsFormatException,
      );
      final second = open();
      await second.ready;
      expect(second.state.single.onLocalShelf, isTrue);
      expect(second.state.single.status, DownloadStatus.completed);
      await second.setLocalShelf({task.id}, false);
      final third = open();
      await third.ready;
      expect(third.state.single.onLocalShelf, isFalse);
      expect(await File(task.filePath!).exists(), isTrue);
      await third.setLocalShelf({task.id}, true);
      await File(task.filePath!).delete();
      await third.verifyLocalFiles();
      expect(third.state.single.missingFile, isTrue);
      await source.copy(task.filePath!);
      await third.verifyLocalFiles();
      expect(third.state.single.status, DownloadStatus.completed);
      await third.removeTask(task.id);
      expect(await File(task.filePath!).exists(), isFalse);
      expect(await source.readAsString(), 'chapter one');
      expect(await storage.getDownloadHistory(), isEmpty);
    },
  );

  test(
    'accepts CHM and common document extensions, keeping book lists separate',
    () {
      for (final ext in [
        'CHM',
        'AZW',
        'FB2',
        'MD',
        'markdown',
        'html',
        'HTM',
        'RTF',
        'doc',
        'DOCX',
        'odt',
      ]) {
        expect(DownloadNotifier.localTitle('Book.v2.$ext'), 'Book.v2');
      }
      for (final name in ['list.json', '.chm', 'read.txt.exe', 'unknown']) {
        expect(DownloadNotifier.localTitle(name), isNull);
      }
    },
  );

  testWidgets(
    'local downloads search, select and show actions without duplicate details',
    (tester) async {
      await _mount(tester);
      await _tap(tester, find.text('边城').last);
      expect(find.text('文件详情'), findsNothing);
      expect(find.text('打开文件'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('搜索'));
      await tester.enterText(find.byType(TextField), '村上');
      await tester.pumpAndSettle();
      expect(find.text('边城'), findsNothing);
      await _tap(tester, find.text('选择'));
      await _tap(tester, find.text('全选'));
      expect(find.text('1 本已选'), findsOneWidget);
      await _tap(tester, find.text('加入书架'));
      expect(find.text('未分类'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CHM import previews only unique books and returns to the local shelf',
    (tester) async {
      final previous = FilePickerPlatform.instance;
      FilePickerPlatform.instance = _Picker();
      addTearDown(() => FilePickerPlatform.instance = previous);
      final scope = await _mount(tester, shelf: true);
      await _tap(tester, find.byTooltip('更多操作'));
      await _tap(tester, find.text('导入本地书籍'));
      expect(find.text('确认导入'), findsOneWidget);
      expect(find.text('导入并上架 2 本'), findsOneWidget);
      expect(find.textContaining('已跳过 3'), findsOneWidget);
      await _tap(tester, find.byTooltip('删除').last);
      await _tap(tester, find.text('导入并上架 1 本'));
      expect(scope.read(downloadProvider).first.book.title, '手册');
      expect(find.text('本地'), findsOneWidget);
      expect(find.text('书房'), findsOneWidget);
      expect(scope.read(unifiedShelfProvider).requireValue.length, 3);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cloud marks local books and only selects missing titles on narrow screens',
    (tester) async {
      await _mount(tester, cloud: true, width: 320);
      expect(find.text('2 本已在本机'), findsOneWidget);
      await _tap(tester, find.text('全部记录'));
      await _tap(tester, find.text('仅未下载'));
      expect(find.text('边城'), findsNothing);
      expect(find.text('时间简史'), findsWidgets);
      await _tap(tester, find.text('选择'));
      await _tap(tester, find.text('全选'));
      expect(find.text('下载所选（1）'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('book lists have a separate submenu from ebook and LAN imports', (
    tester,
  ) async {
    final container = await _mount(tester, shelf: true);
    expect(container.read(unifiedShelfProvider).requireValue.length, 2);
    await _tap(tester, find.byTooltip('更多操作'));
    expect(find.text('导入本地书籍'), findsOneWidget);
    expect(find.text('从电脑接收书籍'), findsOneWidget);
    expect(find.text('读取 JSON 书单'), findsNothing);
    await _tap(tester, find.text('导入书单'));
    expect(find.text('读取 JSON 书单'), findsOneWidget);
    expect(find.text('从电脑接收书籍'), findsNothing);
    expect(find.text('导入本地书籍'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

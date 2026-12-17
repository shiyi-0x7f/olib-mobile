import 'dart:async';
import 'dart:typed_data';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/models/display_book.dart';
import 'package:olib_mobile/models/unified_shelf_item.dart';
import 'package:olib_mobile/providers/books_provider.dart';
import 'package:olib_mobile/providers/download_provider.dart';
import 'package:olib_mobile/providers/shelf_categories_provider.dart';
import 'package:olib_mobile/providers/weread_provider.dart';
import 'package:olib_mobile/screens/favorites/favorites_screen.dart';
import 'package:olib_mobile/screens/favorites/widgets/shelf_book_item.dart';
import 'package:olib_mobile/screens/favorites/widgets/spine_book.dart';
import 'package:olib_mobile/screens/favorites/widgets/spine_shelf.dart';
import 'package:olib_mobile/services/weread/weread_api.dart';
import 'package:olib_mobile/services/weread/weread_mobile_client.dart';
import 'package:olib_mobile/services/weread/weread_models.dart'
    show ShelfBook, ShelfSyncResponse;
import 'package:olib_mobile/theme/app_theme.dart';
import 'package:olib_mobile/services/storage_service.dart';

class _TestReader extends WereadMobileClient {
  @override
  String get connectedVid => 'test-reader';
}

class _GroupApi implements WereadApi {
  final write = Completer<void>();
  int writes = 0;
  String name = '小说';

  @override
  Future<ShelfSyncResponse> shelfSync({dynamic cancelToken}) async =>
      ShelfSyncResponse.fromJson({
        'books': [
          {'bookId': 1, 'title': '局外人'},
        ],
        'archive': [
          {
            'archiveId': 10,
            'name': name,
            'bookIds': ['1'],
          },
        ],
      });
  @override
  Future<void> saveShelfGroup(int id, String next, List<String> bookIds) async {
    writes++;
    await write.future;
    name = next;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FavoritesApi implements ZLibraryApi {
  int reads = 0;
  @override
  Future<ApiResponse<List<Book>>> getUserSaved({
    String? order,
    int? page,
    int? limit,
  }) async {
    reads++;
    return const ApiResponse(
      success: true,
      data: [
        Book(id: 1, title: '一'),
        Book(id: 2, title: '二'),
      ],
    );
  }

  @override
  Future<ApiResponse<void>> unsaveUserBook(String bookId) async =>
      ApiResponse(success: bookId != '2');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Books extends StateNotifier<AsyncValue<List<Book>>>
    implements SavedBooksNotifier {
  _Books({String? secondCover, int count = 500})
    : super(
        AsyncData(
          List.generate(
            count,
            (i) => Book(
              id: i + 1,
              cover: i == 1 ? secondCover : null,
              title: const [
                '长日将尽',
                '月亮与六便士',
                '流动的盛宴',
                '从一到无穷大',
                'Invisible Cities',
                '树上的男爵',
                '遥远的向日葵地',
                '海边的卡夫卡',
                '时间简史',
                '献给阿尔吉侬的花束',
              ][i % 10],
              author: i == 0 ? '石黑一雄' : '作者 $i',
            ),
          ),
        ),
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Downloads extends StateNotifier<List<DownloadTask>>
    implements DownloadNotifier {
  _Downloads(bool local)
    : super([
        if (local)
          DownloadTask(
            id: '1',
            book: const Book(id: 1, title: '本地副本'),
            filePath: 'local.epub',
            status: DownloadStatus.completed,
            onLocalShelf: true,
          ),
      ]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester, {
  double width = 390,
  String language = 'zh',
  SavedBooksNotifier? saved,
  bool dark = false,
  double scale = 1,
  bool reduced = false,
  String? secondCover,
  bool local = false,
  ShelfSyncResponse? weread,
  _GroupApi? api,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        savedBooksProvider.overrideWith(
          (_) =>
              saved ?? _Books(secondCover: secondCover, count: local ? 1 : 500),
        ),
        if (api == null)
          wereadShelfProvider.overrideWith((_) async => weread)
        else
          wereadApiProvider.overrideWithValue(api),
        wereadMobileClientProvider.overrideWith((_) => _TestReader()),
        downloadProvider.overrideWith((_) => _Downloads(local)),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        locale: Locale(language),
        supportedLocales: supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduced,
          ),
          child: child!,
        ),
        home: const FavoritesScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Hive.openBox('settings', bytes: Uint8List(0));
  });
  setUp(() async {
    await Hive.box('settings').clear();
    await Hive.box('settings').put(
      'shelf_categories_v1',
      '{"categories":[{"id":"1","name":"文学"}],"assignments":{"library:1":"1"}}',
    );
  });
  tearDownAll(Hive.close);

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'batch removal keeps failed favorites selected without refetching',
    (tester) async {
      final api = _FavoritesApi();
      final storage = StorageService();
      await storage.saveFavorites(['1', '2']);
      final saved = SavedBooksNotifier(api, storage);
      await _pump(tester, saved: saved);
      await tester.longPress(find.byKey(const ValueKey('library:1')));
      await tester.pumpAndSettle();
      await tap(tester, find.text('全选'));
      await tap(tester, find.byTooltip('批量移除'));
      await tap(tester, find.text('移除'));
      expect(find.text('1 本已选'), findsOneWidget);
      expect(find.byKey(const ValueKey('library:1')), findsNothing);
      expect(
        tester
            .widget<SpineBook>(find.byKey(const ValueKey('library:2')))
            .selected,
        isTrue,
      );
      expect(storage.getFavoritesSync(), ['2']);
      expect(api.reads, 1);
    },
  );

  testWidgets('selection keeps a deep uncategorized bay in view', (
    tester,
  ) async {
    await _pump(tester);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(3200);
    await tester.pumpAndSettle();
    final target = find.byType(SpineBook).hitTestable().evaluate().firstWhere((
      element,
    ) {
      final y = tester.getCenter(find.byWidget(element.widget)).dy;
      return y > 240 && y < 580;
    });
    final book = find.byKey(target.widget.key!);
    final before = tester.getCenter(book).dy;
    await tester.longPress(book);
    await tester.pumpAndSettle();
    expect(tester.widget<SpineBook>(book).selected, isTrue);
    expect(tester.getCenter(book).dy, closeTo(before, 60));
  });

  testWidgets('English management works with large type and keyboard', (
    tester,
  ) async {
    await _pump(tester, language: 'en', width: 320, scale: 1.6);
    await tester.longPress(find.byKey(const ValueKey('library:1')));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Add to category'));
    await tap(tester, find.byIcon(Icons.create_new_folder_outlined));
    tester.view.viewInsets = const FakeViewPadding(bottom: 330);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'English literature 1900');
    await tap(
      tester,
      find.widgetWithText(FilledButton, 'Add to category').last,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('select a whole bay and file it in a new category', (
    tester,
  ) async {
    await _pump(tester);
    await tester.longPress(find.byKey(const ValueKey('library:2')));
    await tester.pumpAndSettle();
    await tap(tester, find.byType(Checkbox).at(1));
    expect(find.text('12 本已选'), findsOneWidget);
    expect(find.text('12 / 12'), findsOneWidget);
    expect(find.text('未分类'), findsOneWidget);
    expect(find.text('13–24'), findsOneWidget);
    await tap(tester, find.text('加入分类'));
    await tester.enterText(find.byType(TextField), '散文');
    await tap(tester, find.byTooltip('新建分类'));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '散文',
    );
    await tap(tester, find.widgetWithText(FilledButton, '加入分类').last);
    final state = ShelfCategoriesNotifier(ShelfSource.library);
    addTearDown(state.dispose);
    expect(state.state.categories.last.name, '散文');
    expect(
      state.state.assignments.values.where((id) => id != '1'),
      hasLength(12),
    );
    expect(find.text('12 本已选'), findsNothing);
  });

  testWidgets('rename and delete stay in the directory and preserve books', (
    tester,
  ) async {
    await _pump(tester);
    await tap(tester, find.byTooltip('所有分类'));
    await tap(tester, find.byTooltip('新建分类'));
    await tester.enterText(find.byType(TextField), ' 文学 ');
    await tap(tester, find.text('保存'));
    expect(find.textContaining('分类名称不能为空'), findsOneWidget);
    await tap(tester, find.text('取消'));
    await tap(tester, find.byIcon(Icons.more_horiz).last);
    await tap(tester, find.text('重命名分类'));
    await tester.enterText(find.byType(TextField), '历史');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, '历史'), findsOneWidget);
    for (final action in ['取消', '删除']) {
      await tap(tester, find.byIcon(Icons.more_horiz).last);
      await tap(tester, find.text('删除'));
      expect(find.text('历史 · 1 本'), findsOneWidget);
      await tap(tester, find.text(action));
    }
    expect(find.widgetWithText(ListTile, '历史'), findsNothing);
    await tap(tester, find.widgetWithText(ListTile, '未分类'));
    expect(find.text('500 本'), findsOneWidget);
  });

  testWidgets('a local copy cannot select or share its library counterpart', (
    tester,
  ) async {
    await _pump(
      tester,
      local: true,
      width: 320,
      dark: true,
      reduced: true,
      scale: 1.6,
    );
    await tester.ensureVisible(find.text('本地'));
    await tap(tester, find.text('本地'));
    await tester.longPress(find.byKey(const ValueKey('local:1')));
    await tester.pumpAndSettle();
    expect(find.text('1 本已选'), findsOneWidget);
    expect(find.byKey(const ValueKey('library:1')), findsNothing);
    expect(find.byTooltip('分享书单'), findsNothing);
    await tap(tester, find.byTooltip('移出书架'));
    expect(find.textContaining('文件仍保留'), findsOneWidget);
    await tap(tester, find.text('取消'));
    await tap(tester, find.text('加入分类'));
    expect(find.widgetWithText(ListTile, '文学'), findsNothing);
    await tap(tester, find.byTooltip('新建分类'));
    await tester.enterText(find.byType(TextField), '文学');
    await tap(tester, find.widgetWithText(FilledButton, '加入分类').last);
    final categories = ShelfCategoriesNotifier(ShelfSource.local);
    addTearDown(categories.dispose);
    expect(categories.state.assignments, {
      'local:1': categories.state.categories.single.id,
    });
    final library = ShelfCategoriesNotifier(ShelfSource.library);
    addTearDown(library.dispose);
    expect(library.state.assignments, {'library:1': '1'});
    expect(tester.takeException(), isNull);
  });

  final snapshot = ShelfSyncResponse.fromJson({
    'books': [
      {'bookId': 1, 'title': '海边的卡夫卡', 'author': '村上春树'},
      {'bookId': '2', 'title': '瓦尔登湖', 'category': '人文'},
      {'bookId': '3', 'title': '局外人'},
    ],
    'archive': [
      {
        'archiveId': 10,
        'name': ' 小说 ',
        'bookIds': [1, '3', null, 'missing'],
      },
      {
        'name': '随笔',
        'bookIds': ['2', '3'],
      },
    ],
  });

  test(
    'legacy shared groups migrate independently without deleting v1',
    () async {
      final box = Hive.box('settings');
      const old =
          '{"categories":[{"id":"1","name":"文学"},{"id":"2","name":"资料"}],"assignments":{"library:1":"1","local:1":"1","local:2":"2"}}';
      await box.put('shelf_categories_v1', old);
      final local = ShelfCategoriesNotifier(ShelfSource.local);
      final saved = ShelfCategoriesNotifier(ShelfSource.library);
      addTearDown(local.dispose);
      addTearDown(saved.dispose);
      expect(saved.state.categories.single.name, '文学');
      await local.rename('1', '本地文学');
      await local.delete('2');
      expect(local.state.assignments, {'local:1': '1'});
      expect(saved.state.assignments, {'library:1': '1'});
      expect(saved.state.categories.single.name, '文学');
      expect(box.get('shelf_categories_v1'), old);
    },
  );

  test(
    'WeRead groups use known book ids and preserve local changes per account',
    () async {
      final remote = ShelfCategoriesState.fromShelf(snapshot);
      expect(remote.assignments, {
        'weread:1': 'archive:10',
        'weread:2': 'name:随笔',
        'weread:3': 'archive:10',
      });
      ShelfCategoriesNotifier open(String account) {
        final notifier = ShelfCategoriesNotifier(
          ShelfSource.weread,
          account: account,
          remote: remote,
          books: remote.assignments.keys.toSet(),
        );
        addTearDown(notifier.dispose);
        return notifier;
      }

      final first = open('a');
      await first.rename('archive:10', '待读');
      expect(open('a').state.categories.first.name, '待读');
      expect(open('b').state.categories.first.name, '小说');
      await first.followRemote();
      expect(open('a').state.categories.first.name, '小说');
      expect(ShelfSyncResponse.fromJson({'books': []}).archive, isNull);
    },
  );

  test(
    'refresh distinguishes confirmed creations, external groups and pending deletions',
    () async {
      ShelfCategoriesNotifier open(ShelfCategoriesState remote) {
        final notifier = ShelfCategoriesNotifier(
          ShelfSource.weread,
          account: 'test-reader',
          remote: remote,
          books: {'weread:1', 'weread:2'},
        );
        addTearDown(notifier.dispose);
        return notifier;
      }

      const original = ShelfCategory(id: 'archive:10', name: '旧组');
      const created = ShelfCategory(id: 'archive:20', name: '新组');
      const external = ShelfCategory(id: 'archive:30', name: '其他设备');
      final first = open(const ShelfCategoriesState([original], {}));
      await first.delete(original.id);
      await first.create(created.name);
      final refreshed = open(
        const ShelfCategoriesState(
          [original, created, external],
          {'weread:2': 'archive:30'},
        ),
      );
      expect(refreshed.state.categories.map((group) => group.id), [
        'archive:20',
        'archive:30',
      ]);
      expect(refreshed.state.assignments, {'weread:2': 'archive:30'});
    },
  );

  testWidgets(
    'WeRead batch changes stay local and reverting requires confirmation',
    (tester) async {
      await _pump(tester, weread: snapshot, local: true, dark: true);
      await tap(tester, find.text('微信读书'));
      expect(find.text('小说'), findsOneWidget);
      expect(find.text('随笔'), findsOneWidget);
      expect(find.byKey(const ValueKey('library:1')), findsNothing);
      await tap(tester, find.text('整理'));
      await tap(tester, find.byKey(const ValueKey('weread:1')));
      await tap(tester, find.byKey(const ValueKey('weread:3')));
      expect(find.text('2 本已选'), findsOneWidget);
      expect(find.byTooltip('分享书单'), findsNothing);
      expect(find.byTooltip('批量移除'), findsNothing);
      expect(find.byTooltip('移出书架'), findsNothing);
      await tap(tester, find.text('加入分类'));
      await tap(tester, find.widgetWithText(ListTile, '随笔'));
      await tap(tester, find.text('查看并同步'));
      expect(find.text('小说 → 随笔'), findsNWidgets(2));
      await tap(tester, find.text('仅保存在本机'));
      await tap(tester, find.text('图书馆'));
      expect(find.byKey(const ValueKey('library:1')), findsOneWidget);
      await tap(tester, find.text('微信读书'));
      await tap(tester, find.text('查看并同步'));
      await tap(tester, find.text('使用微信读书分组'));
      await tap(tester, find.text('取消'));
      await tap(tester, find.text('查看并同步'));
      await tap(tester, find.text('使用微信读书分组'));
      await tap(tester, find.widgetWithText(FilledButton, '使用微信读书分组'));
      expect(find.text('查看并同步'), findsNothing);
      expect(
        tester.widget<SpineBook>(find.byKey(const ValueKey('weread:1'))).origin,
        'archive:10',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sync requires review and blocks duplicate taps and back until verified',
    (tester) async {
      final api = _GroupApi();
      await _pump(tester, api: api, width: 320, scale: 1.6, reduced: true);
      await tap(tester, find.text('微信读书'));
      final ref = ProviderScope.containerOf(
        tester.element(find.byType(FavoritesScreen)),
      );
      final groups = shelfCategoriesProvider(ShelfSource.weread);
      await ref.read(groups.notifier).rename('archive:10', '经典小说');
      await tester.pumpAndSettle();
      expect(find.text('1 项变更仅存本机'), findsOneWidget);
      await tap(tester, find.text('查看并同步'));
      expect(find.text('小说 → 经典小说'), findsOneWidget);
      await tap(tester, find.text('仅保存在本机'));
      expect(api.writes, 0);
      await tap(tester, find.text('查看并同步'));
      await tester.tap(find.text('同步到微信读书'));
      await tester.pump();
      await tester.tap(find.text('正在同步并核对…'));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('正在同步并核对…'), findsOneWidget);
      expect(api.writes, 1);
      api.write.complete();
      await tester.pumpAndSettle();
      expect(find.text('查看并同步'), findsNothing);
      expect(ref.read(groups).categories.single.name, '经典小说');
      expect(
        Hive.box('settings').get('shelf_categories_v2.weread.test-reader'),
        'follow',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed write keeps local changes for a new review', (
    tester,
  ) async {
    final api = _GroupApi();
    await _pump(tester, api: api, dark: true);
    await tap(tester, find.text('微信读书'));
    final ref = ProviderScope.containerOf(
      tester.element(find.byType(FavoritesScreen)),
    );
    final groups = shelfCategoriesProvider(ShelfSource.weread);
    await ref.read(groups.notifier).rename('archive:10', '经典小说');
    await tester.pumpAndSettle();
    await tap(tester, find.text('查看并同步'));
    await tester.tap(find.text('同步到微信读书'));
    await tester.pump();
    api.write.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.textContaining('未能确认全部变更'), findsOneWidget);
    await tap(tester, find.text('刷新书架后重新核对'));
    expect(api.writes, 1);
    expect(ref.read(groups).categories.single.name, '经典小说');
    expect(find.text('查看并同步'), findsOneWidget);
  });

  testWidgets('missing archives never replace locally assigned groups', (
    tester,
  ) async {
    await Hive.box('settings').put('shelf_last', 'weread');
    await _pump(
      tester,
      weread: ShelfSyncResponse(books: snapshot.books, albums: const []),
    );
    expect(find.text('未分类'), findsOneWidget);
    await tap(tester, find.text('整理'));
    await tap(tester, find.byKey(const ValueKey('weread:1')));
    await tap(tester, find.text('加入分类'));
    await tap(tester, find.byTooltip('新建分类'));
    await tester.enterText(find.byType(TextField), '本机待读');
    await tap(tester, find.widgetWithText(FilledButton, '加入分类').last);
    final ref = ProviderScope.containerOf(
      tester.element(find.byType(FavoritesScreen)),
      listen: false,
    );
    ref.invalidate(wereadShelfProvider);
    await tester.pumpAndSettle();
    expect(find.text('本机待读'), findsOneWidget);
    await tap(tester, find.text('分组仅保存在本机'));
    expect(find.text('使用微信读书分组'), findsNothing);
    expect(find.textContaining('本次书架数据未提供分组'), findsOneWidget);
  });

  testWidgets('switching shelves retains position and selected cover', (
    tester,
  ) async {
    await _pump(tester, weread: snapshot);
    final book = find.byKey(const ValueKey('library:2'));
    await tap(tester, book);
    ScrollPosition position() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    position().jumpTo(150);
    await tester.pumpAndSettle();
    await tap(tester, find.text('微信读书'));
    expect(position().pixels, 0);
    await tap(tester, find.text('图书馆'));
    expect(position().pixels, 150);
    expect(tester.widget<SpineBook>(book).open, isTrue);
  });

  testWidgets(
    'global search finds the same title across shelves and restores the current shelf',
    (tester) async {
      await _pump(tester, weread: snapshot, saved: _Books(count: 8));
      await tap(tester, find.text('微信读书'));
      await tap(tester, find.byTooltip('搜索书名或作者'));
      await tester.enterText(find.byType(TextField), '海边的卡夫卡');
      await tester.pumpAndSettle();
      expect(find.text('图书馆'), findsOneWidget);
      expect(find.text('微信读书'), findsOneWidget);
      await tap(tester, find.text('取消'));
      expect(find.text('小说'), findsOneWidget);
      expect(Hive.box('settings').get('shelf_last'), 'weread');
    },
  );

  testWidgets('WeRead list shows category without reading status', (
    tester,
  ) async {
    const book = ShelfBook(
      bookId: '1',
      title: '瓦尔登湖',
      category: '人文',
      finishReading: 1,
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        home: Scaffold(
          body: ShelfListItem(
            item: UnifiedShelfItem(
              source: ShelfSource.weread,
              displayBook: book.toDisplay(),
              rawBookId: book.bookId,
            ),
            isSelectMode: false,
            isSelected: false,
            onTap: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('瓦尔登湖'), findsWidgets);
    expect(find.text('人文'), findsOneWidget);
    expect(find.textContaining('已读完'), findsNothing);
  });

  testWidgets(
    'searchable categories and inline search compose without clearing the category',
    (tester) async {
      await _pump(tester);
      await tester.tap(find.byTooltip('所有分类'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '文学');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, '文学'));
      await tester.pumpAndSettle();
      expect(find.byType(SpineBook), findsOneWidget);
      await tester.tap(find.byTooltip('搜索书名或作者'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '月亮');
      await tester.pumpAndSettle();
      expect(find.text('没有找到符合条件的书'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.byType(SpineBook), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.byTooltip('更多操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('批量整理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全选'));
      await tester.pumpAndSettle();
      expect(find.text('1 本已选'), findsOneWidget);
      await tester.tap(find.text('加入分类'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, '所有分类'), findsNothing);
      expect(find.widgetWithText(ListTile, '未分类'), findsOneWidget);
      await tester.tap(find.widgetWithText(ListTile, '未分类'));
      await tester.pumpAndSettle();
      expect(find.text('1 本已选'), findsNothing);
      expect(find.text('没有找到符合条件的书'), findsOneWidget);
      await tester.tap(find.text('清除筛选'));
      await tester.pumpAndSettle();
      expect(find.text('500 本'), findsOneWidget);
    },
  );
  testWidgets('independent shelves turn in place and filter a large library', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('500 本'), findsOneWidget);
    expect(find.byType(SpineBook).evaluate().length, lessThan(60));
    expect(find.byType(SpineShelf), findsWidgets);
    expect(find.text('未分类'), findsOneWidget);
    expect(find.text('499'), findsOneWidget);
    expect(find.text('13–24'), findsNothing);
    expect(find.byType(Slider), findsNothing);
    final first = find.byKey(const ValueKey('library:1'));
    final book = find.byKey(const ValueKey('library:2'));
    final nextRow = find.byType(SpineShelf).at(2);
    final before = tester.getTopLeft(nextRow);
    final initial = tester.getSize(book);
    await tester.tap(book);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 210));
    expect(tester.getSize(book).width, greaterThan(initial.width));
    expect(tester.getTopLeft(nextRow), before);
    await tester.pumpAndSettle();
    expect(tester.widget<SpineBook>(book).open, isTrue);
    expect(tester.widget<SpineBook>(first).open, isTrue);
    final firstPosition = tester.getTopLeft(first);
    final row = find.byType(SpineShelf).at(1);
    await tester.drag(row, const Offset(-170, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(first), firstPosition);
    expect(
      tester
          .state<ScrollableState>(
            find.descendant(of: row, matching: find.byType(Scrollable)),
          )
          .position
          .pixels,
      greaterThan(0),
    );
    await tester.tap(find.byTooltip('搜索书名或作者'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '石黑一雄');
    await tester.pumpAndSettle();
    expect(find.byType(ShelfListItem), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
    expect(
      tester
          .widget<ShelfListItem>(find.byType(ShelfListItem))
          .item
          .displayBook
          .author,
      '石黑一雄',
    );
    await tester.enterText(find.byType(TextField), '没有匹配项');
    await tester.pumpAndSettle();
    expect(find.text('没有找到符合条件的书'), findsOneWidget);
  });

  testWidgets(
    'drop moves a book to another category and category opens its contents',
    (tester) async {
      await _pump(tester);
      final book = find.byKey(const ValueKey('library:2'));
      final gesture = await tester.startGesture(tester.getCenter(book));
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveTo(tester.getCenter(find.byType(SpineShelf).first));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.widget<SpineBook>(book).origin, '1');
      expect(find.text('1 本已选'), findsNothing);
      await tester.tap(find.text('文学'));
      await tester.pumpAndSettle();
      expect(find.byType(SpineBook), findsNWidgets(2));
      expect(find.byType(ShelfListItem), findsNWidgets(2));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('书房'), findsOneWidget);
    },
  );

  testWidgets(
    'rapid reversals keep the same decoded cover and open book actions',
    (tester) async {
      const url = 'https://example.invalid/book.jpg';
      const provider = ResizeImage(CachedNetworkImageProvider(url), width: 384);
      final key = await provider.obtainKey(ImageConfiguration.empty);
      final bitmap = (await tester.runAsync(
        () => createTestImage(width: 30, height: 44),
      ))!;
      imageCache.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(
          Future.value(ImageInfo(image: bitmap)),
        ),
      );
      await _pump(tester, secondCover: url);
      final book = find.byKey(const ValueKey('library:2'));
      final other = find.byKey(const ValueKey('library:3'));
      final picture = find.descendant(
        of: book,
        matching: find.byType(RawImage, skipOffstage: false),
        skipOffstage: false,
      );
      final first = tester.widget<RawImage>(picture).image;
      expect(first, isNotNull);
      for (final target in [book, other, book]) {
        await tester.tap(target);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 110));
        expect(tester.widget<RawImage>(picture).image, same(first));
      }
      await tester.pumpAndSettle();
      await tester.tap(book);
      await tester.pumpAndSettle();
      expect(find.text('查看详情'), findsOneWidget);
      expect(find.text('加入分类'), findsOneWidget);
      expect(find.text('继续阅读'), findsNothing);
      imageCache.evict(key);
    },
  );

  testWidgets('selection stays attached to books across views', (tester) async {
    await _pump(tester);
    await tester.longPress(find.byType(SpineBook).first);
    await tester.pumpAndSettle();
    expect(find.text('1 本已选'), findsOneWidget);
    await tester.tap(find.byType(SpineBook).at(1));
    await tester.pumpAndSettle();
    expect(find.text('2 本已选'), findsOneWidget);
    await tester.tap(find.byTooltip('书架模式'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text(AppLocalizations(const Locale('zh')).get('list_view')),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<ShelfListItem>(find.byType(ShelfListItem).first).isSelected,
      isTrue,
    );
    expect(find.text('2 本已选'), findsOneWidget);
  });

  testWidgets('dark narrow shelf with large text and reduced motion', (
    tester,
  ) async {
    await _pump(tester, width: 320, dark: true, scale: 1.6, reduced: true);
    await tester.tap(find.byType(SpineBook).at(1));
    await tester.pumpAndSettle();
    expect(tester.widget<SpineBook>(find.byType(SpineBook).at(1)).open, isTrue);
    expect(tester.takeException(), isNull);
  });
}

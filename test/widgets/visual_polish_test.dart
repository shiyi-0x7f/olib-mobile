import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/models/display_book.dart';
import 'package:olib_mobile/providers/zlibrary_provider.dart';
import 'package:olib_mobile/routes/app_routes.dart';
import 'package:olib_mobile/screens/book_detail/book_detail_args.dart';
import 'package:olib_mobile/screens/similar/similar_books_screen.dart';
import 'package:olib_mobile/screens/search/widgets/result_common.dart';
import 'package:olib_mobile/search/book_search_controller.dart';
import 'package:olib_mobile/search/search_source.dart';
import 'package:olib_mobile/search/search_sources_registry.dart';
import 'package:olib_mobile/services/update_service.dart';
import 'package:olib_mobile/theme/app_theme.dart';
import 'package:olib_mobile/widgets/library_dialog.dart';
import 'package:olib_mobile/widgets/loading_widget.dart';
import 'package:olib_mobile/widgets/update_dialog.dart';

final _books = [
  for (var i = 0; i < 24; i++)
    Book(
      id: i + 1,
      title: '山河 $i',
      author: '笔名 $i',
      extension: i.isEven ? 'epub' : 'pdf',
    ),
];

class _Api implements ZLibraryApi {
  int calls = 0;
  Future<ApiResponse<List<Book>>> Function() load = () async =>
      ApiResponse.success(_books);

  @override
  Future<ApiResponse<List<Book>>> similar(String bookId, String hashId) {
    calls++;
    return load();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _mount(
  WidgetTester tester,
  _Api api, {
  bool dark = false,
  bool narrow = false,
  bool reduced = false,
  String title = '边城',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = narrow
      ? const Size(320, 568)
      : const Size(390, 844);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [zlibraryApiProvider.overrideWithValue(api)],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        locale: Locale(narrow ? 'en' : 'zh'),
        supportedLocales: supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduced,
            textScaler: TextScaler.linear(narrow ? 1.7 : 1),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => Navigator.pushNamed(
                  ctx,
                  AppRoutes.similarBooks,
                  arguments: SimilarBooksArgs(
                    bookId: 48,
                    hashId: 'fixture',
                    bookTitle: title,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        routes: {
          AppRoutes.similarBooks: (_) => const SimilarBooksScreen(),
          AppRoutes.bookDetail: (ctx) {
            final args =
                ModalRoute.of(ctx)!.settings.arguments as BookDetailArgs;
            return Scaffold(body: Text('Detail ${args.book.title}'));
          },
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void _update(bool forced) {
  UpdateService.currentVersion = '1.7.1';
  UpdateService.latestVersion = '1.8.0';
  UpdateService.forceUpdate = forced;
  UpdateService.links = const [UpdateLink('夸克网盘', 'https://example.invalid')];
  UpdateService.changelog = {
    'zh': '优化相似书籍浏览和封面切换。\n改进下载与搜索失败时的提示。',
    'en': 'Improved browsing and more reliable downloads.',
  };
}

class _Search implements SearchSource {
  @override
  String get id => 'fixture';
  @override
  final readyProvider = Provider<bool>((_) => true);
  Completer<SearchPage> page = Completer();
  @override
  Future<SearchPage> fetch(
    Ref ref,
    String query,
    SearchFilterValues filters,
    Object? cursor,
  ) => page.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('refresh failure keeps results until the query changes', () async {
    await Hive.openBox('settings', bytes: Uint8List(0));
    addTearDown(Hive.close);
    final src = _Search();
    final scope = ProviderContainer(
      overrides: [
        searchSourcesProvider.overrideWithValue([src]),
      ],
    );
    addTearDown(scope.dispose);
    final sub = scope.listen(bookSearchControllerProvider, (_, _) {});
    final ctrl = scope.read(bookSearchControllerProvider.notifier);
    src.page.complete(SearchPage(items: [_books.first.toDisplay()]));
    await ctrl.search('old');
    src.page = Completer();
    final refresh = ctrl.search('old');
    expect(sub.read().items, hasLength(1));
    expect(sub.read().isLoading, isTrue);
    src.page.completeError(Exception('offline'));
    await refresh;
    expect(sub.read().items, hasLength(1));
    expect(sub.read().error, isNotNull);
    src.page = Completer();
    final changed = ctrl.search('new');
    expect(sub.read().items, isEmpty);
    src.page.complete(const SearchPage(items: []));
    await changed;
    const format = SearchFilterGroup(id: 'format', title: '格式', options: []);
    src.page = Completer();
    ctrl.setFilters({format: 'epub'});
    expect(sub.read().filters['format'], 'epub');
    src.page.complete(const SearchPage(items: []));
    await src.page.future;
    src.page = Completer();
    ctrl.setFilters({format: format.defaultValue});
    expect(sub.read().filters['format'], isNull);
    expect(sub.read().query, 'new');
    src.page.complete(const SearchPage(items: []));
    await src.page.future;
  });

  testWidgets(
    'grid and list open details, preserve position and fetch only once',
    (tester) async {
      final api = _Api();
      await _mount(tester, api);
      final grid = find.byType(GridView);
      expect(
        (tester.widget<GridView>(grid).gridDelegate
                as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount,
        3,
      );
      expect(find.text('边城'), findsOneWidget);
      await tester.drag(grid, const Offset(0, -350));
      await tester.pumpAndSettle();
      final cover = find.byType(SearchCover).hitTestable().first;
      final pos = tester.getTopLeft(cover);
      final title = tester.widget<SearchCover>(cover).book.title;
      await tester.tap(cover);
      await tester.pumpAndSettle();
      expect(find.text('Detail $title'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(cover), pos);
      await tester.tap(find.byTooltip('列表模式'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SearchCover).first);
      await tester.pumpAndSettle();
      expect(find.text('Detail 山河 0'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('大图模式'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(cover), pos);
      expect(api.calls, 1);
    },
  );

  testWidgets(
    'failure retries, empty results return to source, no raw API errors',
    (tester) async {
      final api = _Api()..load = () async => ApiResponse.failure('internal');
      await _mount(tester, api, dark: true);
      expect(find.text('internal'), findsNothing);
      api.load = () async => ApiResponse.success([]);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(api.calls, 2);
      await tester.tap(find.text('返回原书'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    },
  );

  testWidgets('short screen, English and large type respect reduced motion', (
    tester,
  ) async {
    final api = _Api();
    final response = Completer<ApiResponse<List<Book>>>();
    api.load = () => response.future;
    await _mount(
      tester,
      api,
      dark: true,
      narrow: true,
      reduced: true,
      title: 'A very long source title with an extended subtitle',
    );
    expect(find.byType(LoadingWidget), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    response.complete(
      ApiResponse.success([
        const Book(
          id: 1,
          title: 'A long title that wraps on a small screen',
          author: 'An author with a very long name',
        ),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Hero), findsNothing);
    await tester.tap(find.byIcon(Icons.view_list_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(ListView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('navigate back during load does not update disposed state', (
    tester,
  ) async {
    final api = _Api();
    final response = Completer<ApiResponse<List<Book>>>();
    api.load = () => response.future;
    await _mount(tester, api, reduced: true);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    response.complete(ApiResponse.success(_books));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirmation distinguishes cancel, back and confirm', (
    tester,
  ) async {
    await _mount(tester, _Api());
    Future<bool?> show() => askLibrary(
      tester.element(find.byType(SimilarBooksScreen)),
      title: '删除本地文件',
      subject: '边城',
      message: '同时移出本地书架。',
      secondary: '取消',
      primary: '删除',
      destructive: true,
    );
    for (final expected in [false, null, true]) {
      final choice = show();
      await tester.pumpAndSettle();
      if (expected == null) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.text(expected ? '删除' : '取消'));
      }
      await tester.pumpAndSettle();
      expect(await choice, expected);
    }
  });

  for (final forced in [false, true]) {
    testWidgets('update dismiss policy forced=$forced', (tester) async {
      await _mount(tester, _Api(), narrow: true, dark: forced);
      _update(forced);
      addTearDown(() {
        UpdateService.forceUpdate = false;
        UpdateService.latestVersion = null;
        UpdateService.links = const [];
        UpdateService.changelog = null;
        UpdateService.currentVersion = null;
      });
      unawaited(
        showUpdateDialog(tester.element(find.byType(SimilarBooksScreen))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Later'), forced ? findsNothing : findsOneWidget);
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, '夸克网盘'), findsOneWidget);
      if (forced) {
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
        expect(find.byType(LibraryDialog), findsOneWidget);
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byType(LibraryDialog),
        forced ? findsOneWidget : findsNothing,
      );
    });
  }
}

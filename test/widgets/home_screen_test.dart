import 'dart:async';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodCall, SystemChannels;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/models/book_comment.dart';
import 'package:olib_mobile/models/display_book.dart';
import 'package:olib_mobile/providers/auth_provider.dart';
import 'package:olib_mobile/providers/book_comments_provider.dart';
import 'package:olib_mobile/providers/books_provider.dart';
import 'package:olib_mobile/providers/download_provider.dart';
import 'package:olib_mobile/providers/weread_provider.dart';
import 'package:olib_mobile/routes/app_routes.dart';
import 'package:olib_mobile/screens/book_detail/book_detail_screen.dart';
import 'package:olib_mobile/screens/book_detail/widgets/book_detail_cover.dart';
import 'package:olib_mobile/screens/favorites/widgets/spine_book.dart';
import 'package:olib_mobile/screens/home/home_screen.dart';
import 'package:olib_mobile/screens/home/profile_tab.dart';
import 'package:olib_mobile/screens/home/widgets/featured_books.dart';
import 'package:olib_mobile/screens/home/widgets/olib_navigation.dart';
import 'package:olib_mobile/screens/search/search_screen.dart';
import 'package:olib_mobile/screens/weread/weread_book_detail_screen.dart';
import 'package:olib_mobile/screens/weread/weread_home_screen.dart';
import 'package:olib_mobile/services/update_service.dart';
import 'package:olib_mobile/services/weread/weread_api.dart';
import 'package:olib_mobile/services/weread/weread_models.dart';
import 'package:olib_mobile/theme/app_theme.dart';
import 'package:olib_mobile/widgets/library_panorama.dart';
import 'package:olib_mobile/widgets/typeset_cover.dart';

const _books = [Book(id: 1, title: '春日'), Book(id: 2, title: '秋夜')];

class _WaitingApi implements WereadApi {
  @override
  Future<WereadBookInfo> bookInfo(String bookId, {Object? cancelToken}) =>
      Completer<WereadBookInfo>().future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Connection extends StateNotifier<AsyncValue<bool>>
    implements WereadConnectionNotifier {
  _Connection() : super(const AsyncData(false));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Shelf extends StateNotifier<AsyncValue<List<Book>>>
    implements SavedBooksNotifier {
  _Shelf() : super(const AsyncData(_books));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Downloads extends StateNotifier<List<DownloadTask>>
    implements DownloadNotifier {
  _Downloads(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _mount(
  WidgetTester tester, {
  bool dark = false,
  AsyncValue<List<DisplayBook>>? recommendations,
  List<DownloadTask> downloads = const [],
  WereadApi? wereadApi,
}) async {
  tester.view.physicalSize = const Size(360, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((_) => _Auth()),
        savedBooksProvider.overrideWith((_) => _Shelf()),
        isBookFavoritedProvider.overrideWith((_, _) async => false),
        bookCommentsProvider.overrideWith(
          (_, _) async =>
              const BookCommentsResult(threads: [], total: 0, disabled: false),
        ),
        if (wereadApi != null) wereadApiProvider.overrideWithValue(wereadApi),
        downloadProvider.overrideWith((_) => _Downloads(downloads)),
        wereadConnectionProvider.overrideWith((_) => _Connection()),
        wereadShelfProvider.overrideWith((_) async => null),
        wereadRecommendProvider.overrideWith(
          (_) => WereadRecommendNotifier(null),
        ),
        homeRecommendedProvider.overrideWithValue(
          recommendations ??
              AsyncData(_books.map((book) => book.toDisplay()).toList()),
        ),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: supportedLocales,
        locale: const Locale('zh'),
        home: const HomeScreen(),
        routes: {
          AppRoutes.bookDetail: (_) => const BookDetailScreen(),
          AppRoutes.wereadBookDetail: (_) => const WereadBookDetailScreen(),
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _tab(String label) => find.descendant(
  of: find.byType(OlibNavigation),
  matching: find.text(label),
);

Future<void> _select(WidgetTester tester, String label) async {
  await tester.tap(_tab(label));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final box = await Hive.openBox('settings', bytes: Uint8List(0));
    await Hive.openBox('auth', bytes: Uint8List(0));
    UpdateService.currentVersion = '1.0.0';
    await box.put('last_update_check', DateTime.now().millisecondsSinceEpoch);
  });
  tearDownAll(() async {
    UpdateService.currentVersion = null;
    await Hive.close();
  });

  testWidgets('discover opens the built-in site directory and returns', (
    tester,
  ) async {
    await _mount(tester);
    expect(
      tester.getCenter(find.text('AI 寻书')).dx,
      lessThan(tester.getCenter(find.text('书海导航')).dx),
    );
    await tester.tap(find.text('书海导航'));
    await tester.pumpAndSettle();
    expect(find.text('仅官方'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(OlibNavigation), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets(
      'main tabs share a landscape and preserve search space (dark: $dark)',
      (tester) async {
        await _mount(tester, dark: dark);
        final art = find.image(
          AssetImage(
            dark ? 'assets/landscape/night.webp' : 'assets/landscape/day.webp',
          ),
        );
        expect(art, findsOneWidget);
        for (final label in ['搜索', '微信读书', '书架', '我的']) {
          await _select(tester, label);
          expect(art, findsOneWidget);
          if (label == '搜索') {
            final height = tester.getSize(find.byType(LibraryPanorama)).height;
            tester.view.viewInsets = const FakeViewPadding(bottom: 280);
            await tester.pumpAndSettle();
            expect(art, findsOneWidget);
            expect(
              tester.getSize(find.byType(LibraryPanorama)).height,
              lessThan(height),
            );
            expect(find.byType(TextField).hitTestable(), findsOneWidget);
            tester.view.resetViewInsets();
            await tester.pumpAndSettle();
          }
        }
      },
    );
  }

  testWidgets('system back interrupts the flight as the detail cover loads', (
    tester,
  ) async {
    const url = 'https://example.invalid/interrupted-cover.jpg';
    const provider = CachedNetworkImageProvider(url);
    final thumb = await const ResizeImage(
      provider,
      width: 512,
    ).obtainKey(ImageConfiguration.empty);
    final bitmap = (await tester.runAsync(
      () => createTestImage(width: 30, height: 44),
    ))!;
    final ready = Completer<ImageInfo>();
    imageCache.putIfAbsent(
      thumb,
      () => OneFrameImageStreamCompleter(
        Future.value(ImageInfo(image: bitmap.clone())),
      ),
    );
    addTearDown(() => imageCache.evict(thumb));
    final book = const Book(id: 1, title: '春日', cover: url).toDisplay();
    await _mount(tester, recommendations: AsyncData([book]));
    // 模拟首页渲染后缩略图被缓存淘汰，详情过渡途中才重新就绪。
    imageCache.evict(thumb);
    imageCache.putIfAbsent(
      thumb,
      () => OneFrameImageStreamCompleter(ready.future),
    );
    final card = find.descendant(
      of: find.byType(FeaturedBooks),
      matching: find.byType(Hero),
    );
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final original = tester.element(find.byType(BookDetailCover));
    ready.complete(ImageInfo(image: bitmap));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(tester.element(find.byType(BookDetailCover)), same(original));
    await tester.pumpAndSettle();
    expect(find.byType(BookDetailScreen, skipOffstage: false), findsNothing);
    expect(card.hitTestable(), findsOneWidget);
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(BookDetailScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BookDetailScreen, skipOffstage: false), findsNothing);
    expect(card.hitTestable(), findsOneWidget);
    await _select(tester, '我的');
    expect(find.byType(ProfileTab), findsOneWidget);
  });

  testWidgets(
    'Android edge swipe during WeRead entry returns to a usable cover',
    (tester) async {
      final book = const RecommendBook(bookId: '123', title: '春日').toDisplay();
      await _mount(
        tester,
        recommendations: AsyncData([book]),
        wereadApi: _WaitingApi(),
      );
      final cover = find.byType(TypesetCover);
      Future<void> send(MethodCall call) async {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          SystemChannels.backGesture.name,
          SystemChannels.backGesture.codec.encodeMethodCall(call),
          (_) {},
        );
        await tester.pump();
      }

      await tester.tap(cover);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byType(WereadBookDetailScreen), findsOneWidget);
      const start = MethodCall('startBackGesture', {
        'touchOffset': [2.0, 300.0],
        'progress': 0.0,
        'swipeEdge': 0,
      });
      await send(start);
      await tester.pump(const Duration(milliseconds: 50));
      await send(const MethodCall('commitBackGesture'));
      await tester.pumpAndSettle();
      expect(
        find.byType(WereadBookDetailScreen, skipOffstage: false),
        findsNothing,
      );
      expect(cover.hitTestable(), findsOneWidget);
      await tester.tap(cover);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.byType(WereadBookDetailScreen), findsOneWidget);
      await send(start);
      await send(
        const MethodCall('updateBackGestureProgress', {
          'touchOffset': [100.0, 300.0],
          'progress': .35,
          'swipeEdge': 0,
        }),
      );
      await send(const MethodCall('cancelBackGesture'));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.byType(WereadBookDetailScreen), findsOneWidget);
      expect(cover.hitTestable(), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(cover.hitTestable(), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('tab motion can reverse before the first switch finishes', (
    tester,
  ) async {
    await _mount(tester);
    final featured = find.byType(FeaturedBooks);
    final state = tester.state(featured);
    final pill = find.descendant(
      of: find.byType(OlibNavigation),
      matching: find.byType(FractionallySizedBox),
    );
    final start = tester.getCenter(pill).dx;
    await tester.tap(_tab('我的'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(featured, findsOneWidget);
    expect(find.byType(ProfileTab), findsOneWidget);
    expect(tester.getTopLeft(find.byType(ProfileTab)).dy, greaterThan(0));
    expect(
      tester.getCenter(pill).dx,
      inExclusiveRange(start, tester.getCenter(_tab('我的')).dx),
    );
    expect(find.byType(TypesetCover).first.hitTestable(), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.state(featured), same(state));
    expect(find.byType(ProfileTab), findsNothing);
    expect(tester.getCenter(pill).dx, closeTo(start, .1));
  });

  testWidgets(
    'reduced motion changes tabs in one frame and skips the cover flight',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _mount(tester);
      expect(
        find.descendant(
          of: find.byType(FeaturedBooks),
          matching: find.byType(Hero),
        ),
        findsNothing,
      );
      await tester.tap(_tab('我的'));
      await tester.pump();
      expect(find.byType(FeaturedBooks), findsNothing);
      expect(tester.getTopLeft(find.byType(ProfileTab)), Offset.zero);
    },
  );

  for (final weread in [false, true]) {
    testWidgets('featured cover flies to detail and back (WeRead: $weread)', (
      tester,
    ) async {
      final book = weread
          ? const RecommendBook(bookId: '123', title: '春日').toDisplay()
          : _books.first.toDisplay();
      await _mount(
        tester,
        recommendations: AsyncData([book]),
        wereadApi: weread ? _WaitingApi() : null,
      );
      final cover = find.byType(TypesetCover);
      final initial = tester.getRect(cover);
      await tester.tap(cover);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(find.byType(BookDetailCover), findsOneWidget);
      expect(cover, findsOneWidget);
      final destination = tester.getRect(find.byType(BookDetailCover));
      final inFlight = tester.getRect(cover);
      expect(inFlight, isNot(initial));
      expect(inFlight, isNot(destination));
      expect(
        find.ancestor(of: cover, matching: find.byType(Hero)),
        findsNothing,
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(
        tester.getRect(cover),
        tester.getRect(find.byType(BookDetailCover)),
      );
      expect(tester.getSize(cover).height, closeTo(destination.height, .01));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(cover, findsOneWidget);
      expect(
        find.ancestor(of: cover, matching: find.byType(Hero)),
        findsNothing,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(cover), initial);
    });
  }

  testWidgets(
    'all recommendations are reachable in both directions without duplicate IDs',
    (tester) async {
      final books = List.generate(
        45,
        (i) => Book(id: i + 1, title: 'Book $i').toDisplay(),
      );
      await _mount(
        tester,
        recommendations: AsyncData([
          ...books,
          books.first,
          const RecommendBook(
            bookId: '1',
            title: '另一来源',
            reason: '因为你在读《春日》',
          ).toDisplay(),
        ]),
      );
      final carousel = find.byType(FeaturedBooks);
      expect(tester.widget<FeaturedBooks>(carousel).books, hasLength(46));
      Finder title(String value) =>
          find.descendant(of: carousel, matching: find.text(value));
      final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
      final start = pages.page!.round();
      for (final offset in [5, 45, 46, -1, -46]) {
        pages.jumpToPage(start + offset);
        await tester.pumpAndSettle();
        final index = offset % 46;
        expect(title(index == 45 ? '另一来源' : 'Book $index'), findsWidgets);
        if (index == 45) expect(title('因为你在读《春日》'), findsOneWidget);
        expect(
          find.descendant(of: carousel, matching: find.byType(Hero)),
          findsOneWidget,
        );
      }
      expect(find.text('为你推荐'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('loading a new batch keeps the current cover in place', (
    tester,
  ) async {
    final books = List.generate(
      10,
      (i) => Book(id: i + 1, title: 'Page $i').toDisplay(),
    );
    int loaded = 6;
    int requests = 0;
    DisplayBook? opened;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return FeaturedBooks(
                books: books.take(loaded).toList(),
                header: const SizedBox.shrink(),
                onLoadMore: () => requests++,
                onOpen: (book, {tag}) => opened = book,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final controller = tester
        .widget<PageView>(find.byType(PageView))
        .controller!;
    final start = controller.page!.round();
    controller.jumpToPage(start - 1);
    await tester.pumpAndSettle();
    expect(requests, 1);
    update(() => loaded = 10);
    await tester.pumpAndSettle();
    expect(controller.page, start - 1);
    await tester.tap(find.byType(Hero));
    expect(opened, same(books[5]));
    controller.nextPage(
      duration: const Duration(milliseconds: 200),
      curve: Curves.linear,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Hero));
    expect(opened, same(books[6]));
  });

  testWidgets(
    'two covers page manually without duplicates; tabs retain their state',
    (tester) async {
      await _mount(tester);
      expect(find.byType(TypesetCover), findsNWidgets(2));
      await tester.drag(find.byType(PageView), const Offset(150, 0));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.byType(TypesetCover).last).dx,
        closeTo(180, 1),
      );
      await tester.drag(find.byType(PageView), const Offset(-150, 0));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(PageView), const Offset(-150, 0));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.byType(TypesetCover).last).dx,
        closeTo(180, 1),
      );
      await _select(tester, '搜索');
      await tester.enterText(find.byType(TextField), '保留搜索');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(find.byType(OlibNavigation), findsNothing);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await _select(tester, '微信读书');
      expect(find.byType(WereadHomeScreen), findsOneWidget);
      await _select(tester, '我的');
      expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
      await _select(tester, '搜索');
      expect(find.byType(SearchScreen), findsOneWidget);
      expect(find.text('保留搜索'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.byType(TypesetCover).last).dx,
        closeTo(180, 1),
      );
    },
  );

  testWidgets('back exits shelf selection before returning to discover', (
    tester,
  ) async {
    await _mount(tester);
    await _select(tester, '书架');
    await tester.longPress(find.byType(SpineBook).first);
    await tester.pumpAndSettle();
    expect(find.text('1 本已选'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 本已选'), findsNothing);
    expect(find.byType(SpineBook), findsWidgets);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FeaturedBooks), findsOneWidget);
  });

  testWidgets('a finished local book replaces unavailable recommendations', (
    tester,
  ) async {
    await _mount(
      tester,
      recommendations: AsyncError('offline', StackTrace.current),
      downloads: [
        DownloadTask(
          id: '1',
          book: _books.first,
          filePath: 'book.epub',
          status: DownloadStatus.completed,
          progress: 1,
        ),
      ],
    );
    expect(find.text('正在展示本地下载'), findsOneWidget);
    expect(find.byType(TypesetCover), findsOneWidget);
    expect(find.byType(PageView), findsNothing);
    expect(tester.getCenter(find.byType(TypesetCover)).dx, closeTo(180, 1));
  });

  testWidgets(
    'no recommendations or downloads leaves search and navigation available',
    (tester) async {
      await _mount(tester, recommendations: const AsyncData([]));
      expect(find.text('从一本书开始'), findsOneWidget);
      expect(find.byType(FeaturedBooks), findsNothing);
      await _select(tester, '搜索');
      expect(find.byType(TextField), findsOneWidget);
    },
  );
}

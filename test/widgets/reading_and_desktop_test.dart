import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart' show Book;
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/providers/download_provider.dart';
import 'package:olib_mobile/providers/desktop_link_provider.dart';
import 'package:olib_mobile/providers/weread_provider.dart';
import 'package:olib_mobile/screens/lan/desktop_link_screen.dart';
import 'package:olib_mobile/screens/reader/reader_frame.dart';
import 'package:olib_mobile/screens/weread/reading_series.dart';
import 'package:olib_mobile/screens/weread/weread_home_screen.dart';
import 'package:olib_mobile/screens/weread/weread_mobile_hub_screen.dart';
import 'package:olib_mobile/screens/weread/weread_reading_report_screen.dart';
import 'package:olib_mobile/screens/weread/widgets/reading_poster.dart';
import 'package:olib_mobile/screens/weread/widgets/reading_ridge.dart';
import 'package:olib_mobile/services/desktop_peer_store.dart';
import 'package:olib_mobile/services/lan_client.dart';
import 'package:olib_mobile/services/weread/weread_api.dart';
import 'package:olib_mobile/services/weread/weread_mobile_client.dart';
import 'package:olib_mobile/services/weread/weread_models.dart';
import 'package:olib_mobile/theme/app_theme.dart';
import 'package:olib_mobile/widgets/loading_widget.dart';

class _Mobile implements WereadMobileClient {
  _Mobile(this.connected);
  final bool connected;
  @override
  Future<bool> get isConnected async => connected;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Downloads extends StateNotifier<List<DownloadTask>>
    implements DownloadNotifier {
  _Downloads() : super([]);

  @override
  Future<void> verifyLocalFiles() async {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    state = [
      for (final (id, title, path, status) in [
        (1, '远山', '1.EPUB', DownloadStatus.completed),
        (2, '河流', '2.pdf', DownloadStatus.completed),
        (3, '其他格式', '3.chm', DownloadStatus.completed),
        (4, '未完成', '4.pdf', DownloadStatus.downloading),
      ])
        DownloadTask(
          id: '$id',
          book: Book(id: id, title: title, author: id == 1 ? '甲' : '乙'),
          filePath: path,
          fileSize: 1024,
          status: status,
        ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Desktop extends StateNotifier<DesktopLinkState>
    implements DesktopLinkNotifier {
  _Desktop(DesktopLinkStatus status) : super(DesktopLinkState(status, _saved));
  static const _saved = SavedDesktop(
    peer: LanPeer(baseUrl: 'https://example.invalid'),
    deviceName: '书房的电脑',
  );
  @override
  Future<void> refresh() async =>
      state = const DesktopLinkState(DesktopLinkStatus.online, _saved);
  @override
  Future<void> forget() async =>
      state = const DesktopLinkState(DesktopLinkStatus.none);
}

ReadDataResponse _data() {
  final now = DateTime.now();
  final start =
      DateTime(
        now.year,
        now.month,
        now.day - now.weekday + 1,
      ).millisecondsSinceEpoch ~/
      1000;
  const durations = [22, 36, 18, 43, 32, 26, 15];
  return ReadDataResponse(
    baseTime: start,
    totalReadTime: 11520,
    readDays: 7,
    dayAverageReadTime: 1646,
    readTimes: {
      for (final (index, minutes) in durations.indexed)
        '${start + index * 86400}': minutes * 60,
    },
    readLongest: const [
      {
        'book': {'title': '边城'},
      },
    ],
  );
}

class _Api implements WereadApi {
  final modes = <String?>[];
  Future<ReadDataResponse> Function(String?)? request;
  @override
  Future<ReadDataResponse> readDataDetail({
    String? mode,
    int? baseTime,
    Object? cancelToken,
  }) async {
    modes.add(mode);
    if (request != null) return request!(mode);
    return _data();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_Api> _mount(
  WidgetTester tester,
  Widget page, {
  bool connected = true,
  DesktopLinkStatus status = DesktopLinkStatus.none,
  bool dark = false,
  double scale = 1,
  Locale locale = const Locale('zh'),
}) async {
  final api = _Api();
  tester.view.physicalSize = Size(scale > 1 ? 320 : 390, scale > 1 ? 640 : 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        downloadProvider.overrideWith((_) => _Downloads()),
        desktopLinkProvider.overrideWith((_) => _Desktop(status)),
        wereadMobileClientProvider.overrideWithValue(_Mobile(connected)),
        wereadApiProvider.overrideWithValue(api),
        wereadShelfProvider.overrideWith(
          (_) async => const ShelfSyncResponse(
            books: [
              ShelfBook(
                bookId: 'secret',
                title: '私密书籍',
                secret: 1,
                readUpdateTime: 4,
              ),
              ShelfBook(
                bookId: 'done',
                title: '已读完',
                finishReading: 1,
                readUpdateTime: 3,
              ),
              ShelfBook(
                bookId: '1',
                title: '边城',
                author: '沈从文',
                readUpdateTime: 2,
              ),
            ],
            albums: [],
          ),
        ),
        wereadWeeklyStatsProvider.overrideWith((_) async => _data()),
        wereadStatsProvider.overrideWith((_) async => _data()),
        wereadRecentNotebooksProvider.overrideWith((_) async => null),
        wereadHomeHighlightProvider.overrideWith((_) async => null),
        wereadRecommendProvider.overrideWith(
          (_) => WereadRecommendNotifier(null),
        ),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        locale: locale,
        supportedLocales: supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Hive.openBox('settings', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);

  testWidgets('pairing and both transfer directions remain available', (
    tester,
  ) async {
    await _mount(tester, const DesktopLinkScreen());
    for (final label in ['扫码连接', '从电脑导入', '发送到电脑', '下载电脑版 Olib']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byTooltip('复制链接'), findsOneWidget);
  });

  testWidgets(
    'weread shows unshelved downloads and searches by author or format',
    (tester) async {
      await _mount(tester, const WereadMobileHubScreen());
      await tester.tap(find.text('从已下载中选择'));
      await tester.pumpAndSettle();
      expect(find.text('远山'), findsOneWidget);
      expect(find.text('河流'), findsOneWidget);
      expect(find.text('其他格式'), findsNothing);
      expect(find.text('未完成'), findsNothing);
      await tester.enterText(find.byType(TextField), '甲');
      await tester.pumpAndSettle();
      expect(find.text('远山'), findsOneWidget);
      expect(find.text('河流'), findsNothing);
      await tester.enterText(find.byType(TextField), 'PDF');
      await tester.pumpAndSettle();
      expect(find.text('远山'), findsNothing);
      expect(find.text('河流'), findsOneWidget);
    },
  );

  testWidgets('English labels use weread', (tester) async {
    await _mount(
      tester,
      const WereadMobileHubScreen(),
      locale: const Locale('en'),
    );
    expect(find.text('weread'), findsOneWidget);
    expect(find.text('Choose from downloads'), findsOneWidget);
  });

  testWidgets('offline retry changes to connected state', (tester) async {
    await _mount(
      tester,
      const DesktopLinkScreen(),
      status: DesktopLinkStatus.offline,
      dark: true,
    );
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('书房的电脑'), findsOneWidget);
    expect(find.text('重新扫码'), findsOneWidget);
  });

  testWidgets('refresh keeps the loaded preview visible', (tester) async {
    final loading = ValueNotifier(false);
    addTearDown(loading.dispose);
    await _mount(
      tester,
      ValueListenableBuilder<bool>(
        valueListenable: loading,
        builder: (_, busy, _) => ReaderFrame(
          title: '边城',
          loading: busy,
          progress: 0,
          failed: false,
          onReload: () => loading.value = true,
          child: const Text('Test content'),
        ),
      ),
    );
    final content = find.text('Test content');
    final original = tester.element(content);
    await tester.tap(find.byTooltip('重新加载'));
    await tester.pump();
    expect(find.byType(LoadingWidget), findsNothing);
    expect(tester.element(content), same(original));
    loading.value = false;
    await tester.pumpAndSettle();
  });

  testWidgets('preview toolbar and retry preserve the reading surface', (
    tester,
  ) async {
    var calls = 0;
    Widget frame({bool failed = false}) => ReaderFrame(
      title: '边城',
      loading: false,
      progress: 1,
      onReload: () => calls++,
      failed: failed,
      child: const Text('Test content'),
    );
    await _mount(tester, frame());
    final content = find.text('Test content');
    final original = tester.element(content);
    await tester.tap(find.byTooltip('隐藏工具栏'));
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsNothing);
    expect(tester.element(content), same(original));
    await tester.tap(find.byTooltip('显示工具栏'));
    await tester.pumpAndSettle();
    expect(tester.element(content), same(original));
    await tester.tap(find.byTooltip('隐藏工具栏'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
    expect(tester.element(content), same(original));
    await tester.tap(find.byTooltip('重新加载'));
    expect(calls, 1);
    await tester.pumpWidget(const SizedBox());
    await _mount(tester, frame(failed: true), dark: true);
    expect(find.byTooltip('隐藏工具栏'), findsNothing);
    expect(find.byTooltip('重新加载'), findsNothing);
    await tester.tap(find.text('重试'));
    expect(calls, 2);
  });

  testWidgets(
    'disconnected tab opens manual connection without starting a scan',
    (tester) async {
      await _mount(tester, const WereadHomeScreen(), connected: false);
      await tester.tap(find.text('扫码连接'));
      await tester.pumpAndSettle();
      expect(find.byType(WereadMobileHubScreen), findsOneWidget);
      expect(find.text('生成二维码'), findsOneWidget);
    },
  );

  testWidgets('recent public unfinished book and library tools', (
    tester,
  ) async {
    await _mount(tester, const WereadHomeScreen());
    expect(find.text('私密书籍'), findsNothing);
    expect(find.text('继续阅读').hitTestable(), findsOneWidget);
    expect(find.text('边城').hitTestable(), findsWidgets);
    expect(find.text('已读完').hitTestable(), findsNothing);
    await tester.tap(find.text('导入图书'));
    await tester.pumpAndSettle();
    expect(find.text('从已下载中选择'), findsOneWidget);
    expect(find.text('选择本机图书'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('阅读报告'));
    await tester.pumpAndSettle();
    expect(find.byType(WereadReadingReportScreen), findsOneWidget);
  });

  testWidgets('poster period, theme, and private title opt-in', (tester) async {
    final api = await _mount(tester, const WereadReadingReportScreen());
    expect(find.textContaining('边城'), findsNothing);
    await tester.tap(find.text('本月'));
    await tester.pumpAndSettle();
    expect(api.modes, ['weekly', 'monthly']);
    await tester.tap(find.text('月色'));
    await tester.pumpAndSettle();
    expect(
      find.image(const AssetImage('assets/landscape/night.webp')),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    // The title appears on the miniature cover and in the caption.
    expect(find.text('边城'), findsNWidgets(2));
    await tester.tap(find.text('本年'));
    await tester.pumpAndSettle();
    expect(find.text('边城'), findsNothing);
    expect(find.text('单月最长'), findsOneWidget);
  });

  test(
    'calendar periods keep gaps, exclude outliers and group annual data by month',
    () {
      int stamp(int m, int d) =>
          DateTime(2024, m, d).millisecondsSinceEpoch ~/ 1000;
      final report = ReadDataResponse(
        baseTime: stamp(2, 1),
        totalReadTime: 120,
        dailyReadTimes: {
          '${stamp(2, 29)}': 80,
          '${stamp(2, 2)}': 0,
          '${stamp(2, 1)}': 40,
          '${stamp(1, 31)}': 4,
          '${stamp(2, 3)}': -1,
          'invalid': 200,
        },
      );
      final month = ReadingSeries.fromReport(report, 'monthly');
      expect(month.values.length, 29);
      expect(month.values.take(3), [40, 0, null]);
      expect(month.values.last, 80);
      expect(month.peak, 80);
      expect(month.heights.first, .5);
      final year = ReadingSeries.fromReport(report, 'annually');
      expect(year.values.length, 12);
      expect(year.values.take(3), [4, 120, null]);
      expect(year.peak, 120);
    },
  );

  testWidgets(
    'ridge scrubbing changes the date without a new request and export hides the tooltip',
    (tester) async {
      final api = await _mount(tester, const WereadReadingReportScreen());
      final graph = find.byType(ReadingRidge);
      final bounds = tester.getRect(graph);
      await tester.tapAt(bounds.center);
      await tester.pumpAndSettle();
      expect(find.textContaining('·  43 分钟'), findsOneWidget);
      await tester.dragFrom(bounds.center, Offset(-bounds.width * .42, 0));
      await tester.pumpAndSettle();
      expect(find.textContaining('·  22 分钟'), findsOneWidget);
      expect(api.modes, ['weekly']);
      final poster = tester.widget<ReadingPoster>(find.byType(ReadingPoster));
      expect(tester.getSize(find.byType(ReadingPoster)), const Size(360, 480));
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: Center(
              child: ReadingPoster(
                data: poster.data,
                series: poster.series,
                night: false,
                name: '',
                book: null,
                exporting: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('·  22 分钟'), findsNothing);
      expect(find.text('43 分钟'), findsOneWidget);
    },
  );

  testWidgets(
    'late responses cannot replace a newer period and retry can return an empty period',
    (tester) async {
      final api = await _mount(tester, const WereadReadingReportScreen());
      final month = Completer<ReadDataResponse>();
      api.request = (mode) async {
        if (mode == 'monthly') return month.future;
        throw StateError('offline');
      };
      await tester.tap(find.text('本月'));
      await tester.pump();
      await tester.tap(find.text('本年'));
      await tester.pumpAndSettle();
      expect(find.text('阅读数据暂时无法获取'), findsOneWidget);
      api.request = (_) async =>
          const ReadDataResponse(baseTime: 0, totalReadTime: 0);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      month.complete(_data());
      await tester.pumpAndSettle();
      expect(find.text('这个周期还没有阅读记录'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(api.modes, ['weekly', 'monthly', 'annually', 'annually']);
    },
  );

  for (final page in const <Widget>[
    WereadHomeScreen(),
    WereadReadingReportScreen(),
    WereadMobileHubScreen(),
    DesktopLinkScreen(),
  ]) {
    testWidgets('narrow large type ${page.runtimeType}', (tester) async {
      await _mount(
        tester,
        page,
        scale: 1.6,
        dark: true,
        locale: const Locale('en'),
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -620));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}

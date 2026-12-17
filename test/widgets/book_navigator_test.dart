import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/screens/book_navigator/book_navigator_screen.dart';
import 'package:olib_mobile/screens/book_navigator/book_site.dart';
import 'package:olib_mobile/screens/book_navigator/site_browser.dart';
import 'package:olib_mobile/screens/book_navigator/site_tile.dart';
import 'package:olib_mobile/services/hive_service.dart';
import 'package:olib_mobile/theme/app_theme.dart';

class _WebPlatform extends InAppWebViewPlatform {
  late PlatformInAppWebViewWidgetCreationParams params;

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) {
    this.params = params;
    return _WebWidget(params);
  }
}

class _WebWidget extends PlatformInAppWebViewWidget {
  _WebWidget(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
  @override
  void dispose() {}
  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      throw UnimplementedError();
}

class _Controller implements InAppWebViewController {
  bool back = false;
  int reloads = 0;
  WebUri? retried;
  @override
  Future<void> loadUrl({
    required URLRequest urlRequest,
    Uri? iosAllowingReadAccessTo,
    WebUri? allowingReadAccessTo,
  }) async {
    retried = urlRequest.url;
  }

  @override
  Future<bool> canGoBack() async => back;
  @override
  Future<void> goBack() async {
    back = false;
  }

  @override
  Future<void> reload() async {
    reloads++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CatalogBundle extends CachingAssetBundle {
  _CatalogBundle(this.catalog);
  final String catalog;

  @override
  Future<ByteData> load(String key) => rootBundle.load(key);

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    if (key == '${BookSite.assets}/sites.json') return catalog;
    return super.loadString(key, cache: cache);
  }
}

Future<void> mount(
  WidgetTester tester, {
  bool dark = false,
  bool english = false,
}) async {
  tester.view.physicalSize = const Size(320, 680);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final catalog = await tester.runAsync(
    () => rootBundle.loadString('${BookSite.assets}/sites.json'),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      locale: Locale(english ? 'en' : 'zh'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: const [Locale('zh'), Locale('en')],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(english ? 1.5 : 1)),
        child: child!,
      ),
      home: DefaultAssetBundle(
        bundle: _CatalogBundle(catalog!),
        child: const BookNavigatorScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Hive.openBox(HiveService.settingsBoxName, bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  test(
    'mobile catalog stays aligned with the approved local prototype',
    () async {
      final source = await File(
        'prototypes/pages/book-navigator/sites.js',
      ).readAsString();
      final entries = jsonDecode(source.substring(source.indexOf('['))) as List;
      for (final entry in entries.cast<Map<String, dynamic>>()) {
        final logo = entry['logo'] as String?;
        if (logo != null) {
          entry['logo'] = logo
              .substring(0, logo.lastIndexOf('.'))
              .replaceAll('/', '-');
        }
      }
      final catalog = await rootBundle.loadString(
        '${BookSite.assets}/sites.json',
      );
      expect(jsonDecode(catalog), entries);
    },
  );

  test('every bundled logo exists and the catalog has unique URLs', () async {
    final sites = await BookSite.load(rootBundle);
    expect(sites.length, 143);
    expect(sites.map((s) => s.url).toSet(), hasLength(sites.length));
    expect(sites.where((s) => s.official), hasLength(68));
    expect(sites.where((s) => s.group == '权威'), hasLength(9));
    final assets = (await AssetManifest.loadFromAssetBundle(
      rootBundle,
    )).listAssets();
    for (final site in sites) {
      if (site.logo != null) {
        expect(assets, contains('${BookSite.assets}/logos/${site.logo}.png'));
      }
    }
  });

  testWidgets('filter, reset and persist a favorite after reopening', (
    tester,
  ) async {
    await mount(tester);
    expect(find.text('搜索 143 项资源'), findsOneWidget);
    await tester.tap(find.text('仅官方'));
    await tester.pumpAndSettle();
    expect(find.text('搜索 68 项资源'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'arXiv');
    await tester.pumpAndSettle();
    expect(find.byType(SiteTile), findsNothing);
    await tester.tap(find.text('查看全部网站'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '敦煌');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('收藏数字敦煌'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await mount(tester, dark: true);
    await tester.tap(find.text('收藏'));
    await tester.pumpAndSettle();
    expect(find.byType(SiteTile), findsOneWidget);
    await tester.tap(find.byTooltip('取消收藏数字敦煌'));
    await tester.pumpAndSettle();
    expect(find.byType(SiteTile), findsNothing);
    await tester.ensureVisible(find.text('权威'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('权威'));
    await tester.pumpAndSettle();
    expect(find.text('搜索 9 项资源'), findsOneWidget);
  });

  testWidgets(
    'English controls on a narrow screen with keyboard and large text',
    (tester) async {
      await mount(tester, english: true);
      tester.view.viewInsets = const FakeViewPadding(bottom: 310);
      await tester.enterText(find.byType(TextField), 'genesis');
      await tester.pumpAndSettle();
      expect(find.text('Access may vary by region'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'browser tracks the current link, navigates back and preserves filters',
    (tester) async {
      final platform = _WebPlatform();
      InAppWebViewPlatform.instance = platform;
      await mount(tester);
      await tester.tap(find.text('仅官方'));
      await tester.enterText(find.byType(TextField), '敦煌');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SiteTile));
      await tester.pump();
      final controller = _Controller();
      final params = platform.params;
      final initial = params.initialUrlRequest!.url!;
      expect(initial.host, 'www.e-dunhuang.com');
      params.onWebViewCreated!(controller);
      params.onLoadStop!(controller, initial);
      await tester.pumpAndSettle();
      expect(find.byType(InAppWebView), findsOneWidget);
      controller.back = true;
      final next = WebUri('https://www.e-dunhuang.com/cave?id=1#detail');
      params.onUpdateVisitedHistory!(controller, next, false);
      await tester.pumpAndSettle();
      Future<void> menu() async {
        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();
        expect(find.text('用浏览器打开'), findsOneWidget);
      }

      await menu();
      await tester.tap(find.text('刷新'));
      await tester.pumpAndSettle();
      expect(controller.reloads, 1);
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await menu();
      await tester.tap(find.text('复制链接'));
      await tester.pumpAndSettle();
      expect(copied, next.toString());
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(controller.back, isFalse);
      expect(find.byType(SiteBrowser), findsOneWidget);
      params.onLoadStop!(controller, initial);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(SiteBrowser), findsNothing);
      expect(find.text('敦煌'), findsOneWidget);
      expect(find.text('搜索 68 项资源'), findsOneWidget);
    },
  );

  testWidgets('retry a failed page and close back to the same list offset', (
    tester,
  ) async {
    final platform = _WebPlatform();
    InAppWebViewPlatform.instance = platform;
    await mount(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -480));
    await tester.pumpAndSettle();
    final tile = find.byType(SiteTile).hitTestable().first;
    final offset = tester.getTopLeft(tile);
    final name = tester.widget<SiteTile>(tile).site.name;
    await tester.tap(tile);
    await tester.pump();
    final params = platform.params;
    final controller = _Controller()..back = true;
    params.onWebViewCreated!(controller);
    final url = WebUri('https://www.nlc.cn/catalog');
    params.onUpdateVisitedHistory!(controller, url, false);
    params.onReceivedHttpError!(
      controller,
      WebResourceRequest(url: url, isForMainFrame: true),
      WebResourceResponse(statusCode: 503),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('重试'));
    expect(controller.retried, url);
    params.onLoadStart!(controller, url);
    params.onLoadStop!(controller, url);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('关闭网页'));
    await tester.pumpAndSettle();
    expect(tester.widget<SiteTile>(tile).site.name, name);
    expect(tester.getTopLeft(tile), offset);
  });

  testWidgets('WeRead opens only in the official app', (tester) async {
    await mount(tester);
    await tester.enterText(find.byType(TextField), '微信读书');
    await tester.pumpAndSettle();
    final tile = tester.widget<SiteTile>(find.byType(SiteTile));
    expect(tile.site.opensOfficialApp, isTrue);
    tile.onOpen();
    await tester.pumpAndSettle();
    expect(find.byType(SiteBrowser), findsNothing);
    expect(BookSite.isWeRead(Uri.parse('https://i.weread.qq.com/')), isTrue);
    expect(
      BookSite.isWeRead(Uri.parse('https://weread.qq.com.example.org/')),
      isFalse,
    );
  });
}

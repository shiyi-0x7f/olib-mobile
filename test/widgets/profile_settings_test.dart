import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/providers/auth_provider.dart';
import 'package:olib_mobile/providers/books_provider.dart';
import 'package:olib_mobile/providers/domain_provider.dart';
import 'package:olib_mobile/providers/settings_provider.dart';
import 'package:olib_mobile/providers/zlibrary_provider.dart';
import 'package:olib_mobile/routes/app_routes.dart';
import 'package:olib_mobile/screens/home/profile_tab.dart';
import 'package:olib_mobile/screens/prescriber/ai_config_screen.dart';
import 'package:olib_mobile/screens/settings/settings_screen.dart';
import 'package:olib_mobile/services/ai/ai_settings.dart';
import 'package:olib_mobile/theme/app_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _user = User(
  id: '1',
  name: '拾壹',
  email: 'reader@example.com',
  remixUserkey: '',
  downloadsToday: 3,
  downloadsLimit: 10,
);

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  Future<List<Map<dynamic, dynamic>>> getSavedAccounts() async => [
    {'userId': '2', 'name': '另一个账号'},
  ];

  @override
  Future<bool> switchAccount(Map<String, dynamic> account) async {
    state = AuthState(
      user: _user.copyWith(id: account['userId'], name: account['name']),
    );
    return true;
  }

  @override
  Future<void> logout() async => state = AuthState();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api implements ZLibraryApi {
  int requests = 0;
  @override
  Future<ApiResponse<List<Book>>> getUserDownloaded({
    String? order,
    int? page,
    int? limit,
  }) async {
    requests++;
    return ApiResponse.success([Book(id: requests, title: 'Book $requests')]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Domain extends StateNotifier<String> implements DomainNotifier {
  _Domain() : super(defaultDomain);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<ProviderContainer> _mount(
  WidgetTester tester, {
  AuthState? auth,
  Size size = const Size(390, 780),
  Locale locale = const Locale('zh'),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((_) => _Auth(auth ?? AuthState(user: _user))),
        domainProvider.overrideWith((_) => _Domain()),
        zlibraryApiProvider.overrideWithValue(_Api()),
      ],
      child: Consumer(
        builder: (context, ref, _) {
          final mode = ref.watch(themeModeProvider);
          return MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.values.byName(mode.name),
            locale: ref.watch(localeProvider) ?? locale,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const ProfileTab(),
            routes: {
              AppRoutes.settings: (_) => const SettingsScreen(),
              AppRoutes.aiConfig: (_) => const AiConfigScreen(),
              for (final route in [
                AppRoutes.downloads,
                AppRoutes.history,
                AppRoutes.login,
                AppRoutes.feedback,
              ])
                route: (_) => Scaffold(body: Text(route)),
            },
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(ProfileTab)));
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    PackageInfo.setMockInitialValues(
      appName: 'Olib',
      packageName: 'olib',
      version: '1.7.1',
      buildNumber: '1',
      buildSignature: '',
    );
    await Hive.openBox('settings', bytes: Uint8List(0));
    await Hive.openBox('auth', bytes: Uint8List(0));
  });
  setUp(() async {
    await Hive.box('settings').clear();
    await Hive.box('auth').clear();
  });
  tearDownAll(Hive.close);

  testWidgets(
    'profile owns account management and refreshes cloud history after a switch',
    (tester) async {
      final scope = await _mount(tester);
      final header = tester.getRect(find.byType(Image).first);
      expect(header.contains(tester.getCenter(find.text(_user.name))), isTrue);
      expect(header.contains(tester.getCenter(find.text(_user.email))), isTrue);
      expect(find.text('今日剩 7 次'), findsOneWidget);
      expect(find.byTooltip('分享应用'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNWidgets(10));
      expect(
        tester
            .widgetList<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .where((bar) => bar.value == 1),
        hasLength(7),
      );
      expect(find.byTooltip('设置'), findsNothing);
      expect(find.text('设置'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('设置')).dy,
        greaterThan(tester.getBottomLeft(find.text('本地下载')).dy),
      );
      expect(find.text('电脑联动'), findsNothing);
      expect((await scope.read(downloadedBooksProvider.future)).single.id, 1);
      await _tap(tester, find.text(_user.name));
      expect(find.text('账号管理'), findsOneWidget);
      expect(find.text('添加其他账号'), findsOneWidget);
      await _tap(tester, find.text('另一个账号'));
      expect(find.text(_user.name), findsNothing);
      expect(find.text('另一个账号'), findsOneWidget);
      expect((await scope.read(downloadedBooksProvider.future)).single.id, 2);
      for (final (label, route) in [
        ('本地下载', AppRoutes.downloads),
        ('云端记录', AppRoutes.history),
        ('意见反馈', AppRoutes.feedback),
      ]) {
        await _tap(tester, find.text(label));
        expect(find.text(route), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      await _tap(tester, find.text('退出登录'));
      await _tap(tester, find.text('取消'));
      expect(scope.read(authProvider).isAuthenticated, isTrue);
      await _tap(tester, find.text('退出登录'));
      await _tap(tester, find.widgetWithText(FilledButton, '退出登录'));
      expect(find.text(AppRoutes.login), findsOneWidget);
      expect(scope.read(authProvider).isAuthenticated, isFalse);
    },
  );

  testWidgets('AI settings opens directly from the profile without login', (
    tester,
  ) async {
    await _mount(tester, auth: AuthState());
    expect(find.text('去配置'), findsOneWidget);
    await tester.tap(find.text('去配置'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AiConfigScreen), findsOneWidget);
    expect(find.textContaining('首次使用 AI 寻书'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('AI 设置'), findsOneWidget);
  });

  for (final pending in [true, false]) {
    testWidgets('AI status indicates a pending test: $pending', (tester) async {
      await AiSettingsStore().save(
        AiSettings(
          provider: 'custom',
          baseUrl: 'https://example.invalid',
          model: 'sample',
          apiKey: 'placeholder',
          needsTest: pending,
        ),
      );
      await _mount(tester);
      expect(find.text(pending ? '待验证' : '已配置'), findsOneWidget);
      expect(find.text('去配置'), findsNothing);
    });
  }

  testWidgets('incomplete quota data never implies free downloads', (
    tester,
  ) async {
    await _mount(
      tester,
      auth: AuthState(user: _user.copyWith(downloadsLimit: null)),
    );
    expect(find.text('暂时无法获取下载额度'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('exhausted quota is clamped at zero', (tester) async {
    await _mount(
      tester,
      auth: AuthState(user: _user.copyWith(downloadsToday: 12)),
    );
    expect(find.text('今日剩 0 次'), findsOneWidget);
    expect(
      tester
          .widgetList<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .every((bar) => bar.value == 0),
      isTrue,
    );
  });

  testWidgets('guest retains local downloads and signs in for cloud history', (
    tester,
  ) async {
    await _mount(tester, auth: AuthState());
    expect(find.text('登录'), findsOneWidget);
    expect(find.text('下载额度'), findsNothing);
    expect(find.text('退出登录'), findsNothing);
    expect(find.text('v1.7.1'), findsOneWidget);
    await _tap(tester, find.byIcon(Icons.settings_outlined));
    expect(find.byType(SettingsScreen), findsOneWidget);
    await _tap(tester, find.byType(BackButton));
    await _tap(tester, find.text('本地下载'));
    expect(find.text(AppRoutes.downloads), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('云端记录'));
    expect(find.text(AppRoutes.login), findsOneWidget);
  });

  testWidgets('profile shows the version and opens credits in one tap', (
    tester,
  ) async {
    await _mount(tester);
    expect(find.text('关于 Olib'), findsOneWidget);
    expect(find.text('v1.7.1'), findsOneWidget);
    await _tap(tester, find.text('v1.7.1'));
    expect(find.textContaining('壳软件'), findsOneWidget);
    expect(find.text('开源致谢'), findsOneWidget);
    expect(find.text('heartleo/zlib'), findsOneWidget);
    expect(find.text('Flutter'), findsOneWidget);
    expect(find.text('Olib 源码'), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
    await _tap(tester, find.byTooltip('关闭'));
    expect(find.byType(ProfileTab), findsOneWidget);
  });

  testWidgets(
    'settings has one of each preference, with no profile or history',
    (tester) async {
      final scope = await _mount(tester);
      await _tap(tester, find.text('设置'));
      expect(find.text(_user.name), findsNothing);
      expect(find.textContaining('下载历史'), findsNothing);
      expect(find.text('退出登录'), findsNothing);
      expect(find.text('语言'), findsOneWidget);
      expect(find.text('线路 1'), findsOneWidget);
      expect(find.text('v1.7.1'), findsNothing);
      expect(find.text('关于 Olib'), findsNothing);
      expect(
        find.image(const AssetImage('assets/landscape/day.webp')),
        findsNWidgets(2),
      );
      expect(
        find.image(const AssetImage('assets/landscape/night.webp')),
        findsNWidgets(2),
      );
      await _tap(
        tester,
        find.image(const AssetImage('assets/landscape/day.webp')).first,
      );
      expect(scope.read(themeModeProvider), AppThemeMode.light);
      await _tap(
        tester,
        find.image(const AssetImage('assets/landscape/night.webp')).last,
      );
      expect(scope.read(themeModeProvider), AppThemeMode.system);
      await _tap(tester, find.text('深色'));
      expect(scope.read(themeModeProvider), AppThemeMode.dark);
      await _tap(tester, find.text('语言'));
      await _tap(tester, find.text('English'));
      expect(find.text('Settings'), findsOneWidget);
      expect(scope.read(localeProvider), const Locale('en'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Me'), findsOneWidget);
      expect(find.text('Dark · English'), findsOneWidget);
      expect(find.text('AI settings'), findsOneWidget);
    },
  );

  testWidgets(
    'narrow layout handles large type, long names and offline quota',
    (tester) async {
      await _mount(
        tester,
        auth: AuthState(
          user: _user.copyWith(
            name: 'A long display name that overflows the available space',
          ),
          lineUnavailable: true,
        ),
        size: const Size(320, 640),
        scale: 1.6,
        locale: const Locale('en'),
      );
      expect(find.textContaining('Offline'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Cloud history')).dy,
        greaterThan(tester.getBottomLeft(find.text('Local downloads')).dy),
      );
      expect(find.textContaining('left today'), findsNothing);
      await _tap(tester, find.text('Settings'));
      await _tap(tester, find.text('Dark'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('About Olib'));
      expect(find.textContaining('open-source wrapper'), findsOneWidget);
      await tester.ensureVisible(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(find.text('Check for updates').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/providers/auth_provider.dart';
import 'package:olib_mobile/providers/domain_provider.dart';
import 'package:olib_mobile/routes/app_routes.dart';
import 'package:olib_mobile/screens/auth/login_screen.dart';
import 'package:olib_mobile/theme/app_theme.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth({this.saved = false}) : super(AuthState());
  final bool saved;
  int submissions = 0;

  @override
  Future<List<Map<dynamic, dynamic>>> getSavedAccounts() async => [
    if (saved)
      {
        'userId': '1',
        'name': '小舟',
        'email': 'reader@example.com',
        'password': 'sample',
      },
  ];

  @override
  Future<bool> login(String email, String password) async {
    submissions++;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Domain extends StateNotifier<String> implements DomainNotifier {
  _Domain() : super(defaultDomain);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_Auth> _mount(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  bool saved = false,
  bool adding = false,
  bool dark = false,
  double scale = 1,
  Locale locale = const Locale('zh'),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final auth = _Auth(saved: saved);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((_) => auth),
        domainProvider.overrideWith((_) => _Domain()),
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
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: LoginScreen(addAccountMode: adding),
        routes: {AppRoutes.home: (_) => const Scaffold(body: Text('home'))},
      ),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Hive.openBox('settings', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);

  testWidgets('validates in Chinese and submits from the password field', (
    tester,
  ) async {
    final auth = await _mount(tester);
    expect(
      find.image(const AssetImage('assets/splash/day.webp')),
      findsOneWidget,
    );
    await tester.tap(find.text('登录'));
    await tester.pumpAndSettle();
    expect(find.text('请输入邮箱'), findsOneWidget);
    expect(find.text('请输入密码'), findsOneWidget);
    expect(auth.submissions, 0);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'reader@example.com');
    await tester.enterText(fields.last, 'sample');
    await tester.tap(find.byTooltip('显示密码'));
    await tester.pump();
    expect(
      tester.widget<EditableText>(find.byType(EditableText).last).obscureText,
      isFalse,
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(auth.submissions, 1);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets(
    'prefills saved credentials and keeps account management accessible',
    (tester) async {
      await _mount(tester, saved: true, dark: true);
      expect(
        find.image(const AssetImage('assets/splash/night.webp')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .controller
            .text,
        'reader@example.com',
      );
      expect(
        tester.widget<EditableText>(find.byType(EditableText).last).obscureText,
        isTrue,
      );
      await tester.tap(find.textContaining('切换或管理账号'));
      await tester.pumpAndSettle();
      expect(find.text('账号管理'), findsOneWidget);
    },
  );

  testWidgets(
    'added accounts start empty and small screens can scroll past the keyboard',
    (tester) async {
      await _mount(
        tester,
        size: const Size(320, 568),
        saved: true,
        adding: true,
        scale: 1.4,
        locale: const Locale('en'),
      );
      for (final field in tester.widgetList<EditableText>(
        find.byType(EditableText),
      )) {
        expect(field.controller.text, isEmpty);
      }
      tester.view.viewInsets = const FakeViewPadding(bottom: 230);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Login'));
      await tester.pumpAndSettle();
      expect(find.text('Login').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('landscape supports line selection and guest entry', (
    tester,
  ) async {
    final auth = await _mount(tester, size: const Size(844, 390));
    await tester.tap(find.text('线路 1'));
    // Untested lines keep animating while the dialog is open.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('选择线路'), findsOneWidget);
    Navigator.of(tester.element(find.text('选择线路'))).pop();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('跳过登录，先逛逛'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跳过登录，先逛逛'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(auth.submissions, 0);
  });
}

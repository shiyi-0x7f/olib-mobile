import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/models/feedback.dart';
import 'package:olib_mobile/providers/backend_auth_provider.dart';
import 'package:olib_mobile/providers/feedback_provider.dart';
import 'package:olib_mobile/routes/app_routes.dart';
import 'package:olib_mobile/screens/feedback/feedback_screen.dart';
import 'package:olib_mobile/screens/feedback/my_feedback_screen.dart';
import 'package:olib_mobile/services/feedback_api.dart';
import 'package:olib_mobile/theme/app_theme.dart';

const _authorized = BackendAuthState(
  status: BackendAuthStatus.authorized,
  jwt: 'testing',
);

class _Auth extends StateNotifier<BackendAuthState>
    implements BackendAuthNotifier {
  _Auth(super.state);
  void signIn() => state = _authorized;
  @override
  Future<void> logout() async =>
      state = const BackendAuthState(status: BackendAuthStatus.unauthorized);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api implements FeedbackApi {
  final sent = <Map<String, dynamic>>[];
  bool fail = false;
  bool expired = false;
  List<MyFeedbackItem> items = [
    MyFeedbackItem(
      id: 1,
      type: 'bug',
      area: 'download',
      title: '切换网络后无法继续下载',
      status: 'resolved',
      issueStatus: 'fixed',
      fixedInVersion: '1.7.1',
      appVersion: '1.7.0',
      createdAt: DateTime(2026, 11, 22, 20, 14),
    ),
    MyFeedbackItem(
      id: 2,
      type: 'feature',
      area: 'shelf',
      title: '希望书架可以按作者分组',
      status: 'new',
      appVersion: '1.7.1',
      createdAt: DateTime(2026, 12, 14, 9, 35),
    ),
    MyFeedbackItem(
      id: 3,
      type: 'ux',
      area: 'reader',
      title: '阅读器夜间模式的背景有点亮',
      status: 'triaged',
      issueStatus: 'in_progress',
      appVersion: '1.7.1',
      createdAt: DateTime(2026, 12, 10, 17, 4),
    ),
  ];

  @override
  Future<Map<String, dynamic>> submit({
    required String token,
    required Map<String, dynamic> body,
  }) async {
    sent.add(body);
    if (fail) throw const FeedbackApiException(null, 'offline');
    return {'id': 1};
  }

  @override
  Future<List<MyFeedbackItem>> listMine({
    required String token,
    int page = 1,
    int pageSize = 50,
  }) async {
    if (expired) throw const FeedbackApiException(401, 'expired');
    return items;
  }
}

Future<_Api> _mount(
  WidgetTester tester, {
  FeedbackPrefill? prefill,
  bool signedIn = true,
  bool dark = false,
  bool english = false,
  double scale = 1,
}) async {
  final api = _Api();
  final auth = _Auth(
    signedIn
        ? _authorized
        : const BackendAuthState(status: BackendAuthStatus.unauthorized),
  );
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = scale > 1
      ? const Size(320, 640)
      : const Size(390, 844);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendAuthProvider.overrideWith((_) => auth),
        feedbackApiProvider.overrideWithValue(api),
        deviceDiagnosticsProvider.overrideWith(
          (_) async => const DeviceDiagnostics(
            platform: 'android',
            deviceModel: 'Pixel 9',
            osVersion: 'Android 15',
            appVersion: '1.7.1',
          ),
        ),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        locale: Locale(english ? 'en' : 'zh'),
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
        routes: {
          AppRoutes.feedback: (_) => FeedbackScreen(prefill: prefill),
          AppRoutes.myFeedback: (_) => const MyFeedbackScreen(),
          AppRoutes.qrAuth: (ctx) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  auth.signIn();
                  api.expired = false;
                  Navigator.pop(ctx, true);
                },
                child: const Text('Authorize'),
              ),
            ),
          ),
        },
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.pushNamed(ctx, AppRoutes.feedback),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, 'Open');
  return api;
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Hive.openBox('settings', bytes: Uint8List(0));
  });
  setUp(() => Hive.box('settings').clear());
  tearDownAll(Hive.close);

  testWidgets(
    'validates missing fields, clears impact, signs in and submits only once',
    (tester) async {
      final api = await _mount(tester, signedIn: false);
      await _tap(tester, '提交反馈');
      expect(find.text('请写下遇到的问题或建议'), findsOneWidget);
      expect(find.text('请选择反馈类型和涉及功能'), findsOneWidget);
      expect(api.sent, isEmpty);
      await tester.enterText(find.byType(TextField), '支持作者分组\n在书架中使用');
      await _tap(tester, '反馈类型');
      await _tap(tester, '功能异常');
      await _tap(tester, '选填');
      await _tap(tester, '影响使用');
      await _tap(tester, '功能异常');
      await _tap(tester, '功能建议');
      expect(find.text('影响程度'), findsNothing);
      await _tap(tester, '涉及功能');
      await _tap(tester, '书架收藏');
      await _tap(tester, '提交反馈');
      expect(api.sent, isEmpty);
      await _tap(tester, 'Authorize');
      final body = api.sent.single;
      expect(body['title'], '支持作者分组');
      expect(body['area'], 'shelf');
      expect(body['type'], 'feature');
      expect(body.containsKey('severity'), isFalse);
      expect(body.containsKey('device_model'), isFalse);
      expect(body['diagnostics_consent'], isFalse);
      await _tap(tester, '查看我的反馈');
      expect(find.text('已修复于 v1.7.1'), findsOneWidget);
    },
  );

  testWidgets('retry retains prefill, impact, consent and idempotency key', (
    tester,
  ) async {
    final api = await _mount(
      tester,
      dark: true,
      prefill: const FeedbackPrefill(
        area: 'download',
        summary: '下载失败',
        errorDetail: '超时',
      ),
    );
    expect(find.text('下载失败\n\n超时'), findsOneWidget);
    await _tap(tester, '选填');
    await _tap(tester, '完全用不了');
    await _tap(tester, '附带设备信息');
    api.fail = true;
    await _tap(tester, '提交反馈');
    expect(find.text('网络连接失败，请检查网络后重试'), findsOneWidget);
    api.fail = false;
    await _tap(tester, '提交反馈');
    expect(api.sent.length, 2);
    expect(api.sent.first, api.sent.last);
    expect(api.sent.last['severity'], 'blocker');
    expect(api.sent.last['device_model'], 'Pixel 9');
    expect(api.sent.last['os_version'], 'Android 15');
    await _tap(tester, '完成');
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('history is sorted and returns to the existing draft', (
    tester,
  ) async {
    await _mount(tester);
    await tester.enterText(find.byType(TextField), '尚未提交');
    await _tap(tester, '我的反馈');
    expect(
      tester.getTopLeft(find.text('待处理')).dy,
      lessThan(tester.getTopLeft(find.text('修复中')).dy),
    );
    expect(find.text('2026 年 11 月'), findsOneWidget);
    await tester.tap(find.byTooltip('写反馈'));
    await tester.pumpAndSettle();
    expect(find.text('尚未提交'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, '继续填写');
    expect(find.text('尚未提交'), findsOneWidget);
  });

  testWidgets('expired history session reauthorizes and reloads', (
    tester,
  ) async {
    final api = await _mount(tester);
    api.expired = true;
    await _tap(tester, '我的反馈');
    await _tap(tester, '重新扫码');
    await _tap(tester, 'Authorize');
    expect(find.text('已修复于 v1.7.1'), findsOneWidget);
  });

  testWidgets('large English layout fits a narrow phone and preserves focus', (
    tester,
  ) async {
    await _mount(
      tester,
      english: true,
      scale: 1.6,
      dark: true,
      prefill: const FeedbackPrefill(area: 'book_detail'),
    );
    await tester.enterText(find.byType(TextField), 'Typed draft');
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(find.text('Typed draft'), findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await _tap(tester, 'Mine');
    await tester.scrollUntilVisible(
      find.text('Fixed in v1.7.1'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Fixed in v1.7.1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

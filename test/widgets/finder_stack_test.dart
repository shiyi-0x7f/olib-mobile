import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:olib_mobile/models/prescription.dart';
import 'package:olib_mobile/providers/ai_settings_provider.dart';
import 'package:olib_mobile/providers/auth_provider.dart';
import 'package:olib_mobile/providers/books_provider.dart';
import 'package:olib_mobile/providers/zlibrary_provider.dart';
import 'package:olib_mobile/routes/app_routes.dart';
import 'package:olib_mobile/screens/prescriber/ai_config_screen.dart';
import 'package:olib_mobile/screens/prescriber/finder_journal.dart';
import 'package:olib_mobile/screens/prescriber/prescriber_screen.dart';
import 'package:olib_mobile/services/ai/ai_client.dart';
import 'package:olib_mobile/services/ai/ai_settings.dart';
import 'package:olib_mobile/theme/app_theme.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Shelf extends StateNotifier<AsyncValue<List<Book>>>
    implements SavedBooksNotifier {
  _Shelf() : super(const AsyncData([]));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Catalog implements ZLibraryApi {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected catalog request');
}

class _Client extends AiClient {
  int tests = 0;
  bool failTest = false;
  final prompts = <String>[];
  final counts = <int?>[];
  @override
  Future<void> test(AiSettings s) async {
    tests++;
    if (failTest) throw const AiServiceException('测试未通过');
  }

  @override
  Future<ReadingBag> findBooks(
    AiSettings s,
    String input,
    String inputType, {
    int? tipCount,
    CancelToken? cancelToken,
  }) async {
    prompts.add(input);
    counts.add(tipCount);
    return ReadingBag(
      diagnosis: '推荐理由',
      tips: [
        ReadingTip(
          bookName: '山居岁月',
          author: '彼得·梅尔',
          reason: '感受自然',
          category: '随笔',
          matchedBook: const Book(id: 1, title: '山居岁月'),
        ),
      ],
    );
  }
}

Future<void> _mount(
  WidgetTester tester,
  _Client client, {
  bool reduced = false,
  double width = 390,
  bool dark = false,
}) async {
  tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((_) => _Auth()),
        aiClientProvider.overrideWithValue(client),
        zlibraryApiProvider.overrideWithValue(_Catalog()),
        savedBooksProvider.overrideWith((_) => _Shelf()),
        recommendedBooksProvider.overrideWith((_) async => []),
      ],
      child: MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: const [Locale('zh')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        ),
        home: const PrescriberScreen(),
        routes: {AppRoutes.aiConfig: (_) => const AiConfigScreen()},
      ),
    ),
  );
  await _tick(tester);
}

Future<void> _tick(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 1100));
  await t.pump(const Duration(milliseconds: 500));
}

final swap = find.byKey(const Key('switchFinder'));
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    await Hive.openBox('settings', bytes: Uint8List(0));
    await Hive.openBox('auth', bytes: Uint8List(0));
  });
  tearDown(() => Hive.close());

  test('draw pool excludes saved and previously drawn titles', () {
    final deck = FinderDeck();
    const saved = Book(id: 1, title: '已收藏');
    final books = List.generate(12, (i) => Book(id: 20 + i, title: '书目$i'));
    final history = <ReadingTip>[];
    for (var i = 0; i < 12; i++) {
      deck.deal([...books, saved], [saved], history);
      final chosen = deck.draw(0);
      expect(chosen.bookName, isNot(saved.title));
      expect(history.any((t) => t.bookName == chosen.bookName), isFalse);
      history.insert(0, chosen);
    }
  });

  testWidgets('unconfigured AI guides to settings and cancel keeps the draw', (
    tester,
  ) async {
    final client = _Client();
    await _mount(tester, client);
    await tester.drag(
      find.byKey(const Key('oracleFan')),
      const Offset(-115, 0),
    );
    await _tick(tester);
    await tester.tap(find.byKey(const Key('drawCenter')));
    await _tick(tester);
    final title = FinderJournal('guest').draws.single.bookName;
    expect(find.text(title), findsWidgets);
    await tester.tap(swap);
    await _tick(tester);
    expect(find.byType(AiConfigScreen), findsOneWidget);
    expect(find.textContaining('首次使用 AI 寻书'), findsOneWidget);
    expect(client.prompts, isEmpty);
    await tester.binding.handlePopRoute();
    await _tick(tester);
    expect(find.text(title), findsWidgets);
    await tester.tap(find.text('再抽一本'));
    await _tick(tester);
    await tester.tap(find.byKey(const Key('drawCenter')));
    await _tick(tester);
    expect(FinderJournal('guest').draws.first.bookName, isNot(title));
  });

  testWidgets(
    'save and test opens AI, preserves drafts and results across swaps',
    (tester) async {
      final client = _Client();
      await _mount(tester, client);
      await tester.tap(swap);
      await _tick(tester);
      await tester.enterText(find.byKey(const Key('apiKey')), 'test-only');
      await tester.enterText(find.byKey(const Key('aiModel')), 'test-model');
      await tester.ensureVisible(find.text('保存并测试'));
      await tester.tap(find.text('保存并测试'));
      await _tick(tester);
      expect(client.tests, 1);
      expect(client.prompts, isEmpty);
      final input = find.byKey(const Key('finderInput'));
      await tester.enterText(input, '想去远方');
      await _tick(tester);
      await tester.tap(swap);
      await _tick(tester);
      await tester.tap(swap);
      await _tick(tester);
      expect(tester.widget<TextField>(input).controller!.text, '想去远方');
      await tester.tap(find.byKey(const Key('submitFinder')));
      await _tick(tester);
      expect(client.prompts, ['想去远方']);
      expect(find.text('为你挑了 1 本'), findsOneWidget);
      await tester.tap(swap);
      await _tick(tester);
      await tester.tap(swap);
      await _tick(tester);
      expect(find.text('为你挑了 1 本'), findsOneWidget);
      await tester.tap(find.text('继续追问'));
      await _tick(tester);
      await tester.enterText(find.byType(TextField), '更短的');
      await tester.tap(find.text('更新书单'));
      await _tick(tester);
      expect(client.prompts.last, contains('更短的'));
      expect(client.prompts.last, contains('山居岁月'));
      expect(FinderJournal('guest').queries.length, 2);
    },
  );
  testWidgets('failed setup remains editable and does not bypass guidance', (
    tester,
  ) async {
    final client = _Client()..failTest = true;
    await _mount(tester, client);
    await tester.tap(swap);
    await _tick(tester);
    await tester.enterText(find.byKey(const Key('apiKey')), 'test-only');
    await tester.enterText(find.byKey(const Key('aiModel')), 'test-model');
    await tester.tap(find.text('保存并测试'));
    await _tick(tester);
    expect(AiSettingsStore().load()!.isComplete, isFalse);
    expect(find.text('测试未通过'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _tick(tester);
    await tester.tap(swap);
    await _tick(tester);
    expect(find.textContaining('上次连接未通过'), findsOneWidget);
    client.failTest = false;
    await tester.tap(find.text('保存并测试'));
    await _tick(tester);
    expect(find.byKey(const Key('finderInput')), findsOneWidget);
    expect(AiSettingsStore().load()!.isComplete, isTrue);
    expect(client.prompts, isEmpty);
  });

  const settings = AiSettings(
    provider: 'siliconflow',
    baseUrl: 'https://api.siliconflow.cn/v1',
    apiKey: 'test-only',
    model: 'mock',
  );

  testWidgets('keyboard resizing keeps the same composing input connection', (
    tester,
  ) async {
    await AiSettingsStore().save(settings);
    final client = _Client();
    await _mount(tester, client);
    await tester.tap(swap);
    await _tick(tester);
    final input = find.byKey(const Key('finderInput'));
    await tester.tap(input);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    final field = tester.widget<TextField>(input);
    const composing = TextEditingValue(
      text: '想读shu',
      selection: TextSelection.collapsed(offset: 5),
      composing: TextRange(start: 2, end: 5),
    );
    tester.testTextInput.updateEditingValue(composing);
    await tester.pump();
    tester.testTextInput.log.clear();

    for (final height in [150.0, 305.0, 345.0, 300.0, 370.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: height);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(field.focusNode!.hasPrimaryFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(field.controller!.value, composing);
    }
    await _tick(tester);
    final methods = tester.testTextInput.log.map((call) => call.method);
    expect(methods, isNot(contains('TextInput.clearClient')));
    expect(methods, isNot(contains('TextInput.setClient')));
    expect(methods, isNot(contains('TextInput.hide')));
    tester.testTextInput.enterText('想读书');
    await tester.pump();
    await tester.tap(find.byKey(const Key('submitFinder')));
    await _tick(tester);
    expect(client.prompts, ['想读书']);
  });

  testWidgets('configured narrow screen handles keyboard and reduced motion', (
    tester,
  ) async {
    await AiSettingsStore().save(settings);
    final client = _Client();
    await _mount(tester, client, reduced: true, width: 320, dark: true);
    await tester.tap(swap);
    await _tick(tester);
    expect(find.byType(AiConfigScreen), findsNothing);
    tester.view.padding = const FakeViewPadding(top: 24);
    await tester.pump();
    final input = find.byKey(const Key('finderInput'));
    await tester.tap(input);
    tester.view.viewInsets = const FakeViewPadding(bottom: 275);
    await _tick(tester);
    expect(tester.takeException(), isNull);
    expect(tester.testTextInput.isVisible, isTrue);
    final submit = find.byKey(const Key('submitFinder'));
    expect(submit.hitTestable(), findsOneWidget);
    final list = find.ancestor(of: input, matching: find.byType(ListView));
    expect(
      tester.getRect(submit).bottom,
      lessThanOrEqualTo(tester.getRect(list).bottom),
    );
    final bounds = tester.getRect(input);
    tester.view.viewInsets = const FakeViewPadding(bottom: 255);
    await _tick(tester);
    expect(tester.getRect(input), bounds);
    expect(tester.testTextInput.isVisible, isTrue);
    tester.view.resetViewInsets();
    await _tick(tester);
    await tester.tap(find.byKey(const Key('finderSettings')));
    await _tick(tester);
    expect(find.text('API Key'), findsOneWidget);
    expect(find.byKey(const Key('serviceUrl')), findsNothing);
    await tester.tap(find.byKey(const Key('chooseProvider')));
    await _tick(tester);
    await tester.ensureVisible(find.text('自定义服务'));
    await tester.tap(find.text('自定义服务'));
    await _tick(tester);
    expect(find.byKey(const Key('serviceUrl')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('serviceUrl')),
      'https://custom.invalid/v1',
    );
    await tester.tap(find.text('保存并测试'));
    await _tick(tester);
    expect(find.text('请填写 API Key'), findsOneWidget);
    expect(client.tests, 0);
  });
}

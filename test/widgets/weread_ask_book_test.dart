import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/providers/weread_provider.dart';
import 'package:olib_mobile/screens/weread/weread_ask_book_screen.dart';
import 'package:olib_mobile/screens/weread/widgets/weread_answer_text.dart';
import 'package:olib_mobile/screens/weread/widgets/weread_markdown_answer.dart';
import 'package:olib_mobile/services/weread/weread_mobile_client.dart';

class _Client implements WereadMobileClient {
  bool connected = true;
  bool failSuggestions = false;
  int suggestionCalls = 0;
  final queries = <String>[];
  final answers = <Completer<String>>[];
  final frames = <void Function(String)>[];
  final tokens = <CancelToken>[];

  @override
  Future<bool> get isConnected async => connected;

  @override
  Future<List<String>> suggestions(
    String bookId, {
    CancelToken? cancelToken,
  }) async {
    suggestionCalls++;
    if (failSuggestions) throw const WereadMobileException('offline');
    return ['First?', 'Second?', 'Third?', 'Fourth?'];
  }

  @override
  Future<String> askBook(
    String bookId,
    String question, {
    CancelToken? cancelToken,
    void Function(String text)? onProgress,
  }) {
    expect(bookId, 'test');
    queries.add(question);
    frames.add(onProgress!);
    tokens.add(cancelToken!);
    final result = Completer<String>();
    answers.add(result);
    return result.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _mount(
  WidgetTester tester,
  _Client client, {
  bool narrow = false,
}) async {
  tester.view.physicalSize = narrow
      ? const Size(320, 568)
      : const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [wereadMobileClientProvider.overrideWithValue(client)],
      child: MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        theme: narrow ? ThemeData.dark() : ThemeData.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(narrow ? 1.55 : 1)),
          child: child!,
        ),
        home: WereadAskBookScreen(
          bookId: 'test',
          title: narrow
              ? 'A very long title that will need more than a single line of text'
              : 'Book',
          author: 'Writer',
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  const tags =
      r"\<citation idx='1'>\</citation>\<citation idx='2'>\</citation>";
  test(
    'removes repeated and partial citations without changing prose or code',
    () {
      for (var i = 0; i <= tags.length; i++) {
        expect(
          wereadAnswerText('正文${tags.substring(0, i)}', streaming: true),
          '正文',
          reason: 'frame $i',
        );
      }
      expect(wereadAnswerText('前文$tags。'), '前文。');
      expect(
        wereadAnswerText(
          '**标题**<citation idx="3">文字</citation><citation idx="4"/>！',
        ),
        '**标题**文字！',
      );
      const code =
          "`<citation idx='1'></citation>`\n```html\n<citation>test</citation>\n```";
      expect(wereadAnswerText(code), code);
      expect(wereadAnswerText('a < b, <citations>'), 'a < b, <citations>');
    },
  );

  testWidgets(
    'changes prompts, streams clean Markdown and copies only the answer',
    (tester) async {
      final client = _Client();
      await _mount(tester, client);
      // 无网络封面时，排版封面与书目信息各显示一次作者。
      expect(find.text('Writer'), findsNWidgets(2));
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fourth?'));
      await tester.pump();
      expect(client.queries, ['Fourth?']);
      client.frames.single('**Answer**<citation idx=');
      await tester.pump();
      String markdown() => tester
          .widget<WereadMarkdownAnswer>(find.byType(WereadMarkdownAnswer))
          .markdown;
      expect(markdown(), '**Answer**');
      client.answers.single.complete('**Answer**$tags.');
      await tester.pumpAndSettle();
      expect(markdown(), '**Answer**.');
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
      await tester.tap(find.byTooltip('Copy answer'));
      await tester.pump();
      expect(copied, '**Answer**.');
      await tester.tap(find.text('Back to questions'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ListTile),
          matching: find.text('Fourth?'),
        ),
      );
      await tester.pumpAndSettle();
      expect(markdown(), '**Answer**.');
      expect(client.queries, hasLength(1));
      expect(client.suggestionCalls, 1);
    },
  );

  testWidgets('stop, retry and a late frame cannot overwrite the next answer', (
    tester,
  ) async {
    final client = _Client()..failSuggestions = true;
    await _mount(tester, client);
    expect(find.text('What is the central idea of this book?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' My question ');
    await tester.pump();
    await tester.tap(find.text('Ask'));
    await tester.pump();
    await tester.tap(find.byTooltip('Cancel question'));
    await tester.pumpAndSettle();
    expect(client.tokens.single.isCancelled, isTrue);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    client.answers[1].completeError(
      const WereadMobileException('Temporary failure'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Temporary failure'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    client.frames[2]('New');
    client.frames[0]('Old');
    client.answers[0].complete('Old');
    await tester.pump();
    expect(
      tester
          .widget<WereadMarkdownAnswer>(find.byType(WereadMarkdownAnswer))
          .markdown,
      'New',
    );
    client.answers[2].complete('Finished');
    await tester.pumpAndSettle();
    expect(client.queries, List.filled(3, 'My question'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('connection prompt skips suggestions until connected', (
    tester,
  ) async {
    final client = _Client()..connected = false;
    await _mount(tester, client);
    expect(client.suggestionCalls, 0);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('large text and keyboard still leave a usable composer', (
    tester,
  ) async {
    final client = _Client();
    await _mount(tester, client, narrow: true);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.enterText(find.byType(TextField), 'Question');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ask'));
    await tester.pump();
    expect(client.queries, ['Question']);
    client.answers.single.complete('Content');
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Copy answer'), findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.byType(WereadMarkdownAnswer), findsOneWidget);
  });
}

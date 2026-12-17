import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart' show Book;
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/models/backend_response.dart';
import 'package:olib_mobile/providers/auth_provider.dart';
import 'package:olib_mobile/providers/backend_auth_provider.dart';
import 'package:olib_mobile/providers/books_provider.dart';
import 'package:olib_mobile/providers/domain_provider.dart';
import 'package:olib_mobile/providers/speed_test_provider.dart';
import 'package:olib_mobile/screens/auth/qr_auth_screen.dart';
import 'package:olib_mobile/screens/auth/widgets/account_manager_sheet.dart';
import 'package:olib_mobile/screens/favorites/widgets/booklist_import.dart';
import 'package:olib_mobile/services/backend_api.dart';
import 'package:olib_mobile/services/booklist_share_codec.dart';
import 'package:olib_mobile/theme/app_theme.dart';
import 'package:olib_mobile/widgets/domain_selector.dart';
import 'package:olib_mobile/widgets/share_preview_sheet.dart';
import 'package:olib_mobile/widgets/share_snapshot_widget.dart';
import 'package:qr_flutter/qr_flutter.dart';

class _Accounts extends StateNotifier<AuthState> implements AuthNotifier {
  _Accounts() : super(AuthState());
  final removed = <String>[];
  @override
  Future<List<Map<dynamic, dynamic>>> getSavedAccounts() async => [
    {'name': '远山', 'userId': '2', 'email': 'hill@example.org'},
    {'name': '林舟', 'userId': '1', 'email': 'river@example.org'},
    {'name': '小满', 'userId': '3', 'email': 'summer@example.org'},
  ];
  @override
  Future<void> removeAccount(String id) async {
    removed.add(id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Domain extends StateNotifier<String> implements DomainNotifier {
  _Domain() : super('two');
  @override
  void setDomain(String value) => state = value;
  @override
  void setCustomDomain(String value) => state = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Speed extends StateNotifier<SpeedTestState>
    implements SpeedTestNotifier {
  _Speed()
    : super(
        SpeedTestState(
          results: [
            for (final (i, domain) in _domains.indexed)
              DomainTestResult(
                domain,
                latencyMs: [93, 156, 224, 4087, -1, -1][i],
              ),
          ],
          testedCount: 6,
        ),
      );
  int checks = 0;
  @override
  Future<void> runTest() async {
    checks++;
    state = state.copyWith(testing: true, testedCount: 0);
  }

  void offline() {
    state = SpeedTestState(
      testedCount: 6,
      results: [
        for (final name in _domains) DomainTestResult(name, latencyMs: -1),
      ],
    );
  }
}

class _Shelf extends StateNotifier<AsyncValue<List<Book>>>
    implements SavedBooksNotifier {
  _Shelf() : super(const AsyncData([Book(id: 1, title: '长河')]));
  final calls = <String>[];
  Completer<bool>? wait;
  @override
  Future<bool> saveBook(String id) async {
    calls.add(id);
    if (wait != null) return wait!.future;
    return id != '3' || calls.where((x) => x == '3').length > 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api implements BackendApi {
  int count = 0;
  bool fail = false;
  final first = Completer<AuthStatusResponse>();
  @override
  Future<QrCodeResponse> getQrCode() async {
    if (fail) throw const FormatException('offline');
    count++;
    return QrCodeResponse(
      sceneId: 'scene$count',
      qrUrl: 'https://example.invalid/$count',
      expireSeconds: count == 1 ? 3 : 8,
    );
  }

  @override
  Future<AuthStatusResponse> checkStatus(String sceneId) async {
    if (sceneId == 'scene1') return first.future;
    return const AuthStatusResponse(status: 'waiting');
  }
}

const _domains = ['one', 'two', 'three', 'four', 'five', 'six'];
final _books = [
  for (final (i, item) in [
    '长河 沈从文',
    '呼兰河传 萧红',
    '受戒 汪曾祺',
    '茶馆 老舍',
    '故乡 鲁迅',
    '城南旧事 林海音',
    '春蚕 茅盾',
    '湘行散记 沈从文',
    '小城三月 萧红',
    '四世同堂 老舍',
    '平凡的世界 路遥',
    '新与旧 沈从文',
  ].indexed)
    Book(id: i + 1, title: item.split(' ').first, author: item.split(' ').last),
];

Future<BuildContext> _mount(
  WidgetTester tester, {
  bool dark = false,
  bool narrow = false,
  _Accounts? accounts,
  _Domain? domain,
  _Speed? speed,
  _Shelf? shelf,
  _Api? api,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = narrow
      ? const Size(320, 568)
      : const Size(390, 844);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((_) => accounts ?? _Accounts()),
        domainProvider.overrideWith((_) => domain ?? _Domain()),
        domainListProvider.overrideWithValue(_domains),
        speedTestProvider.overrideWith((_) => speed ?? _Speed()),
        savedBooksProvider.overrideWith((_) => shelf ?? _Shelf()),
        backendApiProvider.overrideWithValue(api ?? _Api()),
      ],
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
            textScaler: TextScaler.linear(narrow ? 1.6 : 1),
            disableAnimations: narrow,
            padding: const EdgeInsets.only(top: 24, bottom: 16),
          ),
          child: child!,
        ),
        home: const Scaffold(body: Text('Root')),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.element(find.text('Root'));
}

Future<void> _share(BuildContext context, List<Book> books) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SharePreviewSheet(books: books),
    );

void main() {
  testWidgets('current account comes first and removal names its target', (
    tester,
  ) async {
    final accounts = _Accounts();
    final ctx = await _mount(tester, accounts: accounts, dark: true);
    showAccountManagerSheet(ctx, currentUserId: '1');
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('林舟')).dy,
      lessThan(tester.getTopLeft(find.text('远山')).dy),
    );
    expect(find.byTooltip('移除账号'), findsNWidgets(2));
    await tester.tap(find.byTooltip('移除账号').first);
    await tester.pumpAndSettle();
    expect(find.text('远山'), findsNWidgets(2));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(accounts.removed, isEmpty);
    await tester.tap(find.byTooltip('移除账号').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    expect(accounts.removed, ['2']);
    expect(find.text('远山'), findsNothing);
  });

  testWidgets('lines retain manual choices if every check failed', (
    tester,
  ) async {
    final domain = _Domain();
    final speed = _Speed();
    final ctx = await _mount(tester, domain: domain, speed: speed);
    showDialog<void>(
      context: ctx,
      builder: (_) => const DomainSelectionDialog(),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('当前'), findsOneWidget);
    speed.offline();
    await tester.pumpAndSettle();
    expect(find.text('暂无可用线路'), findsOneWidget);
    await tester.tap(find.text('重新测速'));
    await tester.pumpAndSettle();
    expect(speed.checks, 1);
    await tester.tap(find.text('线路 1'));
    await tester.pumpAndSettle();
    expect(domain.state, 'one');
    expect(find.byType(DomainSelectionDialog), findsNothing);
  });

  testWidgets('an older QR response and timer cannot expire a refreshed code', (
    tester,
  ) async {
    await Hive.openBox('auth', bytes: Uint8List(0));
    addTearDown(Hive.close);
    final api = _Api();
    final ctx = await _mount(tester, api: api);
    final scope = ProviderScope.containerOf(ctx, listen: false);
    final auth = scope.read(backendAuthProvider.notifier);
    await tester.pump();
    await auth.fetchQrCode();
    auth.startPolling();
    await tester.pump(const Duration(seconds: 2));
    await auth.fetchQrCode();
    auth.startPolling();
    api.first.complete(const AuthStatusResponse(status: 'expired'));
    await tester.pump(const Duration(seconds: 2));
    expect(scope.read(backendAuthProvider).isPolling, isTrue);
    expect(scope.read(backendAuthProvider).error, isNull);
    await tester.pump(const Duration(seconds: 7));
    expect(scope.read(backendAuthProvider).error, 'qr_expired');
    api.fail = true;
    await auth.fetchQrCode();
    auth.startPolling();
    expect(scope.read(backendAuthProvider).isPolling, isFalse);
    expect(scope.read(backendAuthProvider).error, 'qr_unavailable');
    api.fail = false;
    await auth.fetchQrCode();
    expect(scope.read(backendAuthProvider).error, isNull);
  });

  testWidgets('feedback authorization failure keeps a return path', (
    tester,
  ) async {
    await Hive.openBox('auth', bytes: Uint8List(0));
    addTearDown(Hive.close);
    final ctx = await _mount(tester, api: _Api()..fail = true, dark: true);
    Navigator.push<void>(
      ctx,
      MaterialPageRoute(builder: (_) => const QrAuthScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('提交反馈'), findsOneWidget);
    expect(find.textContaining('AI 寻书'), findsNothing);
    expect(find.text('重试'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Root'), findsOneWidget);
  });

  testWidgets(
    'poster editing keeps the complete QR payload and alternate outputs',
    (tester) async {
      final ctx = await _mount(tester);
      _share(ctx, _books);
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      final snapshot = tester.widget<ShareSnapshotWidget>(
        find.byType(ShareSnapshotWidget),
      );
      expect(BooklistShareCodec.tryDecode(snapshot.qrData)?.length, 12);
      await tester.tap(find.text('书笺'));
      await tester.pumpAndSettle();
      expect(find.text('湘行散记'), findsOneWidget);
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '江南旧事');
      await tester.enterText(find.byType(TextFormField).last, '春天的书单');
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(find.text('江南旧事'), findsOneWidget);
      expect(find.text('春天的书单'), findsOneWidget);
      await tester.tap(find.byTooltip('更多操作'));
      await tester.pumpAndSettle();
      expect(find.text('导出 JSON'), findsOneWidget);
      expect(find.text('发送到电脑'), findsOneWidget);
    },
  );

  testWidgets('large type and oversized list offer non-QR export', (
    tester,
  ) async {
    final ctx = await _mount(tester, narrow: true, dark: true);
    _share(
      ctx,
      List.generate(
        320,
        (i) => Book(
          id: 100000 + i,
          title: 'A very long title for a book without an image',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    expect(find.textContaining('Too many books'), findsOneWidget);
    expect(find.text('Copy Token'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paste keeps invalid text and accepts corrected tokens', (
    tester,
  ) async {
    final ctx = await _mount(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async =>
          call.method == 'Clipboard.getData' ? {'text': 'invalid'} : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final pasted = pasteBooklist(ctx);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('invalid'), findsOneWidget);
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect(find.text('无法识别该书单'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField),
      BooklistShareCodec.encodeIdsUri(['10', '11']),
    );
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect((await pasted)?.length, 2);
  });

  testWidgets(
    'stop finishes the current save and continue skips processed books',
    (tester) async {
      final shelf = _Shelf()..wait = Completer<bool>();
      final ctx = await _mount(tester, shelf: shelf);
      final data = BooklistShareCodec.tryDecode('olib://booklist?ids=1,2,4')!;
      showDialog<void>(
        context: ctx,
        builder: (_) => BooklistImportDialog(data: data),
      );
      await tester.pumpAndSettle();
      expect(shelf.calls, ['2']);
      await tester.tap(find.text('停止'));
      final active = shelf.wait!;
      shelf.wait = null;
      active.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('已停止导入'), findsOneWidget);
      await tester.tap(find.text('继续'));
      await tester.pumpAndSettle();
      expect(find.text('导入完成'), findsOneWidget);
      expect(shelf.calls, ['2', '4']);
    },
  );

  for (final size in [1, 12, 220]) {
    testWidgets(
      'exported poster preserves all QR modules and margin for $size books',
      (tester) async {
        final ctx = await _mount(tester, dark: true);
        _share(
          ctx,
          List.generate(
            size,
            (i) => Book(
              id: 1000000 + i,
              title: 'A very long book title for the collection number $i',
            ),
          ),
        );
        await tester.pumpAndSettle();
        final snap = find.byType(ShareSnapshotWidget);
        final payload = tester.widget<ShareSnapshotWidget>(snap).qrData;
        expect(BooklistShareCodec.tryDecode(payload)?.length, size);
        final code = QrImage(
          QrCode.fromData(
            data: payload,
            errorCorrectLevel: QrErrorCorrectLevel.M,
          ),
        );
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.ancestor(of: snap, matching: find.byType(RepaintBoundary)).first,
        );
        final qr = tester.renderObject<RenderBox>(find.byType(QrImageView));
        final inset = tester
            .widget<QrImageView>(find.byType(QrImageView))
            .padding
            .resolve(TextDirection.ltr)
            .left;
        final origin = qr.localToGlobal(
          Offset(inset, inset),
          ancestor: boundary,
        );
        final end = qr.localToGlobal(
          Offset(qr.size.width - inset, inset),
          ancestor: boundary,
        );
        final margin =
            origin.dx - qr.localToGlobal(Offset.zero, ancestor: boundary).dx;
        final unit = (end.dx - origin.dx) / code.moduleCount;
        expect(margin, greaterThanOrEqualTo(unit * 4 - .001));
        expect(unit * 3, greaterThanOrEqualTo(2.999));
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 3);
          try {
            final bytes = (await image.toByteData())!;
            expect(image.width, 1188);
            expect(image.height, 1932);
            for (int row = -1; row <= code.moduleCount; row++) {
              for (int col = -1; col <= code.moduleCount; col++) {
                final x = ((origin.dx + (col + .5) * unit) * 3).floor();
                final y = ((origin.dy + (row + .5) * unit) * 3).floor();
                final inCode =
                    row >= 0 &&
                    col >= 0 &&
                    row < code.moduleCount &&
                    col < code.moduleCount;
                expect(
                  bytes.getUint8((image.width * y + x) * 4) < 128,
                  inCode && code.isDark(row, col),
                  reason: 'row $row col $col',
                );
              }
            }
          } finally {
            image.dispose();
          }
        });
      },
    );
  }

  testWidgets(
    'English account and line panels fit narrow screens at large text sizes',
    (tester) async {
      final ctx = await _mount(tester, narrow: true, dark: true);
      showAccountManagerSheet(ctx, currentUserId: '1');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      showDialog<void>(
        context: ctx,
        builder: (_) => const DomainSelectionDialog(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Custom line'), findsOneWidget);
      await tester.tap(find.text('Custom line'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'bad address');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid domain'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('partial import retries only the failed books', (tester) async {
    final shelf = _Shelf();
    final ctx = await _mount(tester, shelf: shelf);
    final data = BooklistShareCodec.tryDecode('olib://booklist?ids=1,2,3')!;
    showDialog<void>(
      context: ctx,
      builder: (_) => BooklistImportDialog(data: data),
    );
    await tester.pumpAndSettle();
    expect(find.text('部分书籍未导入'), findsOneWidget);
    expect(shelf.calls, ['2', '3']);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('导入完成'), findsOneWidget);
    expect(shelf.calls, ['2', '3', '3']);
  });
}

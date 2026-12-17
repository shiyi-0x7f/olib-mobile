import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/models/display_book.dart';
import 'package:olib_mobile/screens/search/widgets/edition_row.dart';
import 'package:olib_mobile/screens/search/widgets/search_results_view.dart';
import 'package:olib_mobile/search/book_search_controller.dart';
import 'package:olib_mobile/search/edition_grouping.dart';
import 'package:olib_mobile/search/search_source.dart';
import 'package:olib_mobile/search/sources/zlibrary_search_source.dart';
import 'package:olib_mobile/theme/app_theme.dart';

class _Source extends ZLibrarySearchSource {
  String? downloaded;
  @override
  Widget buildRowAction(
    BuildContext context,
    WidgetRef ref,
    DisplayBook book,
  ) => IconButton(
    key: ValueKey('download-${book.id}'),
    onPressed: () => downloaded = book.id,
    icon: const Icon(Icons.download_rounded),
  );
  @override
  Widget buildPrimaryAction(
    BuildContext context,
    WidgetRef ref,
    DisplayBook book,
  ) => FilledButton.icon(
    onPressed: () => downloaded = book.id,
    icon: const Icon(Icons.download_rounded),
    label: Text('下载 ${editionLabel(book)}'),
  );
  @override
  void open(
    BuildContext context,
    WidgetRef ref,
    DisplayBook book,
    SearchFilterValues filters, {
    Object? heroTag,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(body: Text('detail-${book.id}')),
      ),
    );
  }
}

DisplayBook _edition(int id, {String title = '长日将尽', String author = '石黑一雄'}) =>
    Book(
      id: id,
      title: title,
      author: author,
      extension: id == 2 ? 'pdf' : 'epub',
      language: id == 2 ? 'English' : 'Chinese',
      filesizeString: id == 2 ? '8.6 MB' : '1.2 MB',
      publisher: id == 2 ? 'Faber & Faber' : '上海译文出版社',
      year: id == 2 ? 1990 : 2018,
    ).toDisplay();

final _items = [
  _edition(1),
  _edition(2),
  _edition(3, title: '月亮与六便士', author: '毛姆'),
  _edition(4, title: '流动的盛宴', author: '海明威'),
  _edition(5, title: '流动的盛宴', author: '海明威'),
  _edition(6, title: '瓦尔登湖', author: '梭罗'),
  for (var i = 7; i < 28; i++) _edition(i, title: '书籍 $i'),
];

Future<ScrollController> _mountResults(
  WidgetTester tester,
  _Source source, {
  bool dark = false,
  double width = 390,
  String language = 'zh',
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = ScrollController();
  addTearDown(controller.dispose);
  var grid = false;
  var reverse = false;
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        locale: Locale(language),
        supportedLocales: supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: dark,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => SearchResultsView(
              source: source,
              state: SearchViewState(
                sourceId: 'zlibrary',
                query: '文学',
                items: reverse ? _items.reversed.toList() : _items,
                resultFilters: {'direction': reverse ? 'reverse' : 'forward'},
              ),
              scrollController: controller,
              gridMode: grid,
              onToggleGrid: () => update(() => grid = !grid),
              onFiltersChanged: (_) => update(() => reverse = !reverse),
              onLoadMore: () => fail('unexpected load'),
              onRetryMore: () => fail('unexpected retry'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  test('overlapping pages keep first-seen order in either direction', () {
    final pages = [
      _edition(1),
      _edition(3, title: '他书'),
      _edition(1),
      _edition(2, title: '长日 将尽。'),
      _edition(4, author: '另一作者'),
    ];
    for (final reverse in [true, false]) {
      final groups = groupEditions(reverse ? pages.reversed.toList() : pages);
      expect(
        groups.map((g) => g.primary.id),
        reverse ? ['4', '2', '3'] : ['1', '3', '4'],
      );
      expect(
        groups.singleWhere((g) => g.hasVariants).editions.map((e) => e.id),
        reverse ? ['2', '1'] : ['1', '2'],
      );
    }
  });

  testWidgets('the chosen edition drives download, detail and grid', (
    tester,
  ) async {
    final source = _Source();
    final controller = await _mountResults(tester, source);
    await tester.tap(find.text('2 个版本').first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('PDF · 英语 · 8.6 MB', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('download-2')));
    expect(source.downloaded, '2');
    await tester.tap(find.text('Faber & Faber'));
    await tester.pumpAndSettle();
    expect(find.text('下载 PDF 8.6 MB'), findsOneWidget);
    await tester.tap(find.byTooltip('大图模式'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditionRow>(find.byType(EditionRow).first).book.id,
      '2',
    );
    await tester.tap(find.text('长日将尽').last);
    await tester.pumpAndSettle();
    expect(find.text('detail-2'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('列表模式'));
    await tester.pumpAndSettle();
    expect(find.text('下载 PDF 8.6 MB'), findsOneWidget);
    controller.jumpTo(380);
    await tester.pumpAndSettle();
    final offset = controller.offset;
    await tester.tap(find.text('瓦尔登湖').last);
    await tester.pumpAndSettle();
    expect(find.text('detail-6'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(controller.offset, offset);
    await tester.tap(find.byTooltip('大图模式'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('列表模式'));
    await tester.pumpAndSettle();
    expect(controller.offset, offset);
    await tester.tap(find.text('正序'));
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
    expect(find.text('最佳匹配'), findsNothing);
    expect(
      tester.widget<EditionRow>(find.byType(EditionRow).first).book.id,
      '27',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('large English text fits the grid and comparison sheet', (
    tester,
  ) async {
    await _mountResults(
      tester,
      _Source(),
      width: 320,
      scale: 1.6,
      language: 'en',
    );
    await tester.tap(find.byIcon(Icons.grid_view_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 editions').first);
    await tester.pumpAndSettle();
    expect(find.text('Faber & Faber'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact dark results fit large text in both layouts', (
    tester,
  ) async {
    await _mountResults(tester, _Source(), dark: true, width: 320, scale: 1.6);
    await tester.tap(find.text('2 个版本').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Faber & Faber'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('大图模式'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

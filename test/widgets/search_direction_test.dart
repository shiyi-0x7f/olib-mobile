import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/models/display_book.dart';
import 'package:olib_mobile/screens/search/widgets/search_results_view.dart';
import 'package:olib_mobile/search/book_search_controller.dart';
import 'package:olib_mobile/search/search_source.dart';
import 'package:olib_mobile/search/sources/zlibrary_search_source.dart';

void main() {
  testWidgets(
    'short reverse results load more and expose a single-tap direction switch',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      var requests = 0;
      Map<SearchFilterGroup, String?>? changes;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: const [AppLocalizations.delegate],
            home: Scaffold(
              body: SearchResultsView(
                source: const ZLibrarySearchSource(),
                state: const SearchViewState(
                  sourceId: 'zlibrary',
                  query: 'Book',
                  items: [
                    DisplayBook(
                      id: '1',
                      title: 'Book',
                      source: BookSource.zlibrary,
                    ),
                  ],
                  resultFilters: {'order': 'title', 'direction': 'reverse'},
                  nextCursor: 2,
                  currentPage: 1,
                  totalPages: 2,
                ),
                scrollController: controller,
                gridMode: true,
                onToggleGrid: () {},
                onLoadMore: () => requests++,
                onRetryMore: () => fail('unexpected retry'),
                onFiltersChanged: (values) => changes = values,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests, 1);
      await tester.tap(find.text('Reverse'));
      expect(changes!.keys.single.id, 'direction');
      expect(changes!.values.single, 'forward');
      expect(tester.takeException(), isNull);
    },
  );
}

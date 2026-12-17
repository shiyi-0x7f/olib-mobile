import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:olib_mobile/providers/zlibrary_provider.dart';
import 'package:olib_mobile/search/sources/zlibrary_search_source.dart';

class _Api implements ZLibraryApi {
  _Api(this.pages);
  final List<List<int>> pages;
  final calls = <int>[];
  final orders = <String?>[];
  int? failPage;

  @override
  Future<ApiResponse<List<Book>>> search({
    String? message,
    int? yearFrom,
    int? yearTo,
    List<String>? languages,
    List<String>? extensions,
    String? order,
    int? page,
    int? limit,
    bool? exact,
  }) async {
    calls.add(page!);
    orders.add(order);
    if (page == failPage) return ApiResponse.failure('unavailable');
    return ApiResponse.success(
      [for (final id in pages[page - 1]) Book(id: id, title: 'Book $id')],
      meta: {'total_pages': '${pages.length}'},
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Ref _mount(_Api api) {
  final container = ProviderContainer(
    overrides: [zlibraryApiProvider.overrideWithValue(api)],
  );
  addTearDown(container.dispose);
  return container.read(Provider<Ref>((ref) => ref));
}

void main() {
  const source = ZLibrarySearchSource();
  const reverse = {'order': 'year', 'direction': 'reverse'};

  test(
    'reverse reads from a short last page, preserving order and retry cursor',
    () async {
      final api = _Api([
        [1, 2],
        [3, 4],
        [5],
      ]);
      final ref = _mount(api);
      final first = await source.fetch(ref, 'book', reverse, null);
      expect(first.items.single.title, 'Book 5');
      expect(first.currentPage, 1);
      expect(first.totalPages, 3);
      expect(api.calls, [1, 3]);

      api.failPage = 2;
      await expectLater(
        source.fetch(ref, 'book', reverse, first.nextCursor),
        throwsStateError,
      );
      api.failPage = null;
      final middle = await source.fetch(ref, 'book', reverse, first.nextCursor);
      expect(middle.currentPage, 2);
      final last = await source.fetch(ref, 'book', reverse, middle.nextCursor);
      expect(last.currentPage, 3);
      expect(last.nextCursor, isNull);
      expect(
        [
          ...first.items,
          ...middle.items,
          ...last.items,
        ].map((book) => book.title),
        ['Book 5', 'Book 4', 'Book 3', 'Book 2', 'Book 1'],
      );
      expect(api.calls, [1, 3, 2, 2]);
      expect(api.orders, everyElement('year'));
      expect(source.showsBestMatch(reverse), isFalse);
    },
  );

  test(
    'one reverse page needs a single request, including empty searches',
    () async {
      for (final ids in [
        <int>[],
        [1, 2],
      ]) {
        final api = _Api([ids]);
        final result = await source.fetch(_mount(api), 'query', {
          'direction': 'reverse',
        }, null);
        expect(
          result.items.map((book) => book.title),
          ids.reversed.map((id) => 'Book $id'),
        );
        expect(result.nextCursor, isNull);
        expect(api.calls, [1]);
      }
    },
  );

  test('forward leaves result order and pagination intact', () async {
    final api = _Api([
      [1, 2],
      [3],
    ]);
    final ref = _mount(api);
    final first = await source.fetch(ref, 'book', {}, null);
    expect(first.items.map((b) => b.title), ['Book 1', 'Book 2']);
    final last = await source.fetch(ref, 'book', {}, first.nextCursor);
    expect(last.items.single.title, 'Book 3');
    expect(last.nextCursor, isNull);
    expect(api.calls, [1, 2]);
    expect(source.showsBestMatch({}), isTrue);
    expect(source.showsBestMatch({'order': 'date'}), isFalse);
    expect(source.showsBestMatch({'direction': 'reverse'}), isFalse);
  });
}

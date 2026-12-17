import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import '../models/display_book.dart';
import '../models/unified_shelf_item.dart';
import '../services/weread/weread_models.dart';
import 'books_provider.dart';
import 'download_provider.dart';
import 'weread_provider.dart';

UnifiedShelfItem localShelfItem(DownloadTask task) => UnifiedShelfItem(
  source: ShelfSource.local,
  displayBook: task.book.toDisplay(),
  rawBookId: task.id,
);

/// 统一书架，分组显示
final unifiedShelfProvider = Provider<AsyncValue<List<UnifiedShelfItem>>>((
  ref,
) {
  final zlibAsync = ref.watch(savedBooksProvider);
  final wereadAsync = ref.watch(wereadShelfProvider);

  final local = ref
      .watch(downloadProvider)
      .where((t) => t.onLocalShelf && t.status == DownloadStatus.completed)
      .toList();
  local.sort(
    (a, b) => (b.downloadedAt?.millisecondsSinceEpoch ?? 0).compareTo(
      a.downloadedAt?.millisecondsSinceEpoch ?? 0,
    ),
  );
  final items = <UnifiedShelfItem>[];

  // WeRead 组排前面
  final wereadData = wereadAsync.valueOrNull;
  if (wereadData != null) {
    items.addAll(wereadData.books.map((b) => _fromWeread(b)));
  }

  // ZLibrary 组排后面
  final zlibData = zlibAsync.valueOrNull;
  if (zlibData != null) {
    items.addAll(zlibData.map((b) => _fromZLib(b)));
  }

  items.addAll(local.map(localShelfItem));
  return AsyncValue.data(items);
});

UnifiedShelfItem _fromWeread(ShelfBook book) {
  return UnifiedShelfItem(
    source: ShelfSource.weread,
    displayBook: book.toDisplay(),
    rawBookId: book.bookId,
    lastReadTime: book.readUpdateTime,
    isPersonalImport: book.bookId.startsWith('CB_'),
    deepLink: book.deepLink,
  );
}

UnifiedShelfItem _fromZLib(Book book) {
  return UnifiedShelfItem(
    source: ShelfSource.library,
    displayBook: book.toDisplay(),
    rawBookId: book.id.toString(),
    lastReadTime: null,
  );
}

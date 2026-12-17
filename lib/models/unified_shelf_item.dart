import '../models/display_book.dart';

/// 书架来源
enum ShelfSource { library, weread, local }

/// 统一书架条目 — 合并图书馆、微信读书与本地书籍
class UnifiedShelfItem {
  final ShelfSource source;
  final DisplayBook displayBook;
  final String rawBookId;
  final int? lastReadTime;
  final bool isPersonalImport;
  final String? deepLink;

  String get categoryKey => '${source.name}:$rawBookId';

  const UnifiedShelfItem({
    required this.source,
    required this.displayBook,
    required this.rawBookId,
    this.lastReadTime,
    this.isPersonalImport = false,
    this.deepLink,
  });
}

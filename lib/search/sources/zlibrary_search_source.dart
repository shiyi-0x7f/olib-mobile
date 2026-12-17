import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import '../../constants/search_filters.dart';
import '../../l10n/app_localizations.dart';
import '../../models/display_book.dart';
import '../../providers/zlibrary_provider.dart';
import '../../routes/app_routes.dart';
import '../../screens/book_detail/book_detail_args.dart';
import '../../widgets/book_download/book_download_button.dart';
import '../search_source.dart';

/// 缓存探测总页数时得到的第一页，倒序翻到最后时直接复用。
typedef _ReverseCursor = ({int page, SearchPage first});

/// z站：支持格式 / 语言 / 排序筛选、多版本合并、行内直接下载。
class ZLibrarySearchSource extends SearchSource {
  const ZLibrarySearchSource();

  static const _pageSize = 20;
  static const fFormat = 'format';
  static const fLanguage = 'language';
  static const fOrder = 'order';
  static const fDirection = 'direction';
  static const fYears = 'years';
  static const fExact = 'exact';
  static const fLimit = 'limit';

  /// 搜索结果里 z站 总是可用（未登录由全局登录流程拦截）。
  static final _ready = Provider<bool>((ref) => true);

  @override
  String get id => 'zlibrary';

  @override
  IconData get icon => Icons.local_library_outlined;

  @override
  String label(AppLocalizations t) => t.get('source_zlibrary');

  @override
  ProviderListenable<bool> get readyProvider => _ready;

  @override
  Widget buildSetup(BuildContext context, WidgetRef ref) =>
      const SizedBox.shrink();

  @override
  bool get mergesEditions => true;

  @override
  bool showsBestMatch(SearchFilterValues filters) =>
      filters[fDirection] != 'reverse' &&
      (filters[fOrder] == null || filters[fOrder] == 'bestmatch');

  @override
  List<SearchFilterGroup> filters(AppLocalizations t, String locale) {
    final isZh = locale.startsWith('zh');
    final ext = getExtensionDisplayNames(locale);
    final lang = getLanguageDisplayNames(locale);
    final order = getOrderDisplayNames(locale);
    return [
      SearchFilterGroup(
        id: fOrder,
        icon: Icons.sort_rounded,
        title: isZh ? '排序' : 'Sort',
        display: SearchFilterDisplay.sort,
        options: [
          for (final e in searchOrders.entries)
            SearchFilterOption(e.value, order[e.key] ?? e.key),
        ],
      ),
      SearchFilterGroup(
        id: fDirection,
        title: isZh ? '排序方向' : 'Direction',
        display: SearchFilterDisplay.direction,
        required: true,
        defaultValue: 'forward',
        options: [
          SearchFilterOption('forward', isZh ? '正序' : 'Forward'),
          SearchFilterOption('reverse', isZh ? '逆序' : 'Reverse'),
        ],
      ),
      SearchFilterGroup(
        id: fFormat,
        icon: Icons.description_outlined,
        multi: true,
        title: isZh ? '格式' : 'Format',
        display: SearchFilterDisplay.sheet,
        remember: true,
        options: [
          for (final e in searchExtensions.entries)
            if (e.value != null)
              SearchFilterOption(e.value, ext[e.key] ?? e.key.toUpperCase()),
        ],
      ),
      SearchFilterGroup(
        id: fLanguage,
        icon: Icons.translate_rounded,
        multi: true,
        title: isZh ? '语言' : 'Language',
        display: SearchFilterDisplay.sheet,
        remember: true,
        options: [
          for (final e in searchLanguages.entries)
            if (lang.containsKey(e.key))
              SearchFilterOption(e.value, lang[e.key]!),
        ],
      ),
      SearchFilterGroup(
        id: fYears,
        icon: Icons.calendar_today_outlined,
        title: isZh ? '出版年份' : 'Publication year',
        display: SearchFilterDisplay.sheet,
        yearRange: true,
        options: const [],
      ),
      SearchFilterGroup(
        id: fExact,
        icon: Icons.center_focus_strong_rounded,
        title: isZh ? '精确匹配' : 'Exact match',
        display: SearchFilterDisplay.toggle,
        required: true,
        defaultValue: 'normal',
        options: [
          SearchFilterOption('normal', isZh ? '普通匹配' : 'Standard'),
          SearchFilterOption('1', isZh ? '精确匹配' : 'Exact match'),
        ],
      ),
      SearchFilterGroup(
        id: fLimit,
        icon: Icons.format_list_numbered_rounded,
        title: isZh ? '每页条数' : 'Results per page',
        display: SearchFilterDisplay.sheet,
        required: true,
        defaultValue: '$_pageSize',
        options: const [
          SearchFilterOption('10', '10'),
          SearchFilterOption('20', '20'),
          SearchFilterOption('50', '50'),
        ],
      ),
    ];
  }

  @override
  Future<SearchPage> fetch(
    Ref ref,
    String query,
    SearchFilterValues filters,
    Object? cursor,
  ) async {
    if (filters[fDirection] != 'reverse') {
      return _fetchPage(ref, query, filters, cursor as int? ?? 1);
    }

    // 客户端仅支持指定排序字段。按源页码倒读，每页内部也倒序。
    final previous = cursor as _ReverseCursor?;
    final first = previous?.first ?? await _fetchPage(ref, query, filters, 1);
    final total = first.totalPages!;
    final page = previous?.page ?? total;
    final result = page == 1
        ? first
        : await _fetchPage(ref, query, filters, page);
    return SearchPage(
      items: result.items.reversed.toList(),
      nextCursor: page > 1 ? (page: page - 1, first: first) : null,
      currentPage: total - page + 1,
      totalPages: total,
    );
  }

  Future<SearchPage> _fetchPage(
    Ref ref,
    String query,
    SearchFilterValues filters,
    int page,
  ) async {
    final languages = filters[fLanguage]?.split(',');
    final extensions = filters[fFormat]?.split(',');
    final years = filters[fYears]?.split('-');
    final yearFrom = int.tryParse(years?.first ?? '');
    final yearTo = int.tryParse(years?.last ?? '');
    final exact = filters[fExact] == '1';
    final limit = int.tryParse(filters[fLimit] ?? '') ?? _pageSize;
    final order = filters[fOrder];

    ApiResponse<List<Book>>? response;
    response ??= await ref
        .read(zlibraryApiProvider)
        .search(
          message: query,
          languages: languages,
          extensions: extensions,
          order: order,
          page: page,
          limit: limit,
          yearFrom: yearFrom,
          yearTo: yearTo,
          exact: exact,
        );
    return _page(response, page);
  }

  SearchPage _page(ApiResponse<List<Book>> response, int page) {
    if (!response.success) {
      throw StateError(response.error ?? 'Search failed');
    }
    final rawTotal = response.meta?['total_pages'];
    final total = int.tryParse('$rawTotal') ?? 1;
    final totalPages = total < 1 ? 1 : total;
    return SearchPage(
      items: (response.data ?? const <Book>[])
          .map((b) => b.toDisplay())
          .toList(),
      nextCursor: page < totalPages ? page + 1 : null,
      currentPage: page,
      totalPages: totalPages,
    );
  }

  @override
  void open(
    BuildContext context,
    WidgetRef ref,
    DisplayBook book,
    SearchFilterValues filters, {
    Object? heroTag,
  }) {
    Navigator.of(context).pushNamed(
      AppRoutes.bookDetail,
      arguments: BookDetailArgs(book: book.asZLibBook!, heroTag: heroTag),
    );
  }

  @override
  List<String> describe(DisplayBook book, AppLocalizations t) {
    final language = book.asZLibBook?.language?.trim() ?? '';
    final key = language.toLowerCase().replaceAll(' ', '_');
    final names = getLanguageDisplayNames(t.locale.languageCode);
    return [
      if (book.tag?.isNotEmpty == true) book.tag!,
      if (language.isNotEmpty) names[key] ?? language,
      if (book.meta?.isNotEmpty == true) book.meta!,
      if (book.tagExtra?.isNotEmpty == true) book.tagExtra!,
    ];
  }

  @override
  String editionLabel(DisplayBook book) => [
    book.tag,
    book.meta,
  ].whereType<String>().where((s) => s.isNotEmpty).join(' ');

  @override
  Widget? buildRowAction(
    BuildContext context,
    WidgetRef ref,
    DisplayBook book,
  ) {
    final b = book.asZLibBook;
    return b == null ? null : BookDownloadButton(book: b);
  }

  @override
  Widget? buildPrimaryAction(
    BuildContext context,
    WidgetRef ref,
    DisplayBook book,
  ) {
    final b = book.asZLibBook;
    if (b == null) return null;
    final label = [
      AppLocalizations.of(context).get('download'),
      editionLabel(book),
    ].where((s) => s.isNotEmpty).join(' ');
    return BookDownloadButton(book: b, label: label);
  }
}

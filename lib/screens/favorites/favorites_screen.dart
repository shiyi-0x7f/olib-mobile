import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../widgets/library_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../models/unified_shelf_item.dart';
import '../../providers/books_provider.dart';
import '../../providers/download_provider.dart';
import '../../providers/shelf_categories_provider.dart';
import '../../providers/shelf_provider.dart';
import '../../providers/weread_provider.dart';
import '../../routes/app_routes.dart';
import '../../screens/book_detail/book_detail_screen.dart';
import '../../screens/search/search_screen.dart';
import '../../screens/weread/weread_mobile_hub_screen.dart';
import '../../services/hive_service.dart';
import '../../services/share_intent_handler.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/library_panorama.dart';
import '../downloads/download_actions.dart';
import '../downloads/local_book_import.dart';
import 'widgets/cabinet_cover.dart';
import 'widgets/shelf_book_item.dart';
import 'widgets/shelf_category_sheet.dart';
import 'widgets/shelf_filter_bar.dart';
import 'widgets/shelf_import_handler.dart';
import 'widgets/spine_shelf.dart';
import 'widgets/weread_groups.dart';

enum _ImportMenu { books, downloads, computer, booklist }

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({
    super.key,
    this.onLeaveTab,
    this.active = true,
    this.initialSource,
  });

  final VoidCallback? onLeaveTab;
  final bool active;
  final ShelfSource? initialSource;

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen>
    with ShelfImportHandler {
  final _scrollController = ScrollController();
  bool _searching = false;
  final _searchController = TextEditingController();
  late ShelfSource _source;
  final _views = <ShelfSource, ShelfView>{};
  final _sorts = <ShelfSource, ShelfSort>{};
  final _categoryIds = <ShelfSource, String?>{};
  final _covers = <ShelfSource, Map<String, String>>{};
  Map<String, String> get _facing => _covers.putIfAbsent(_source, () => {});
  String? get _selectedCategoryId => _categoryIds[_source];
  set _selectedCategoryId(String? value) => _categoryIds[_source] = value;
  ShelfView get _view => _views[_source] ?? ShelfView.spines;
  ShelfSort get _sort => _sorts[_source] ?? ShelfSort.defaultOrder;
  bool _isSelectMode = false;
  bool _removing = false;
  final Set<String> _selectedBookIds = {};
  bool get _globalSearch => _searching && _selectedCategoryId == null;

  Future<void> _remember(String key, String name) async {
    try {
      await HiveService.settingsBox.put(key, name);
    } catch (error) {
      debugPrint('Could not save shelf preference: ${error.runtimeType}');
    }
  }

  void _setView(ShelfView value) {
    setState(() => _views[_source] = value);
    _remember('shelf_view.${_source.name}', value.name);
  }

  @override
  void initState() {
    super.initState();
    final box = HiveService.settingsBox;
    _source =
        widget.initialSource ??
        ShelfSource.values
            .where((s) => s.name == box.get('shelf_last'))
            .firstOrNull ??
        ShelfSource.library;
    for (final source in ShelfSource.values) {
      _views[source] =
          ShelfView.values
              .where((v) => v.name == box.get('shelf_view.${source.name}'))
              .firstOrNull ??
          ShelfView.spines;
      _sorts[source] =
          ShelfSort.values
              .where((v) => v.name == box.get('shelf_sort.${source.name}'))
              .firstOrNull ??
          ShelfSort.defaultOrder;
    }
    // 外部分享由根路由打开独立书架。常驻标签不应抢先消费导入数据。
    if (widget.onLeaveTab != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final pending = ref.read(pendingBooklistImportProvider);
      if (pending == null) return;
      ref.read(pendingBooklistImportProvider.notifier).state = null;
      _changeSource(ShelfSource.library);
      runImport(pending);
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final shelf = ref.watch(unifiedShelfProvider);
    final library = ref.watch(savedBooksProvider);
    final weread = ref.watch(wereadShelfProvider);
    final categories = ref.watch(shelfCategoriesProvider(_source));
    ref.listen(shelfCategoriesProvider(_source), (_, next) {
      final id = _selectedCategoryId;
      if (id != null &&
          id != uncategorizedId &&
          !next.categories.any((group) => group.id == id)) {
        _selectCategory(null);
      }
    });
    final source = _globalSearch ? null : _source;
    final loading = switch (source) {
      ShelfSource.library => library.isLoading,
      ShelfSource.weread => weread.isLoading,
      ShelfSource.local => false,
      null => library.isLoading || weread.isLoading,
    };
    final downloads = ref.watch(downloadProvider);
    final hasSourceError = _sourceError(source, library, weread);

    final allItems = shelf.valueOrNull ?? <UnifiedShelfItem>[];
    final visible = _filteredItems(allItems, source, categories);
    final selectable = visible.where((book) => book.source == _source);
    final visibleIds = selectable.map((book) => book.rawBookId).toSet();
    final selected = selectable
        .where((book) => _selectedBookIds.contains(book.rawBookId))
        .toList();

    final category = _selectedCategoryId == uncategorizedId
        ? l.get('shelf_uncategorized')
        : categories.categories
                  .where((c) => c.id == _selectedCategoryId)
                  .firstOrNull
                  ?.name ??
              l.get('shelf_all_categories');
    final paper = LibraryPanorama.paper(context);
    return PopScope(
      canPop:
          !widget.active ||
          (widget.onLeaveTab == null &&
              _selectedCategoryId == null &&
              !_searching &&
              !_isSelectMode),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !widget.active || _removing) return;
        if (_isSelectMode) {
          _exitSelectMode();
        } else if (_searching) {
          _closeSearch();
        } else if (_selectedCategoryId != null) {
          _selectCategory(null);
        } else {
          widget.onLeaveTab?.call();
        }
      },
      child: Scaffold(
        backgroundColor: paper,
        body: AbsorbPointer(
          absorbing: _removing,
          child: RefreshIndicator(
            onRefresh: () async {
              await Future.wait([
                if (source != ShelfSource.local && source != ShelfSource.weread)
                  ref.read(savedBooksProvider.notifier).loadSavedBooks(),
                if (source != ShelfSource.local &&
                    source != ShelfSource.library)
                  AsyncValue.guard(
                    () => ref.refresh(wereadShelfProvider.future),
                  ),
              ]);
            },
            child: CustomScrollView(
              key: PageStorageKey(
                'shelf:${_source.name}:$_searching:$_selectedCategoryId:${_view.name}',
              ),
              controller: _scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                _appBar(l, visibleIds, visible.length, category, paper),
                if (hasSourceError && visible.isNotEmpty)
                  SliverToBoxAdapter(child: _errorBanner(l, source)),
                if (loading && visible.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (visible.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _emptyState(l, source, hasSourceError),
                  )
                else if (!_globalSearch && _view == ShelfView.spines)
                  _cabinet(l, visible, categories, downloads)
                else ...[
                  for (final group in ShelfSource.values)
                    if (source == null || source == group)
                      _sourceGroup(
                        l,
                        group,
                        visible,
                        ref.watch(shelfCategoriesProvider(group)),
                        downloads,
                        showHeader: _globalSearch,
                      ),
                  const SliverPadding(padding: EdgeInsets.only(bottom: 28)),
                ],
              ],
            ),
          ),
        ),
        bottomNavigationBar: _isSelectMode
            ? _bottomBar(l, selected)
            : source == ShelfSource.weread &&
                  !_searching &&
                  weread.valueOrNull != null
            ? WereadGroupsBar(
                items: allItems
                    .where((item) => item.source == ShelfSource.weread)
                    .toList(),
                categories: categories,
              )
            : null,
      ),
    );
  }

  Widget _cabinet(
    AppLocalizations l,
    List<UnifiedShelfItem> visible,
    ShelfCategoriesState categories,
    List<DownloadTask> downloads,
  ) {
    final filtered = _searchController.text.trim().isNotEmpty;
    final rows = CabinetRow.group(
      visible,
      categories,
      l.get('shelf_uncategorized'),
      current: _selectedCategoryId,
      filtering: filtered,
    );
    final uncategorizedCount = rows.isEmpty
        ? 0
        : rows.last.start + rows.last.items.length;
    final single = _selectedCategoryId != null;
    final media = MediaQuery.of(context);
    final available =
        media.size.height -
        media.padding.vertical -
        (widget.onLeaveTab == null ? 0 : 65);
    final height = ((available - 132) / 3 - 80).clamp(133.0, 190.0);
    return SliverMainAxisGroup(
      slivers: [
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            final books = row.items;
            var open = _facing[row.id];
            if (books.isNotEmpty &&
                !books.any((item) => item.categoryKey == open)) {
              final slot = const [3, 1, 4, 2][index % 4];
              open = books[books.length <= slot ? books.length ~/ 2 : slot]
                  .categoryKey;
            }
            return SpineShelf(
              key: ValueKey(row.id),
              row: row,
              height: height,
              openKey: open,
              onTurn: (key) => setState(() => _facing[row.id] = key),
              showHeader: !single,
              categoryCount: row.categoryId == uncategorizedId
                  ? uncategorizedCount
                  : books.length,
              selecting: _isSelectMode,
              selection: (item) => _isSelectMode && _selectionId(item) != null
                  ? _selectedBookIds.contains(_selectionId(item))
                  : null,
              onCategory: () => _isSelectMode
                  ? _toggleGroup(books.map((b) => b.rawBookId).toSet())
                  : _selectCategory(row.categoryId),
              onOpen: (item) {
                if (_isSelectMode) {
                  if (_selectionId(item) != null) _onItemTap(item);
                } else {
                  _showSingleBookActions(item, _localDownload(item, downloads));
                }
              },
              onManage: (item) => _manageBook(item, downloads),
              onMove: (item) {
                final moving =
                    _isSelectMode &&
                        _selectedBookIds.contains(_selectionId(item))
                    ? visible
                          .where(
                            (b) => _selectedBookIds.contains(_selectionId(b)),
                          )
                          .toList()
                    : [item];
                _assign(moving, row.categoryId);
              },
            );
          },
        ),
        if (single && !_isSelectMode)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            sliver: SliverList.separated(
              itemCount: visible.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) =>
                  _listItem(visible[i], categories, downloads),
            ),
          ),
        const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
      ],
    );
  }

  void _selectCategory(String? id) {
    setState(() => _selectedCategoryId = id);
  }

  Future<void> _showOptions(AppLocalizations l, bool canSelect) async {
    final result = await showModalBottomSheet<_ImportMenu>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ShelfFilterBar(
                onSelect: canSelect
                    ? () {
                        Navigator.pop(sheetContext);
                        FocusScope.of(context).unfocus();
                        _enterSelectMode(null);
                      }
                    : null,
                view: _view,
                onViewChanged: (value) {
                  Navigator.pop(sheetContext);
                  _setView(value);
                },
                sort: _sort,
                onSortChanged: (value) {
                  Navigator.pop(sheetContext);
                  setState(() => _sorts[_source] = value);
                  _remember('shelf_sort.${_source.name}', value.name);
                },
              ),
              const Divider(height: 1),
              for (final entry in [
                (
                  _ImportMenu.books,
                  Icons.add_rounded,
                  'local_import',
                  l.get('local_format_hint'),
                ),
                (
                  _ImportMenu.downloads,
                  Icons.download_done_rounded,
                  'local_from_downloads',
                  null,
                ),
                (
                  _ImportMenu.computer,
                  Icons.computer_outlined,
                  'local_computer',
                  null,
                ),
              ])
                ListTile(
                  leading: Icon(entry.$2),
                  title: Text(l.get(entry.$3)),
                  subtitle: entry.$4 == null ? null : Text(entry.$4!),
                  onTap: () => Navigator.pop(sheetContext, entry.$1),
                ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.list_alt_rounded),
                title: Text(l.get('import_booklist')),
                subtitle: Text(l.get('local_booklist_hint')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(sheetContext, _ImportMenu.booklist),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || result == null) return;
    switch (result) {
      case _ImportMenu.books:
        await _importBooks();
      case _ImportMenu.downloads:
        final added = await Navigator.pushNamed<bool>(
          context,
          AppRoutes.downloads,
          arguments: true,
        );
        if (mounted && added == true) {
          _closeSearch();
          _changeSource(ShelfSource.local);
          _selectCategory(null);
        }
      case _ImportMenu.computer:
        await importFromComputer(l);
      case _ImportMenu.booklist:
        await chooseBooklistSource(l);
    }
  }

  Future<void> _importBooks() async {
    if (await importLocalBooks(context, ref) && mounted) {
      _closeSearch();
      _changeSource(ShelfSource.local);
      _selectCategory(null);
    }
  }

  List<UnifiedShelfItem> _filteredItems(
    List<UnifiedShelfItem> all,
    ShelfSource? source,
    ShelfCategoriesState categories,
  ) {
    final query = _searchController.text.trim().toLowerCase();
    final result = all.where((item) {
      if (source != null && item.source != source) return false;
      if (_isSelectMode && _selectionId(item) == null) return false;
      final assigned = categories.categoryFor(item);
      if (_selectedCategoryId == uncategorizedId && assigned != null) {
        return false;
      }
      if (_selectedCategoryId != null &&
          _selectedCategoryId != uncategorizedId &&
          assigned != _selectedCategoryId) {
        return false;
      }
      if (query.isEmpty) return true;
      return item.displayBook.title.toLowerCase().contains(query) ||
          (item.displayBook.author?.toLowerCase().contains(query) ?? false);
    }).toList();
    if (_sort != ShelfSort.defaultOrder) {
      result.sort((a, b) {
        final left = _sort == ShelfSort.title
            ? a.displayBook.title
            : a.displayBook.author ?? '';
        final right = _sort == ShelfSort.title
            ? b.displayBook.title
            : b.displayBook.author ?? '';
        return left.toLowerCase().compareTo(right.toLowerCase());
      });
    }
    return result;
  }

  bool _sourceError(
    ShelfSource? source,
    AsyncValue<dynamic> library,
    AsyncValue<dynamic> weread,
  ) {
    if (source == ShelfSource.local) return false;
    return (source != ShelfSource.weread && library.hasError) ||
        (source != ShelfSource.library && weread.hasError);
  }

  Widget _appBar(
    AppLocalizations l,
    Set<String> visibleIds,
    int count,
    String category,
    Color paper,
  ) {
    if (_isSelectMode) {
      final all =
          visibleIds.isNotEmpty && _selectedBookIds.containsAll(visibleIds);
      final count = visibleIds.intersection(_selectedBookIds).length;
      final source = l.get('shelf_source_${_source.name}');
      final total = l
          .get('shelf_count')
          .replaceAll('{count}', '${visibleIds.length}');
      return SliverAppBar(
        pinned: true,
        backgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        leading: CloseButton(onPressed: _exitSelectMode),
        centerTitle: false,
        titleSpacing: 0,
        toolbarHeight: 28 + MediaQuery.textScalerOf(context).scale(34),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$count ${l.get('shelf_selected')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(
              '$source · $total',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          ShelfViewMenu(view: _view, compact: true, onViewChanged: _setView),
          TextButton(
            onPressed: visibleIds.isEmpty
                ? null
                : () => _toggleGroup(visibleIds),
            child: Text(l.get(all ? 'deselect_all' : 'select_all')),
          ),
        ],
      );
    }
    if (_searching) {
      final cs = Theme.of(context).colorScheme;
      final accent = cs.primary;
      return SliverAppBar(
        pinned: true,
        backgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        titleSpacing: 12,
        toolbarHeight: 64,
        title: SearchBar(
          controller: _searchController,
          autoFocus: true,
          hintText: l.get(
            _globalSearch ? 'shelf_search_all' : 'shelf_search_hint',
          ),
          textInputAction: TextInputAction.search,
          onChanged: (_) {
            _scrollController.jumpTo(0);
            setState(() {});
          },
          onSubmitted: (_) => FocusScope.of(context).unfocus(),
          leading: Icon(Icons.search_rounded, color: accent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          backgroundColor: WidgetStatePropertyAll(cs.surface),
          elevation: const WidgetStatePropertyAll(0),
          side: WidgetStatePropertyAll(BorderSide(color: accent)),
          constraints: const BoxConstraints(minHeight: 48),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.only(left: 16, right: 4),
          ),
          trailing: [
            if (_searchController.text.isNotEmpty)
              IconButton(
                tooltip: l.get('clear'),
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(_searchController.clear),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _closeSearch,
            child: Text(l.cancel, style: TextStyle(color: accent)),
          ),
        ],
      );
    }
    final scoped = _selectedCategoryId != null;
    final routed =
        widget.onLeaveTab == null && ModalRoute.of(context)?.canPop == true;
    final cs = Theme.of(context).colorScheme;
    return SliverAppBar(
      pinned: true,
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      foregroundColor: LibraryPanorama.ink(context),
      centerTitle: false,
      automaticallyImplyLeading: routed,
      leading: scoped
          ? BackButton(onPressed: () => _selectCategory(null))
          : null,
      titleSpacing: scoped || routed ? 0 : LibraryPanorama.horizontalInset,
      toolbarHeight: LibraryPanorama.toolbarHeight,
      expandedHeight: scoped ? null : 132,
      bottom: ShelfTabs(
        source: _source,
        onChanged: _changeSource,
        onManage: visibleIds.isEmpty ? null : () => _enterSelectMode(null),
      ),
      flexibleSpace: scoped
          ? null
          : const FlexibleSpaceBar(background: LibraryPanorama(focus: 1)),
      title: Row(
        children: [
          Flexible(
            child: Text(
              scoped ? category : l.get('shelf_title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: LibraryPanorama.titleStyle(
                context,
              ).copyWith(fontSize: scoped ? 23 : null),
            ),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              l.get('shelf_count').replaceAll('{count}', '$count'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: l.get('shelf_search_hint'),
          icon: const Icon(Icons.search_rounded),
          onPressed: () {
            setState(() => _searching = true);
          },
        ),
        IconButton(
          tooltip: l.get('shelf_all_categories'),
          icon: const Icon(Icons.sort_rounded),
          onPressed:
              _source == ShelfSource.weread &&
                  ref.watch(wereadShelfProvider).valueOrNull == null
              ? null
              : () => _openCategories(),
        ),
        IconButton(
          tooltip: l.get('more'),
          icon: const Icon(Icons.more_horiz),
          onPressed: () => _showOptions(l, visibleIds.isNotEmpty),
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  void _closeSearch() {
    setState(() {
      _searchController.clear();
      _searching = false;
    });
  }

  Widget _errorBanner(AppLocalizations l, ShelfSource? source) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Card(
      child: ListTile(
        leading: const Icon(Icons.wifi_off_rounded),
        title: Text(l.get('shelf_source_load_failed')),
        trailing: TextButton(
          onPressed: () {
            if (source != ShelfSource.weread) {
              ref.read(savedBooksProvider.notifier).loadSavedBooks();
            }
            if (source != ShelfSource.library) {
              ref.invalidate(wereadShelfProvider);
            }
          },
          child: Text(l.get('retry')),
        ),
      ),
    ),
  );

  static const _gridPadding = 16.0;
  static const _gridSpacing = 14.0;

  Widget _sourceGroup(
    AppLocalizations l,
    ShelfSource source,
    List<UnifiedShelfItem> all,
    ShelfCategoriesState categories,
    List<DownloadTask> downloads, {
    required bool showHeader,
  }) {
    final items = all.where((item) => item.source == source).toList();
    if (items.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final columns = _shelfColumns;
    final cellWidth =
        (MediaQuery.sizeOf(context).width -
            _gridPadding * 2 -
            _gridSpacing * (columns - 1)) /
        columns;
    return SliverMainAxisGroup(
      slivers: [
        if (showHeader)
          SliverToBoxAdapter(child: _groupHeader(l, source, items.length)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(_gridPadding, 4, _gridPadding, 12),
          sliver: _globalSearch || _view == ShelfView.list
              ? SliverList.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, index) =>
                      _listItem(items[index], categories, downloads),
                )
              : SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: _gridSpacing,
                    mainAxisSpacing: 16,
                    mainAxisExtent:
                        cellWidth / ShelfGridItem.coverAspectRatio +
                        ShelfGridItem.captionHeight,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, index) =>
                      _gridItem(items[index], categories, downloads),
                ),
        ),
      ],
    );
  }

  Widget _groupHeader(AppLocalizations l, ShelfSource source, int count) {
    final theme = Theme.of(context);
    final weread = source == ShelfSource.weread;
    return Padding(
      padding: const EdgeInsets.fromLTRB(_gridPadding, 12, _gridPadding, 8),
      child: Row(
        children: [
          Icon(
            source == ShelfSource.local
                ? Icons.phone_android_rounded
                : weread
                ? Icons.wechat_rounded
                : Icons.library_books_rounded,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 6),
          Text(
            l.get(
              source == ShelfSource.local
                  ? 'shelf_source_local'
                  : weread
                  ? 'shelf_source_weread'
                  : 'shelf_source_library',
            ),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  int get _shelfColumns =>
      ((MediaQuery.sizeOf(context).width - _gridPadding * 2) / 115)
          .floor()
          .clamp(3, 8);

  String? _categoryName(
    UnifiedShelfItem item,
    ShelfCategoriesState categories,
  ) {
    final id = categories.categoryFor(item);
    if (id == null) return null;
    for (final category in categories.categories) {
      if (category.id == id) return category.name;
    }
    return null;
  }

  DownloadTask? _localDownload(
    UnifiedShelfItem item,
    List<DownloadTask> downloads,
  ) {
    if (item.source == ShelfSource.weread) return null;
    for (final task in downloads) {
      if (task.id == item.rawBookId &&
          task.status == DownloadStatus.completed &&
          task.filePath != null) {
        return task;
      }
    }
    return null;
  }

  void _manageBook(UnifiedShelfItem item, List<DownloadTask> downloads) {
    if (_isSelectMode) return;
    if (_searching) {
      _showSingleBookActions(item, _localDownload(item, downloads));
    } else {
      _enterSelectMode(item.rawBookId);
    }
  }

  Widget _gridItem(
    UnifiedShelfItem item,
    ShelfCategoriesState categories,
    List<DownloadTask> downloads,
  ) {
    final id = _selectionId(item);
    final local = _localDownload(item, downloads);
    return ShelfGridItem(
      item: item,
      isSelectMode: _isSelectMode && id != null,
      isSelected: id != null && _selectedBookIds.contains(id),
      categoryName: _categoryName(item, categories),
      isDownloaded: local != null,
      onTap: () => _onItemTap(item),
      onLongPress: () => _manageBook(item, downloads),
    );
  }

  Widget _listItem(
    UnifiedShelfItem item,
    ShelfCategoriesState categories,
    List<DownloadTask> downloads,
  ) {
    final id = _selectionId(item);
    final local = _localDownload(item, downloads);
    return ShelfListItem(
      item: item,
      isSelectMode: _isSelectMode && id != null,
      isSelected: id != null && _selectedBookIds.contains(id),
      categoryName: _categoryName(item, categories),
      isDownloaded: local != null,
      onTap: () => _onItemTap(item),
      onLongPress: () => _manageBook(item, downloads),
    );
  }

  Widget _emptyState(
    AppLocalizations l,
    ShelfSource? source,
    bool hasSourceError,
  ) {
    final searched = _searchController.text.trim().isNotEmpty;
    final filtered = searched || _selectedCategoryId != null;
    final title = hasSourceError
        ? l.get('shelf_source_load_failed')
        : filtered
        ? l.get('shelf_no_matches')
        : source == ShelfSource.weread
        ? l.get('weread_shelf_empty')
        : l.get('shelf_empty');
    final message = hasSourceError
        ? l.get('shelf_retry_hint')
        : filtered
        ? l.get('shelf_try_other_filter')
        : source == ShelfSource.weread
        ? l.get('shelf_weread_empty_hint')
        : l.get(
            source == ShelfSource.local
                ? 'local_import_hint'
                : 'shelf_empty_message',
          );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              filtered ? Icons.search_off_rounded : Icons.auto_stories_outlined,
              size: 54,
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 14),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 7),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: hasSourceError
                  ? () {
                      if (source != ShelfSource.weread) {
                        ref.read(savedBooksProvider.notifier).loadSavedBooks();
                      }
                      if (source != ShelfSource.library) {
                        ref.invalidate(wereadShelfProvider);
                      }
                    }
                  : filtered
                  ? () => setState(() {
                      _searchController.clear();
                      _selectedCategoryId = null;
                    })
                  : source == ShelfSource.local
                  ? _importBooks
                  : source == ShelfSource.weread
                  ? () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const WereadMobileHubScreen(),
                      ),
                    )
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SearchScreen(),
                      ),
                    ),
              child: Text(
                hasSourceError
                    ? l.get('retry')
                    : filtered
                    ? l.get('shelf_clear_filters')
                    : source == ShelfSource.weread
                    ? l.get('shelf_open_weread')
                    : l.get(
                        source == ShelfSource.local
                            ? 'local_import'
                            : 'shelf_find_books',
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar(AppLocalizations l, List<UnifiedShelfItem> selected) {
    final cs = Theme.of(context).colorScheme;
    final enabled = selected.isNotEmpty && !_removing;
    final ids = selected.map((book) => book.rawBookId).toSet();
    return Material(
      color: LibraryPanorama.paper(context),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_removing)
              const LinearProgressIndicator(minHeight: 2)
            else
              const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      icon: const Icon(Icons.drive_file_move_outline, size: 20),
                      onPressed: enabled
                          ? () => _openCategories(assign: selected)
                          : null,
                      label: Text(
                        l.get('shelf_add_to_category'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  if (_source != ShelfSource.weread) const SizedBox(width: 12),
                  if (_source == ShelfSource.library)
                    IconButton(
                      tooltip: l.get('share_booklist'),
                      onPressed: enabled ? () => showSharePreview(ids) : null,
                      icon: const Icon(Icons.ios_share_rounded),
                    ),
                  if (_source != ShelfSource.weread)
                    IconButton(
                      tooltip: l.get(
                        _source == ShelfSource.local
                            ? 'local_remove'
                            : 'batch_remove',
                      ),
                      color: cs.error,
                      onPressed: enabled
                          ? () => _source == ShelfSource.local
                                ? _removeLocal(selected)
                                : _removeFavorites(ids)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _removeFavorites(Set<String> ids) async {
    final l = AppLocalizations.of(context);
    final confirmed = await askLibrary(
      context,
      title: l.get('confirm_remove_title'),
      message: l.get('confirm_remove_msg').replaceAll('%d', '${ids.length}'),
      primary: l.get('remove'),
      secondary: l.cancel,
      destructive: true,
    );
    if (!mounted || confirmed != true) return;
    setState(() => _removing = true);
    try {
      final failed = await ref
          .read(savedBooksProvider.notifier)
          .unsaveBooks(ids);
      if (!mounted) return;
      if (failed.isEmpty) {
        _exitSelectMode();
        AppToast.success(l.get('favorite_removed'));
      } else {
        _selectedBookIds
          ..clear()
          ..addAll(failed);
        AppToast.error(
          l
              .get('shelf_remove_failed')
              .replaceAll('{count}', '${failed.length}'),
        );
      }
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  String? _selectionId(UnifiedShelfItem item) =>
      item.source == _source ? item.rawBookId : null;

  void _onItemTap(UnifiedShelfItem item) {
    final id = _selectionId(item);
    if (_isSelectMode && id != null) {
      _toggleSelect(id);
      return;
    }
    if (_isSelectMode) return;
    if (item.source == ShelfSource.local) {
      final local = _localDownload(item, ref.read(downloadProvider));
      if (local != null) _quickAction(item, local);
      return;
    }
    if (item.source == ShelfSource.weread) {
      Navigator.of(
        context,
      ).pushNamed(AppRoutes.wereadBookDetail, arguments: item.rawBookId);
      return;
    }
    final book = item.displayBook.original;
    if (book is Book) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const BookDetailScreen(),
          settings: RouteSettings(arguments: book),
        ),
      );
    }
  }

  Future<void> _quickAction(UnifiedShelfItem item, DownloadTask? local) async {
    if (local != null) {
      await DownloadActions(local).open(context, ref);
      return;
    }
    final uri = Uri.tryParse(item.deepLink ?? '');
    if (item.source == ShelfSource.weread &&
        uri != null &&
        uri.hasScheme &&
        !kIsWeb) {
      try {
        if (defaultTargetPlatform == TargetPlatform.android) {
          await AndroidIntent(
            action: 'android.intent.action.VIEW',
            data: uri.toString(),
            package: 'com.tencent.weread',
          ).launch();
          return;
        }
        if (defaultTargetPlatform == TargetPlatform.iOS &&
            await launchUrl(
              uri,
              mode: LaunchMode.externalNonBrowserApplication,
            )) {
          return;
        }
      } catch (error) {
        debugPrint('Could not open WeRead: ${error.runtimeType}');
      }
    }
    if (mounted) _onItemTap(item);
  }

  Future<void> _showSingleBookActions(
    UnifiedShelfItem item,
    DownloadTask? local,
  ) async {
    final l = AppLocalizations.of(context);
    ModalRoute<dynamic>? sheetRoute;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        sheetRoute = ModalRoute.of(sheetContext);
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 4, 22, 14),
                  child: Column(
                    children: [
                      Container(
                        width: 110,
                        height: 163,
                        decoration: const BoxDecoration(
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 14,
                              offset: Offset(2, 6),
                            ),
                          ],
                        ),
                        child: CabinetCover(item: item),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        item.displayBook.title,
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        [
                          if (item.displayBook.author?.isNotEmpty == true)
                            item.displayBook.author!,
                          _categoryName(
                                item,
                                ref.read(shelfCategoriesProvider(item.source)),
                              ) ??
                              l.get('shelf_uncategorized'),
                        ].join(' · '),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (item.source == ShelfSource.weread || local != null)
                  ListTile(
                    leading: const Icon(Icons.menu_book_rounded),
                    title: Text(
                      l.get(
                        item.source == ShelfSource.weread
                            ? 'weread_open_in_app'
                            : 'open_file',
                      ),
                    ),
                    onTap: () => Navigator.pop(sheetContext, 'quick'),
                  ),
                ListTile(
                  leading: const Icon(Icons.label_outline_rounded),
                  title: Text(l.get('shelf_add_to_category')),
                  onTap: () => Navigator.pop(sheetContext, 'category'),
                ),
                if (item.source == ShelfSource.local)
                  ListTile(
                    leading: const Icon(Icons.remove_circle_outline),
                    title: Text(l.get('local_remove')),
                    onTap: () => Navigator.pop(sheetContext, 'remove'),
                  )
                else
                  ListTile(
                    leading: const Icon(Icons.info_outline_rounded),
                    title: Text(l.get('shelf_view_details')),
                    onTap: () => Navigator.pop(sheetContext, 'detail'),
                  ),
              ],
            ),
          ),
        );
      },
    );
    await sheetRoute?.completed;
    if (!mounted) return;
    if (action == 'quick') {
      await _quickAction(item, local);
    } else if (action == 'category') {
      await _openCategories(assign: [item]);
    } else if (action == 'remove') {
      await _removeLocal([item]);
    } else if (action == 'detail') {
      _onItemTap(item);
    }
  }

  Future<void> _removeLocal(List<UnifiedShelfItem> items) async {
    final l = AppLocalizations.of(context);
    final confirmed = await askLibrary(
      context,
      title: l.get('local_remove'),
      subject: items.length == 1
          ? items.first.displayBook.title
          : l.get('shelf_count').replaceAll('{count}', '${items.length}'),
      message: l.get('local_remove_hint'),
      secondary: l.cancel,
      primary: l.get('local_remove'),
    );
    if (!mounted || confirmed != true) return;
    final categories = ref.read(
      shelfCategoriesProvider(ShelfSource.local).notifier,
    );
    setState(() => _removing = true);
    try {
      await ref
          .read(downloadProvider.notifier)
          .setLocalShelf(items.map((item) => item.rawBookId).toSet(), false);
      if (mounted) _exitSelectMode();
    } catch (error) {
      AppToast.error(
        l.get('shelf_remove_failed').replaceAll('{count}', '${items.length}'),
      );
      return;
    } finally {
      if (mounted) setState(() => _removing = false);
    }
    try {
      await categories.assign(items, null);
    } catch (error) {
      AppToast.error(l.get('shelf_category_save_failed'));
    }
  }

  void _changeSource(ShelfSource value) {
    _exitSelectMode();
    setState(() => _source = value);
    if (widget.initialSource == null) _remember('shelf_last', value.name);
  }

  void _toggleGroup(Set<String> ids) => setState(() {
    if (_selectedBookIds.containsAll(ids)) {
      _selectedBookIds.removeAll(ids);
    } else {
      _selectedBookIds.addAll(ids);
    }
  });

  void _toggleSelect(String id) => setState(() {
    if (!_selectedBookIds.add(id)) _selectedBookIds.remove(id);
  });

  void _enterSelectMode(String? id) {
    HapticFeedback.mediumImpact();
    setState(() {
      _isSelectMode = true;
      if (id != null) _selectedBookIds.add(id);
    });
  }

  void _exitSelectMode() {
    if (!_isSelectMode && _selectedBookIds.isEmpty) return;
    setState(() {
      _isSelectMode = false;
      _selectedBookIds.clear();
    });
  }

  Future<void> _openCategories({List<UnifiedShelfItem>? assign}) async {
    FocusScope.of(context).unfocus();
    final choice = await showModalBottomSheet<CategoryChoice>(
      context: context,
      useSafeArea: true,
      backgroundColor: LibraryPanorama.paper(context),
      clipBehavior: Clip.antiAlias,
      isScrollControlled: true,
      builder: (_) => ShelfCategorySheet(
        source: assign?.first.source ?? _source,
        currentId: _selectedCategoryId,
        assign: assign,
      ),
    );
    if (!mounted) return;
    if (choice != null && assign != null) {
      _exitSelectMode();
      _message(AppLocalizations.of(context).get('shelf_category_saved'));
    } else if (choice != null) {
      _selectCategory(choice.id);
    } else if (_selectedCategoryId != null &&
        _selectedCategoryId != uncategorizedId &&
        !ref
            .read(shelfCategoriesProvider(_source))
            .categories
            .any((c) => c.id == _selectedCategoryId)) {
      _selectCategory(null);
    }
  }

  Future<void> _assign(List<UnifiedShelfItem> items, String? id) async {
    final l = AppLocalizations.of(context);
    try {
      await ref
          .read(shelfCategoriesProvider(items.first.source).notifier)
          .assign(items, id == uncategorizedId ? null : id);
      if (mounted) {
        _exitSelectMode();
        _message(l.get('shelf_category_saved'));
      }
    } catch (error) {
      if (mounted) _message(l.get('shelf_category_save_failed'));
    }
  }

  void _message(String message) => AppToast.show(message);
}

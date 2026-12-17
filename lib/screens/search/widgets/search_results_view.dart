import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../l10n/app_localizations.dart';
import '../../../search/book_search_controller.dart';
import '../../../search/edition_grouping.dart';
import '../../../search/search_source.dart';
import '../../../widgets/book_card.dart';
import '../../../widgets/library_panorama.dart';
import '../../../widgets/book_cover_hero.dart';
import 'edition_row.dart';
import 'result_common.dart';

class SearchResultsView extends ConsumerStatefulWidget {
  final SearchSource source;
  final SearchViewState state;
  final ScrollController scrollController;
  final bool gridMode;
  final VoidCallback onToggleGrid;
  final VoidCallback onRetryMore;
  final VoidCallback onLoadMore;
  final SearchFiltersChanged onFiltersChanged;

  const SearchResultsView({
    super.key,
    required this.source,
    required this.state,
    required this.scrollController,
    required this.gridMode,
    required this.onToggleGrid,
    required this.onRetryMore,
    required this.onLoadMore,
    required this.onFiltersChanged,
  });

  @override
  ConsumerState<SearchResultsView> createState() => _SearchResultsViewState();
}

class _SearchResultsViewState extends ConsumerState<SearchResultsView> {
  final _selected = <String, String>{};
  Object _session = Object();
  SearchViewState get state => widget.state;
  SearchSource get source => widget.source;
  bool get gridMode => widget.gridMode;

  @override
  void didUpdateWidget(SearchResultsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (state.sourceId != oldWidget.state.sourceId ||
        state.query != oldWidget.state.query ||
        !mapEquals(state.resultFilters, oldWidget.state.resultFilters)) {
      _selected.clear();
      _session = Object();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final filters = state.resultFilters;
    final layout = source.layoutFor(filters);
    final isBooks = layout == SearchResultLayout.books;
    final groups = isBooks && source.mergesEditions
        ? groupEditions(state.items)
        : [
            for (final b in state.items) EditionGroup([b]),
          ];

    final highlight = groups.isNotEmpty && source.showsBestMatch(filters);
    Widget result(int i) {
      final group = groups[i];
      final key = editionKey(group.primary);
      final chosen = _selected[key];
      final book = chosen == null
          ? group.primary
          : group.editions.where((b) => b.id == chosen).firstOrNull ??
                group.primary;
      final heroTag = book.isWeread || MediaQuery.disableAnimationsOf(context)
          ? null
          : bookCoverHeroTag('search-$i', book.id);
      if (gridMode && !source.mergesEditions) {
        return BookCard(
          book: book,
          searchResult: true,
          heroTag: heroTag,
          onTap: () =>
              source.open(context, ref, book, filters, heroTag: heroTag),
        );
      }
      return EditionRow(
        key: ValueKey(group.primary.id),
        group: group,
        book: book,
        source: source,
        filters: filters,
        heroTag: heroTag,
        grid: gridMode,
        featured: !gridMode && highlight && i == 0,
        onSelected: (edition) => setState(() => _selected[key] = edition.id),
      );
    }

    final offset = highlight ? 1 : 0;
    final slivers = <Widget>[
      PinnedHeaderSliver(
        child: Material(
          color: LibraryPanorama.paper(context),
          child: _summary(context, t, isBooks, groups.length),
        ),
      ),
      if (!isBooks)
        SliverList.builder(
          itemCount: groups.length,
          itemBuilder: (_, i) => TextResultTile(
            item: groups[i].primary,
            source: source,
            filters: filters,
          ),
        )
      else if (gridMode)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          sliver: SliverLayoutBuilder(
            builder: (context, constraints) {
              final columns = ((constraints.crossAxisExtent + 14) / 232)
                  .ceil()
                  .clamp(1, 6);
              final width =
                  (constraints.crossAxisExtent - 14 * (columns - 1)) / columns;
              // 版本入口与长书名按行自然撑开，单版本结果不预留空按钮位。
              if (source.mergesEditions) {
                return SliverList.builder(
                  itemCount: (groups.length + columns - 1) ~/ columns,
                  itemBuilder: (_, row) => Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 14,
                      children: [
                        for (
                          var i = row * columns;
                          i < (row + 1) * columns && i < groups.length;
                          i++
                        )
                          SizedBox(width: width, child: result(i)),
                      ],
                    ),
                  ),
                );
              }
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              return SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: width / .60 + 90 * (scale - 1),
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 12,
                ),
                itemCount: groups.length,
                itemBuilder: (_, i) => result(i),
              );
            },
          ),
        )
      else ...[
        if (highlight) SliverToBoxAdapter(child: result(0)),
        SliverList.builder(
          itemCount: groups.length - offset,
          itemBuilder: (_, i) => result(i + offset),
        ),
      ],
      SliverToBoxAdapter(child: _footer(context, t)),
    ];

    // 末页可能只有一本，或整页都合并进了已有版本，无法靠滚动继续加载。
    if (state.hasMore &&
        !state.isLoading &&
        !state.isLoadingMore &&
        state.error == null &&
        state.loadMoreError == null) {
      final page = state;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || state != page || !widget.scrollController.hasClients) {
          return;
        }
        if (widget.scrollController.position.extentAfter < 300) {
          widget.onLoadMore();
        }
      });
    }
    return CustomScrollView(
      key: PageStorageKey((_session, gridMode)),
      controller: widget.scrollController,
      slivers: slivers,
    );
  }

  Widget _summary(
    BuildContext context,
    AppLocalizations t,
    bool isBooks,
    int visibleCount,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final filters = state.resultFilters;
    final direction = source
        .filters(t, Localizations.localeOf(context).languageCode)
        .where((g) => g.display == SearchFilterDisplay.direction)
        .firstOrNull;
    final count = t
        .get(isBooks ? 'search_results_count' : 'weread_search_results_count')
        .replaceAll('{count}', '$visibleCount');
    final page = state.totalPages != null && state.totalPages! > 1
        ? ' · ${t.get('search_page_progress').replaceAll('{current}', '${state.currentPage}').replaceAll('{total}', '${state.totalPages}')}'
        : '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$count$page',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: cs.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (direction != null)
            _directionButton(
              direction,
              filters[direction.id] ?? direction.defaultValue,
            ),
          if (isBooks)
            IconButton(
              tooltip: t.get(gridMode ? 'list_view' : 'grid_view'),
              icon: Icon(
                gridMode ? Icons.view_agenda_outlined : Icons.grid_view_rounded,
                size: 20,
                color: cs.onSurfaceVariant,
              ),
              onPressed: widget.onToggleGrid,
            ),
        ],
      ),
    );
  }

  Widget _directionButton(SearchFilterGroup group, String? current) {
    final next = group.options.firstWhere((o) => o.value != current);
    return Tooltip(
      message: '${group.title} · ${next.label}',
      child: TextButton.icon(
        icon: const Icon(Icons.swap_vert_rounded, size: 18),
        label: Text(group.labelOf(current)),
        onPressed: () => widget.onFiltersChanged({group: next.value}),
      ),
    );
  }

  Widget _footer(BuildContext context, AppLocalizations t) {
    if (state.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (state.loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Row(
          children: [
            Expanded(child: Text(t.get('search_more_failed'))),
            TextButton(
              onPressed: widget.onRetryMore,
              child: Text(t.get('search_retry')),
            ),
          ],
        ),
      );
    }
    return SizedBox(height: MediaQuery.paddingOf(context).bottom + 24);
  }
}

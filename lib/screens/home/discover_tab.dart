import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../l10n/app_localizations.dart';
import '../../models/display_book.dart';
import '../../providers/auth_provider.dart';
import '../../providers/books_provider.dart';
import '../../providers/download_provider.dart';
import '../../providers/weread_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/update_service.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/book_card.dart';
import '../../widgets/book_cover_hero.dart';
import '../../widgets/domain_selector.dart';
import '../../widgets/library_artwork.dart';
import '../../widgets/library_panorama.dart';
import '../../widgets/update_dialog.dart';
import '../book_detail/book_detail_args.dart';
import '../downloads/download_actions.dart';
import 'widgets/featured_books.dart';
import 'widgets/olib_navigation.dart';
import 'widgets/home_quick_actions.dart';

class DiscoverTab extends ConsumerStatefulWidget {
  const DiscoverTab({super.key, required this.onSelect});
  final ValueChanged<HomeTab> onSelect;
  @override
  ConsumerState<DiscoverTab> createState() => _DiscoverTabState();
}

class _DiscoverTabState extends ConsumerState<DiscoverTab> {
  int _rotation = 0;
  @override
  void initState() {
    super.initState();
    // Check for updates after frame is rendered
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForUpdates();
    });
  }

  /// 寻书入口：BYOK 无需登录，未配置 AI 服务时由寻书页在首次寻书前引导去设置
  void _openPrescriber() {
    Navigator.of(context).pushNamed(AppRoutes.prescriber);
  }

  Future<void> _checkForUpdates() async {
    final hasUpdate = await UpdateService.checkForUpdate();

    if (!hasUpdate || !mounted) return;

    final locale = Localizations.localeOf(context).languageCode;
    final isZh = locale == 'zh';

    if (UpdateService.forceUpdate) {
      // Force update - non-dismissable dialog with download channels
      showUpdateDialog(context);
    } else if (!UpdateService.isVersionDismissed()) {
      // Normal update - show toast (non-intrusive)
      AppToast.show(
        isZh
            ? '发现新版本 ${UpdateService.latestVersion}'
            : 'New version ${UpdateService.latestVersion} available',
        actionLabel: isZh ? '更新' : 'Update',
        onAction: () {
          if (mounted) showUpdateDialog(context);
        },
      );

      // Mark as shown (will show again next day)
      UpdateService.dismissUpdate();
    }
  }

  void _open(DisplayBook book, {Object? tag}) {
    if ((book.asZLibBook?.id ?? 0) < 0) {
      final task = ref
          .read(downloadProvider)
          .where((t) => t.id == book.id)
          .firstOrNull;
      if (task != null) DownloadActions(task).open(context, ref);
      return;
    }
    if (book.isWeread) {
      Navigator.of(context).pushNamed(
        AppRoutes.wereadBookDetail,
        arguments: WereadBookDetailArgs(book: book, heroTag: tag),
      );
    } else {
      Navigator.of(context).pushNamed(
        AppRoutes.bookDetail,
        arguments: BookDetailArgs(book: book.asZLibBook!, heroTag: tag),
      );
    }
  }

  void _retry() {
    ref.invalidate(recommendedBooksProvider);
    ref.invalidate(wereadRecommendProvider);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final zh = t.locale.languageCode == 'zh';
    final offline = ref.watch(authProvider.select((s) => s.lineUnavailable));
    final recommendations = ref.watch(homeRecommendedProvider);
    final books = recommendations.valueOrNull ?? const <DisplayBook>[];
    final loading = books.isEmpty && recommendations.isLoading;
    final fallback = books.isEmpty && !loading;
    final available = fallback
        ? ref
              .watch(downloadProvider)
              .where(
                (task) =>
                    task.status == DownloadStatus.completed &&
                    !task.missingFile &&
                    task.filePath != null,
              )
              .map((task) => task.book.toDisplay())
              .toList()
        : books;

    // 轮播可翻遍整个书单。只把首屏的几本移到前面，网格从其余书开始。
    final seen = <(BookSource, String)>{};
    final unique = [
      for (final book in available)
        if (seen.add((book.source, book.id))) book,
    ];
    final lead = unique
        .where((book) => book.cover?.trim().isNotEmpty == true)
        .take(5)
        .toSet();
    for (final book in unique) {
      if (lead.length >= 5) break;
      lead.add(book);
    }
    final rest = unique.where((book) => !lead.contains(book)).toList();
    final featured = [...lead, ...rest];
    final header = _header(t);
    final hasMore =
        !fallback &&
        !loading &&
        ref.read(wereadRecommendProvider.notifier).hasMore;
    return Scaffold(
      backgroundColor: LibraryPanorama.paper(context),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                if (offline) _buildLineUnavailableBanner(context, zh),
                Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: MediaQuery.paddingOf(context).top + 185,
                      child: const LibraryPanorama.discover(),
                    ),
                    if (featured.isNotEmpty)
                      FeaturedBooks(
                        key: ValueKey(fallback),
                        books: featured,
                        header: header,
                        onOpen: _open,
                        onLoadMore: hasMore ? _loadMore : null,
                      )
                    else
                      Column(
                        children: [
                          header,
                          if (loading)
                            const _LoadingCover()
                          else
                            _empty(t, zh, recommendations.hasError),
                        ],
                      ),
                  ],
                ),
                if (fallback && featured.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            zh ? '正在展示本地下载' : 'Showing local downloads',
                          ),
                        ),
                        TextButton(
                          onPressed: _retry,
                          child: Text(t.get('retry')),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: HomeQuickActions(
                    onOpenPrescriber: _openPrescriber,
                    onOpenWeread: () => widget.onSelect(HomeTab.weread),
                  ),
                ),
                if (rest.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 15, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            fallback
                                ? t.downloads
                                : zh
                                ? '为你推荐'
                                : 'For you',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (rest.length > 3)
                          TextButton.icon(
                            onPressed: () => setState(
                              () => _rotation = (_rotation + 3) % rest.length,
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 17),
                            label: Text(zh ? '换一换' : 'Shuffle'),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (rest.isNotEmpty || hasMore) _grid(rest, hasMore, t),
          const SliverPadding(padding: EdgeInsets.only(bottom: 28)),
        ],
      ),
    );
  }

  void _loadMore() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(wereadRecommendProvider.notifier).loadMore();
    });
  }

  Widget _header(AppLocalizations t) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 10, 30),
        child: Row(
          children: [
            SizedBox(
              width: 72,
              child: FittedBox(
                child: LibraryWordmark(
                  ink: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white
                      : const Color(0xFF143DAA),
                ),
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: t.get('download_history'),
              icon: const Icon(Icons.access_time_rounded, size: 23),
              onPressed: () =>
                  Navigator.of(context).pushNamed(AppRoutes.history),
            ),
            IconButton(
              tooltip: t.search,
              icon: const Icon(Icons.search_rounded, size: 26),
              onPressed: () => widget.onSelect(HomeTab.search),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty(AppLocalizations t, bool zh, bool failed) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 28),
      child: Column(
        children: [
          Icon(
            Icons.auto_stories_rounded,
            size: 76,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 18),
          Text(
            failed
                ? (zh ? '推荐暂时不可用' : 'Recommendations unavailable')
                : (zh ? '从一本书开始' : 'Find your next book'),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            children: [
              FilledButton.icon(
                onPressed: () => widget.onSelect(HomeTab.search),
                icon: const Icon(Icons.search),
                label: Text(t.get('search_books')),
              ),
              TextButton(onPressed: _retry, child: Text(t.get('retry'))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _grid(List<DisplayBook> books, bool hasMore, AppLocalizations t) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context);
          final columns =
              (constraints.crossAxisExtent / (scale.scale(14) > 21 ? 130 : 104))
                  .round()
                  .clamp(2, 7);
          final width =
              (constraints.crossAxisExtent - 16 * (columns - 1)) / columns;
          final height = BookCard.compactHeightFor(width);
          final cs = Theme.of(context).colorScheme;
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisExtent:
                  height + 14 + scale.scale(14) * 1.5 + scale.scale(12) * 1.5,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
            ),
            itemCount: books.length + (hasMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == books.length) {
                _loadMore();
                return const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                );
              }
              final book = books[(index + _rotation) % books.length];
              final tag = MediaQuery.disableAnimationsOf(context)
                  ? null
                  : bookCoverHeroTag(
                      'home-$index-${book.source.name}',
                      book.id,
                    );
              final source = t.get(
                book.isWeread ? 'source_weread' : 'source_zlibrary',
              );
              void open() => _open(book, tag: tag);
              return Semantics(
                button: true,
                label: [book.title, book.author, source].nonNulls.join(', '),
                onTap: open,
                excludeSemantics: true,
                child: InkWell(
                  onTap: open,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: width,
                        height: height,
                        child: BookCard(
                          book: book,
                          compact: true,
                          heroTag: tag,
                          onTap: open,
                        ),
                      ),
                      const SizedBox(height: 9),
                      Text(
                        book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        book.author?.trim().isNotEmpty == true
                            ? book.author!
                            : source,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildLineUnavailableBanner(BuildContext context, bool isZh) {
    return Material(
      color: Colors.orange.shade50,
      child: InkWell(
        // DomainNotifier.setDomain handles reverify + cache invalidation
        // internally, so just opening the picker is enough.
        onTap: () => showDialog(
          context: context,
          builder: (_) => const DomainSelectionDialog(),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.cloud_off_outlined,
                  color: Colors.orange.shade800,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isZh ? '当前线路不可用' : 'Current line unavailable',
                        style: TextStyle(
                          color: Colors.orange.shade900,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        isZh
                            ? '已使用缓存登录信息，点此切换线路'
                            : 'Using cached login. Tap to switch line.',
                        style: TextStyle(
                          color: Colors.orange.shade800,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  color: Colors.orange.shade700,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadingCover extends StatelessWidget {
  const _LoadingCover();
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        children: [
          Container(
            height: 200,
            width: 140,
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 18),
          const SizedBox(width: 120, child: LinearProgressIndicator()),
        ],
      ),
    );
  }
}

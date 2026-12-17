import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/zlibrary_provider.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import '../../models/display_book.dart';
import '../search/widgets/result_common.dart';
import '../../widgets/book_cover_hero.dart';
import '../book_detail/book_detail_args.dart';
import '../../widgets/loading_widget.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/library_panorama.dart';
import '../../routes/app_routes.dart';
import '../../l10n/app_localizations.dart';

/// Arguments for SimilarBooksScreen
class SimilarBooksArgs {
  final int bookId;
  final String hashId;
  final String bookTitle;

  const SimilarBooksArgs({
    required this.bookId,
    required this.hashId,
    required this.bookTitle,
  });
}

class SimilarBooksScreen extends ConsumerStatefulWidget {
  const SimilarBooksScreen({super.key});

  @override
  ConsumerState<SimilarBooksScreen> createState() => _SimilarBooksScreenState();
}

class _SimilarBooksScreenState extends ConsumerState<SimilarBooksScreen> {
  late final SimilarBooksArgs _args;
  List<Book> _books = const [];
  bool _started = false;
  bool _loading = false;
  bool _error = false;
  bool _list = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _args = ModalRoute.of(context)!.settings.arguments as SimilarBooksArgs;
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final result = await ref
          .read(zlibraryApiProvider)
          .similar(_args.bookId.toString(), _args.hashId);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = !result.success || result.data == null;
        if (!_error) _books = result.data!;
      });
    } catch (error) {
      debugPrint('Similar books failed: ${error.runtimeType}');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final short = MediaQuery.sizeOf(context).height < 580;
    return Scaffold(
      backgroundColor: LibraryPanorama.paper(context),
      appBar: LibraryAppBar(
        title: t.get('similar_books'),
        compact: short,
        focus: .58,
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _args.bookTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_books.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Text(
                      t
                          .get('shelf_count')
                          .replaceAll('{count}', '${_books.length}'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    IconButton(
                      tooltip: t.get(_list ? 'grid_view' : 'list_view'),
                      icon: Icon(
                        _list
                            ? Icons.grid_view_rounded
                            : Icons.view_list_outlined,
                      ),
                      onPressed: () => setState(() => _list = !_list),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(child: _body(t)),
          ],
        ),
      ),
    );
  }

  Widget _body(AppLocalizations t) {
    if (_books.isEmpty) {
      if (_loading) {
        return LoadingWidget(message: t.get('loading_similar_books'));
      }
      return EmptyState(
        icon: _error ? Icons.cloud_off_outlined : Icons.auto_stories_outlined,
        title: t.get(_error ? 'similar_failed' : 'no_similar_books'),
        action: FilledButton(
          onPressed: _error ? _load : () => Navigator.maybePop(context),
          child: Text(t.get(_error ? 'retry' : 'similar_return')),
        ),
      );
    }
    return Column(
      children: [
        if (_error)
          Row(
            children: [
              const SizedBox(width: 20),
              Expanded(child: Text(t.get('similar_failed'))),
              TextButton(onPressed: _load, child: Text(t.get('retry'))),
            ],
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: LayoutBuilder(
              builder: (context, box) {
                final scale = MediaQuery.textScalerOf(context);
                final cols = scale.scale(14) > 19
                    ? (box.maxWidth / 154).floor().clamp(2, 6)
                    : (box.maxWidth / 120).floor().clamp(3, 6);
                final width = (box.maxWidth - 40 - 16 * (cols - 1)) / cols;
                const padding = EdgeInsets.fromLTRB(20, 6, 20, 28);
                const physics = AlwaysScrollableScrollPhysics();
                final scroll = _list
                    ? ListView.separated(
                        key: const PageStorageKey('similar-list'),
                        physics: physics,
                        padding: padding,
                        itemCount: _books.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 18),
                        itemBuilder: (_, i) => _tile(i, 76),
                      )
                    : GridView.builder(
                        key: const PageStorageKey('similar-grid'),
                        physics: physics,
                        padding: padding,
                        itemCount: _books.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 14,
                          mainAxisExtent:
                              width * 1.45 +
                              scale.scale(14) * 2.8 +
                              scale.scale(12) * 1.5 +
                              16,
                        ),
                        itemBuilder: (_, i) => _tile(i, width),
                      );
                if (MediaQuery.disableAnimationsOf(context)) return scroll;
                return TweenAnimationBuilder<double>(
                  key: ValueKey(_list),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 210),
                  curve: Curves.easeOutCubic,
                  builder: (_, value, child) => Transform.translate(
                    offset: Offset(0, 6 * (1 - value)),
                    child: Opacity(opacity: .65 + .35 * value, child: child),
                  ),
                  child: scroll,
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _tile(int index, double width) {
    final book = _books[index];
    final display = book.toDisplay();
    final tag = MediaQuery.disableAnimationsOf(context)
        ? null
        : bookCoverHeroTag('similar-${_args.bookId}-$index', book.id);
    final theme = Theme.of(context);
    final meta = [
      if (display.tag?.isNotEmpty == true) display.tag!,
      if (display.meta?.isNotEmpty == true) display.meta!,
      if (display.tagExtra?.isNotEmpty == true) display.tagExtra!,
    ];
    final cover = maybeBookCoverHero(
      tag: tag,
      coverUrl: display.cover,
      title: book.title,
      author: book.author,
      child: SearchCover(book: display, width: width, cacheWidth: 512),
    );
    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          book.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: _list ? 16 : 14,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: LibraryPanorama.ink(context),
          ),
        ),
        if (book.author?.trim().isNotEmpty == true) ...[
          const SizedBox(height: 3),
          Text(
            book.author!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: _list ? 14 : 12,
              height: 1.4,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (_list && meta.isNotEmpty) ...[
          const SizedBox(height: 8),
          ResultMetaLine(parts: meta),
        ],
      ],
    );
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => Navigator.of(context).pushNamed(
          AppRoutes.bookDetail,
          arguments: BookDetailArgs(book: book, heroTag: tag),
        ),
        child: _list
            ? Row(
                children: [
                  cover,
                  const SizedBox(width: 16),
                  Expanded(child: info),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [cover, const SizedBox(height: 9), info],
              ),
      ),
    );
  }
}

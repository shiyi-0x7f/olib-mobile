import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/display_book.dart';
import '../../../services/weread/weread_models.dart' show RecommendBook;
import '../../../widgets/book_card.dart';
import '../../../widgets/book_cover_hero.dart';

/// 手动翻阅推荐书单，接近末尾时续页，来源耗尽后仍可双向循环。
class FeaturedBooks extends StatefulWidget {
  const FeaturedBooks({
    super.key,
    required this.books,
    required this.header,
    required this.onOpen,
    this.onLoadMore,
  }) : assert(books.length > 0);
  final List<DisplayBook> books;
  final Widget header;
  final void Function(DisplayBook book, {Object? tag}) onOpen;
  final VoidCallback? onLoadMore;

  @override
  State<FeaturedBooks> createState() => _FeaturedBooksState();
}

class _FeaturedBooksState extends State<FeaturedBooks> {
  // 虚拟页码和书单下标分开，追加书籍时不重建控制器。
  static const _origin = 1000000;
  final _pages = PageController(
    initialPage: _origin,
    viewportFraction: .49,
    keepPage: false,
  );
  int _page = _origin;
  int _offset = 0;
  int get count => widget.books.length;
  int _index(int page) => (page - _origin + _offset) % count;

  @override
  void didUpdateWidget(FeaturedBooks oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous =
        oldWidget.books[(_page - _origin + _offset) % oldWidget.books.length];
    if (count == 1) _page = _origin;
    final index = widget.books.indexWhere(
      (book) => book.id == previous.id && book.source == previous.source,
    );
    _offset = (index < 0 ? 0 : index) - (_page - _origin);
  }

  void _select(int page) {
    setState(() => _page = page);
    if (_index(page) >= count - 3) widget.onLoadMore?.call();
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Object? _tag(int page) {
    // 循环轮播可能同时构建同一本书的多个副本，仅当前页参与转场。
    if (page != _page || MediaQuery.disableAnimationsOf(context)) return null;
    final book = widget.books[_index(page)];
    return bookCoverHeroTag('featured-${book.source.name}', book.id);
  }

  void _tap(int page) {
    if (page == _page) {
      widget.onOpen(widget.books[_index(page)], tag: _tag(page));
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 270),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.books[_index(_page)];
    final cs = Theme.of(context).colorScheme;
    final t = AppLocalizations.of(context);
    final original = book.original;
    final reason = original is RecommendBook && t.locale.languageCode == 'zh'
        ? original.reason?.trim()
        : null;
    final preview = reason != null && reason.isNotEmpty
        ? reason
        : book.description
              ?.replaceAll(RegExp(r'<[^>]*>'), ' ')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
    final reduced = MediaQuery.disableAnimationsOf(context);
    final height = (MediaQuery.sizeOf(context).height * .27).clamp(
      158.0,
      264.0,
    );
    const shadow = BoxShadow(
      color: Color(0x35122145),
      blurRadius: 20,
      spreadRadius: -5,
      offset: Offset(0, 12),
    );
    Widget card(int p) {
      final item = widget.books[_index(p)];
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: height),
          child: AspectRatio(
            aspectRatio: .70,
            child: DecoratedBox(
              decoration: const BoxDecoration(boxShadow: [shadow]),
              child: BookCard(
                book: item,
                compact: true,
                heroTag: _tag(p),
                onTap: () => _tap(p),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        widget.header,
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: height * 1.84),
            child: SizedBox(
              height: height + 36,
              child: count == 1
                  ? card(_page)
                  : PageView.builder(
                      controller: _pages,
                      onPageChanged: _select,
                      itemBuilder: (_, index) => AnimatedBuilder(
                        animation: _pages,
                        child: card(index),
                        builder: (_, child) {
                          final current =
                              _pages.hasClients &&
                                  _pages.position.hasContentDimensions
                              ? _pages.page ?? _page.toDouble()
                              : _page.toDouble();
                          final distance = index - current;
                          // 仅两本时，静止状态不在左右各摆一次同一本书。
                          if (count == 2 &&
                              index ~/ 2 != current.round() ~/ 2) {
                            final opacity = ((1 - distance.abs()) * 4).clamp(
                              0.0,
                              1.0,
                            );
                            if (opacity < .001) {
                              return const SizedBox.shrink();
                            }
                            child = Opacity(opacity: opacity, child: child);
                          }
                          final delta = distance.clamp(-1.0, 1.0);
                          return Transform.rotate(
                            angle: reduced ? 0 : delta * .095,
                            child: Transform.scale(
                              scale: 1 - .18 * delta.abs(),
                              child: child,
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: GestureDetector(
            onTap: () => _tap(_page),
            child: Column(
              children: [
                Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (book.author?.trim().isNotEmpty == true) book.author!,
                    if (book.tag?.trim().isNotEmpty == true) book.tag!,
                    t.get(book.isWeread ? 'source_weread' : 'source_zlibrary'),
                  ].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
                if (preview != null && preview.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Text(
                    preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

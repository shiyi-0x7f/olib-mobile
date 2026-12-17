import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/display_book.dart';
import '../../../providers/books_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../widgets/app_toast.dart';
import '../../../widgets/library_panorama.dart';
import 'book_detail_cover.dart';

class BookHeroSection extends ConsumerStatefulWidget {
  final DisplayBook book;
  final bool isFavorited;

  /// 来源书卡的封面 Hero tag；null = 无共享元素过渡
  final Object? heroTag;

  const BookHeroSection({
    super.key,
    required this.book,
    required this.isFavorited,
    this.heroTag,
  });

  @override
  ConsumerState<BookHeroSection> createState() => _BookHeroSectionState();
}

class _BookHeroSectionState extends ConsumerState<BookHeroSection> {
  bool _saving = false;
  late String? _coverUrl = widget.book.cover;

  @override
  void didUpdateWidget(covariant BookHeroSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 详情接口偶尔省略封面，此时保留同一本书的列表图。
    if (widget.book.id != oldWidget.book.id ||
        widget.book.source != oldWidget.book.source ||
        (widget.book.cover?.trim().isNotEmpty ?? false)) {
      _coverUrl = widget.book.cover;
    }
  }

  Future<void> _toggleFavorite() async {
    if (_saving) return;
    setState(() => _saving = true);
    final wasFavorited = widget.isFavorited;
    final bookId = widget.book.id;
    try {
      final notifier = ref.read(savedBooksProvider.notifier);
      final success = wasFavorited
          ? await notifier.unsaveBook(bookId)
          : await notifier.saveBook(bookId);
      if (!mounted) return;
      if (success) ref.invalidate(isBookFavoritedProvider(bookId));
      final l10n = AppLocalizations.of(context);
      AppToast.show(
        l10n.get(
          !success
              ? 'favorite_failed'
              : wasFavorited
              ? 'favorite_removed'
              : 'like',
        ),
        kind: success ? ToastKind.success : ToastKind.error,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final screen = MediaQuery.sizeOf(context);
    final height = (screen.height * .237).clamp(150.0, 214.0);
    final inset = (screen.width * .16).clamp(24.0, 56.0);
    final top = MediaQuery.paddingOf(context).top;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final cover = BookDetailCover(
      book: widget.book,
      coverUrl: _coverUrl,
      heroTag: widget.heroTag,
    );
    const panorama = LibraryPanorama(focus: -.04);
    const gap = 20.0;
    final expanded = kToolbarHeight + height + gap;
    return SliverAppBar(
      expandedHeight: expanded,
      pinned: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      backgroundColor: LibraryPanorama.paper(context),
      foregroundColor: LibraryPanorama.ink(context),
      leading: IconButton(
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        icon: const Icon(Icons.arrow_back_ios_new, size: 18),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      actions: [
        if (widget.book.isZLibrary)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              tooltip: l10n.get(
                widget.isFavorited ? 'remove_favorite' : 'like',
              ),
              onPressed: _saving ? null : _toggleFavorite,
              icon: _saving
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: cs.primary,
                      ),
                    )
                  : Icon(
                      widget.isFavorited
                          ? Icons.favorite
                          : Icons.favorite_border,
                      color: widget.isFavorited ? cs.primary : cs.onSurface,
                      size: 22,
                    ),
            ),
          ),
      ],
      flexibleSpace: LayoutBuilder(
        builder: (context, constraints) {
          final scroll =
              ((expanded + top - constraints.maxHeight) / (height + gap)).clamp(
                0.0,
                1.0,
              );
          final t = reducedMotion ? (scroll < .5 ? 0.0 : 1.0) : scroll;
          final titleOpacity = const Interval(
            .72,
            1,
            curve: Curves.easeInOut,
          ).transform(t);
          final coverHeight = height + (33 - height) * t;
          final coverTop =
              top + kToolbarHeight - (kToolbarHeight + 33) * .5 * t;
          final style = TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: LibraryPanorama.ink(context),
          );
          return ClipRect(
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: expanded + top,
                  child: Opacity(opacity: 1 - t, child: panorama),
                ),
                if (t < .5)
                  Positioned(
                    top: top,
                    left: 56,
                    right: 56,
                    height: kToolbarHeight,
                    child: Center(
                      child: Opacity(
                        opacity: 1 - t * 2,
                        child: Text(
                          l10n.get(
                            widget.book.isWeread
                                ? 'source_weread'
                                : 'source_zlibrary',
                          ),
                          style: style,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  key: const ValueKey('detail-cover-row'),
                  top: coverTop,
                  height: coverHeight,
                  left: inset,
                  right: inset,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: coverHeight * .694,
                        height: coverHeight,
                        child: cover,
                      ),
                      if (titleOpacity > 0)
                        Flexible(
                          child: ClipRect(
                            child: Align(
                              widthFactor: titleOpacity,
                              alignment: Alignment.centerLeft,
                              child: Opacity(
                                opacity: titleOpacity,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 9),
                                  child: Text(
                                    widget.book.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: style,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/display_book.dart';
import '../../../search/edition_grouping.dart';
import '../../../search/search_source.dart';
import '../../../widgets/book_cover_hero.dart';
import 'edition_picker.dart';
import 'result_common.dart';

class EditionRow extends ConsumerWidget {
  const EditionRow({
    super.key,
    required this.group,
    required this.book,
    required this.source,
    required this.filters,
    required this.onSelected,
    required this.heroTag,
    this.featured = false,
    this.grid = false,
  });

  final EditionGroup group;
  final DisplayBook book;
  final SearchSource source;
  final SearchFilterValues filters;
  final ValueChanged<DisplayBook> onSelected;
  final Object? heroTag;
  final bool featured;
  final bool grid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final byline = [
      book.author,
      if (featured) book.publisher,
      if (grid) book.tagExtra,
      if (grid && book.score?.isNotEmpty == true) '★ ${book.score}',
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    final picker = group.hasVariants
        ? EditionPicker(
            group: group,
            book: book,
            source: source,
            onSelected: onSelected,
          )
        : null;
    final meta = source.describe(book, t);
    final parts =
        grid && book.tagExtra != null && meta.lastOrNull == book.tagExtra
        ? meta.sublist(0, meta.length - 1)
        : meta;
    void open() => source.open(context, ref, book, filters, heroTag: heroTag);
    Widget cover(double width) => maybeBookCoverHero(
      tag: heroTag,
      coverUrl: book.cover,
      title: book.title,
      author: book.author,
      child: SearchCover(book: book, width: width, cacheWidth: 512),
    );
    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (featured) ...[
          Text(
            t.get('search_best_match'),
            style: theme.textTheme.labelMedium?.copyWith(
              color: cs.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
        ],
        Text(
          book.title,
          maxLines: featured ? 3 : 2,
          overflow: TextOverflow.ellipsis,
          style:
              (featured
                      ? theme.textTheme.titleLarge
                      : theme.textTheme.titleSmall)
                  ?.copyWith(fontWeight: FontWeight.w700, height: 1.3),
        ),
        if (byline.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            byline,
            maxLines: featured ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
        if (parts.isNotEmpty) ...[
          const SizedBox(height: 6),
          ResultMetaLine(parts: parts, maxLines: grid ? 2 : 3),
        ],
        if (picker != null) picker,
      ],
    );

    if (grid) {
      return InkWell(
        onTap: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 1 / 1.45,
              child: LayoutBuilder(builder: (_, box) => cover(box.maxWidth)),
            ),
            const SizedBox(height: 10),
            info,
          ],
        ),
      );
    }
    final action = featured
        ? source.buildPrimaryAction(context, ref, book)
        : source.buildRowAction(context, ref, book);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: open,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              featured ? 8 : 14,
              14,
              picker == null ? 14 : 4,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                cover(featured ? 94 : 60),
                const SizedBox(width: 16),
                Expanded(child: info),
                if (!featured && action != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, top: 10),
                    child: action,
                  ),
              ],
            ),
          ),
        ),
        if (featured) ...[
          if (action != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
              child: action,
            ),
          Divider(
            indent: 18,
            endIndent: 18,
            height: 1,
            color: cs.outlineVariant.withValues(alpha: .55),
          ),
        ],
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/display_book.dart';
import '../../../search/edition_grouping.dart';
import '../../../search/search_source.dart';
import '../../../widgets/library_panorama.dart';
import '../../../widgets/library_sheet_header.dart';
import 'result_common.dart';

/// 列表、最佳匹配和网格共用同一份版本顺序。
class EditionPicker extends StatelessWidget {
  const EditionPicker({
    super.key,
    required this.group,
    required this.book,
    required this.source,
    required this.onSelected,
  });

  final EditionGroup group;
  final DisplayBook book;
  final SearchSource source;
  final ValueChanged<DisplayBook> onSelected;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final count = t
        .get('search_editions')
        .replaceAll('{count}', '${group.editions.length}');
    return TextButton.icon(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
      onPressed: () async {
        final selected = await showModalBottomSheet<DisplayBook>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          backgroundColor: LibraryPanorama.paper(context),
          clipBehavior: Clip.antiAlias,
          builder: (context) => SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .8,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LibrarySheetHeader(title: book.title),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Text(
                      [
                        count,
                        if (book.author?.isNotEmpty == true) book.author!,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount: group.editions.length,
                      itemBuilder: (context, i) {
                        final edition = group.editions[i];
                        return Consumer(
                          builder: (context, ref, _) =>
                              _tile(context, ref, t, edition),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        if (context.mounted && selected != null) onSelected(selected);
      },
      iconAlignment: IconAlignment.end,
      icon: const Icon(Icons.expand_more_rounded, size: 18),
      label: Text(count, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }

  Widget _tile(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations t,
    DisplayBook edition,
  ) {
    final current = book.id == edition.id;
    final cs = Theme.of(context).colorScheme;
    final action = source.buildRowAction(context, ref, edition);
    return Semantics(
      selected: current,
      child: Material(
        color: current ? cs.primary.withValues(alpha: .07) : Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.pop(context, edition),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 14, 12),
            child: Row(
              children: [
                Icon(
                  current ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: current ? cs.primary : cs.outline,
                  size: 21,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ResultMetaLine(
                        parts: source.describe(edition, t),
                        maxLines: 4,
                      ),
                      if (edition.publisher?.isNotEmpty == true) ...[
                        const SizedBox(height: 4),
                        Text(
                          edition.publisher!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ],
                  ),
                ),
                if (action != null) ...[const SizedBox(width: 8), action],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

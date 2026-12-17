import 'package:flutter/material.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';

import '../../l10n/app_localizations.dart';
import '../../models/display_book.dart';
import '../../models/unified_shelf_item.dart';
import '../../providers/download_provider.dart';
import '../../widgets/library_panorama.dart';
import '../favorites/widgets/cabinet_cover.dart';
import 'local_book_import.dart';

class DownloadBookTile extends StatelessWidget {
  const DownloadBookTile({
    super.key,
    required this.book,
    required this.task,
    required this.grid,
    required this.cloud,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onDownload,
  });
  final Book book;
  final DownloadTask? task;
  final bool grid, cloud, selecting, selected;
  final VoidCallback onTap, onLongPress, onDownload;

  bool get present => task?.status == DownloadStatus.completed;

  Widget _action(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final active = task?.active == true;
    if (selecting && !(cloud && (present || active))) {
      return Icon(
        selected ? Icons.check_circle_rounded : Icons.circle_outlined,
        color: cs.primary,
      );
    }
    if (!cloud) return const Icon(Icons.more_horiz_rounded, size: 18);
    if (present) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_rounded,
            size: 16,
            semanticLabel: grid ? l.get('local_exists') : null,
          ),
          if (!grid && MediaQuery.sizeOf(context).width >= 370)
            Text(
              ' ${l.get('local_exists')}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
        ],
      );
    }
    if (active) {
      return TextButton(
        onPressed: onDownload,
        child: Text('${(task!.progress * 100).round()}%'),
      );
    }
    if (task?.status == DownloadStatus.error ||
        task?.status == DownloadStatus.cancelled) {
      return TextButton(onPressed: onDownload, child: Text(l.get('retry')));
    }
    return IconButton.filledTonal(
      tooltip: l.get('download'),
      onPressed: onDownload,
      icon: const Icon(Icons.file_download_outlined, size: 20),
      style: IconButton.styleFrom(
        backgroundColor: cs.primary.withValues(alpha: .11),
        foregroundColor: cs.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = task?.fileSize ?? book.filesize;
    final metadata = [
      if (book.extension?.isNotEmpty == true) book.extension!.toUpperCase(),
      if (size != null && size > 0)
        bookSize(size)
      else if (book.filesizeString != null)
        book.filesizeString!,
    ].join(' · ');
    final cover = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x24142753),
            offset: Offset(0, 4),
            blurRadius: 8,
          ),
        ],
      ),
      child: CabinetCover(
        item: UnifiedShelfItem(
          source: cloud ? ShelfSource.library : ShelfSource.local,
          rawBookId: '${book.id}',
          displayBook: book.toDisplay(),
        ),
      ),
    );
    final title = Text(
      book.title,
      maxLines: grid ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: grid ? 14 : 16,
        fontWeight: FontWeight.w700,
        color: LibraryPanorama.ink(context),
      ),
    );
    final meta = Text(
      metadata,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final badge = selecting || cloud;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(8),
      child: grid
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1 / 1.45,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      cover,
                      if (badge)
                        Positioned(
                          top: 5,
                          right: 5,
                          child: Material(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(22),
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: _action(context),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    Expanded(child: title),
                    if (!badge) _action(context),
                  ],
                ),
                const SizedBox(height: 3),
                meta,
              ],
            )
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 13),
              child: Row(
                children: [
                  SizedBox(height: 87, width: 60, child: cover),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        title,
                        if (book.author?.isNotEmpty == true)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              book.author!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        const SizedBox(height: 6),
                        meta,
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * .25,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _action(context),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

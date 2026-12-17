import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/download_provider.dart';
import '../../providers/shelf_provider.dart';
import '../../utils/download_speed.dart';
import '../../widgets/book_download/book_download_flow.dart';
import '../../widgets/report_problem_button.dart';
import '../favorites/widgets/cabinet_cover.dart';
import 'download_actions.dart';

List<DownloadTask> queuedTasks(List<DownloadTask> tasks) {
  int rank(DownloadTask t) => switch (t.status) {
    DownloadStatus.downloading => 0,
    DownloadStatus.pending => 1,
    DownloadStatus.error => 2,
    _ => 3,
  };
  return tasks.where((t) => t.status != DownloadStatus.completed).toList()
    ..sort((a, b) => rank(a).compareTo(rank(b)));
}

Future<void> showDownloadQueue(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final tasks = queuedTasks(ref.watch(downloadProvider));
          final l = AppLocalizations.of(context);
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              children: [
                Text(
                  l.get('local_tasks'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                if (tasks.isEmpty) Text(l.get('no_active_downloads')),
                for (final task in tasks) DownloadQueueRow(task: task),
              ],
            ),
          );
        },
      ),
    );

class DownloadQueueRow extends ConsumerWidget {
  const DownloadQueueRow({super.key, required this.task, this.extra});
  final DownloadTask task;
  final int? extra;

  String _status(AppLocalizations l) {
    if (task.active) {
      return [
        l
            .get(
              task.status == DownloadStatus.pending
                  ? 'download_preparing'
                  : 'downloading',
            )
            .replaceAll('...', ''),
        if (task.speed > 0) formatSpeed(task.speed),
        if ((extra ?? 0) > 0) l.get('local_extra').replaceAll('%d', '$extra'),
      ].join(' · ');
    }
    if (task.missingFile) {
      return l.get(
        task.book.id < 0 ? 'local_missing' : 'download_file_missing',
      );
    }
    if (task.quotaExceeded) return l.get('download_quota_exceeded');
    if (task.needsFreshLink) return l.get('download_fresh_link_required');
    if (task.sessionUnavailable) return l.get('download_session_unavailable');
    if (task.networkError) return l.get('download_network_error');
    return l.get(
      task.status == DownloadStatus.cancelled
          ? 'download_cancelled'
          : 'download_failed',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l = AppLocalizations.of(context);
    final compact = extra != null;
    final progress = task.progress.clamp(0.0, 1.0);
    final known = task.totalBytes != null || progress > 0;
    return Material(
      borderRadius: BorderRadius.circular(17),
      color: compact ? cs.surface : Colors.transparent,
      child: InkWell(
        onTap: compact ? () => showDownloadQueue(context) : null,
        borderRadius: BorderRadius.circular(17),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 0,
            vertical: 12,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 34,
                    height: 50,
                    child: CabinetCover(item: localShelfItem(task)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                task.book.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (task.active && known)
                              Text(
                                '${(progress * 100).round()}%',
                                style: TextStyle(
                                  color: cs.primary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                        if (task.active)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: LinearProgressIndicator(
                              value: known ? progress : null,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        Text(
                          _status(l),
                          maxLines: compact ? 1 : 4,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: task.status == DownloadStatus.error
                                ? cs.error
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (compact)
                    const Padding(
                      padding: EdgeInsets.only(left: 10),
                      child: Icon(Icons.chevron_right_rounded, size: 19),
                    )
                  else if (task.active)
                    IconButton(
                      tooltip: l.cancel,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => ref
                          .read(downloadProvider.notifier)
                          .cancelDownload(task.id),
                    ),
                ],
              ),
              if (!compact && !task.active)
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (task.status == DownloadStatus.error &&
                          !task.quotaExceeded &&
                          !task.missingFile &&
                          !task.sessionUnavailable)
                        ReportProblemButton(
                          area: 'download',
                          dense: true,
                          errorDetail:
                              '[book ${task.book.id}] ${task.error ?? ''}',
                        ),
                      if (task.canRetry)
                        TextButton(
                          onPressed: () => BookDownloadFlow.run(
                            context,
                            ref,
                            task.book,
                            task: task,
                          ),
                          child: Text(l.get('retry')),
                        ),
                      TextButton(
                        onPressed: () => deleteDownloads(context, ref, [task]),
                        child: Text(l.get('download_remove_record')),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../widgets/library_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/app_localizations.dart';
import '../../models/unified_shelf_item.dart';
import '../../providers/download_provider.dart';
import '../../providers/shelf_categories_provider.dart';
import '../../providers/shelf_provider.dart';
import '../../services/weread/weread_mobile_client.dart';
import '../../widgets/app_toast.dart';
import '../favorites/widgets/cabinet_cover.dart';
import '../lan/lan_connect.dart';
import '../weread/weread_mobile_hub_screen.dart';
import 'local_book_import.dart';

Future<bool> deleteDownloads(
  BuildContext context,
  WidgetRef ref,
  List<DownloadTask> tasks,
) async {
  final l = AppLocalizations.of(context);
  final record = tasks.every((t) => t.status != DownloadStatus.completed);
  final confirmed = await askLibrary(
    context,
    title: l.get(record ? 'download_remove_record' : 'download_delete_file'),
    subject: tasks.length == 1
        ? tasks.first.book.title
        : (record
              ? l.get('shelf_count').replaceAll('{count}', '${tasks.length}')
              : null),
    message: l
        .get(record ? 'download_remove_record_hint' : 'local_delete_hint')
        .replaceAll('%d', '${tasks.length}'),
    secondary: l.cancel,
    primary: l.get('delete'),
    destructive: true,
  );
  if (confirmed != true || !context.mounted) return false;
  final notifier = ref.read(downloadProvider.notifier);
  final categories = ref.read(
    shelfCategoriesProvider(ShelfSource.local).notifier,
  );
  final deleted = <DownloadTask>[];
  for (final task in tasks) {
    try {
      await notifier.removeTask(task.id);
      deleted.add(task);
    } catch (error) {
      debugPrint('Delete download failed: ${error.runtimeType}');
    }
  }
  if (deleted.any((t) => t.onLocalShelf)) {
    try {
      await categories.assign(deleted.map(localShelfItem), null);
    } catch (error) {
      AppToast.error(l.get('shelf_category_save_failed'));
    }
  }
  if (deleted.length != tasks.length) {
    AppToast.error(l.get('download_delete_failed'));
  }
  return deleted.isNotEmpty;
}

class DownloadActions {
  const DownloadActions(this.task);
  final DownloadTask task;

  Future<void> show(
    BuildContext context,
    WidgetRef ref, {
    bool transfer = false,
  }) async {
    final l = AppLocalizations.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                leading: SizedBox(
                  width: 38,
                  height: 55,
                  child: CabinetCover(item: localShelfItem(task)),
                ),
                title: Text(
                  task.book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                subtitle: Text(
                  [
                    if (task.book.author?.isNotEmpty == true) task.book.author!,
                    if (task.book.extension != null)
                      task.book.extension!.toUpperCase(),
                    if (task.fileSize != null) bookSize(task.fileSize!),
                  ].join(' · '),
                ),
              ),
              const Divider(),
              for (final item
                  in transfer
                      ? [
                          ('share', Icons.ios_share_rounded, 'share'),
                          if (WereadMobileClient.canImport(
                            task.filePath,
                            task.fileSize,
                          ))
                            (
                              'import_weread',
                              Icons.wechat_rounded,
                              'weread_import_title',
                            ),
                          (
                            'send_to_pc',
                            Icons.computer_outlined,
                            'lan_send_to_computer',
                          ),
                        ]
                      : [
                          (
                            'shelf',
                            Icons.bookmarks_outlined,
                            task.onLocalShelf ? 'local_move' : 'local_add',
                          ),
                          (
                            'transfer',
                            Icons.ios_share_rounded,
                            'local_transfer',
                          ),
                          (
                            'delete',
                            Icons.delete_outline_rounded,
                            'download_delete_file',
                          ),
                        ])
                ListTile(
                  leading: Icon(item.$2),
                  title: Text(l.get(item.$3)),
                  textColor: item.$1 == 'delete'
                      ? Theme.of(ctx).colorScheme.error
                      : null,
                  onTap: () => Navigator.pop(ctx, item.$1),
                ),
              if (!transfer)
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, 'open'),
                  child: Text(l.get('open_file')),
                ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'open':
        await open(context, ref);
      case 'shelf':
        await addDownloadsToShelf(context, [task]);
      case 'transfer':
        await show(context, ref, transfer: true);
      case 'delete':
        await deleteDownloads(context, ref, [task]);
      default:
        await _onMenu(context, ref, action);
    }
  }

  Future<bool> _fileExists(BuildContext context, WidgetRef ref) async {
    final path = task.filePath;
    if (path != null && await File(path).exists()) return true;
    if (!context.mounted) return false;
    ref.read(downloadProvider.notifier).markMissingFile(task.id);
    if (context.mounted) {
      AppToast.error(
        AppLocalizations.of(
          context,
        ).get(task.book.id < 0 ? 'local_missing' : 'download_file_missing'),
      );
    }
    return false;
  }

  Future<void> open(BuildContext context, WidgetRef ref) async {
    if (!await _fileExists(context, ref)) return;
    try {
      final result = await OpenFilex.open(task.filePath!);
      if (result.type != ResultType.done) AppToast.error(result.message);
    } catch (error) {
      AppToast.error(error.toString());
    }
  }

  Future<void> _onMenu(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    switch (action) {
      case 'share':
        if (!await _fileExists(context, ref)) return;
        try {
          await SharePlus.instance.share(
            ShareParams(files: [XFile(task.filePath!)], text: task.book.title),
          );
        } catch (error) {
          AppToast.error(error.toString());
        }
        return;
      case 'import_weread':
        if (!await _fileExists(context, ref) || !context.mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                WereadMobileHubScreen(initialFilePath: task.filePath),
          ),
        );
        return;
      case 'send_to_pc':
        await _sendToComputer(context, ref);
        return;
    }
  }

  Future<void> _sendToComputer(BuildContext context, WidgetRef ref) async {
    if (!await _fileExists(context, ref) || !context.mounted) return;
    final client = await connectToDesktop(context);
    if (client == null || !context.mounted) return;

    final l = AppLocalizations.of(context);
    final progress = ValueNotifier<double>(0);
    final cancelToken = CancelToken();
    var dialogOpen = true;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.get('lan_sending')),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, value, __) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: value > 0 ? value : null),
              const SizedBox(height: 8),
              Text('${(value * 100).round()}%'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              cancelToken.cancel('user cancelled');
              dialogOpen = false;
              Navigator.pop(dialogContext);
            },
            child: Text(l.get('cancel')),
          ),
        ],
      ),
    ).then((_) => dialogOpen = false);

    final path = task.filePath!;
    final fileName = path.replaceAll('\\', '/').split('/').last;
    try {
      await client.uploadFile(
        path,
        fileName: fileName,
        cancelToken: cancelToken,
        onProgress: (sent, total) {
          if (total > 0) progress.value = sent / total;
        },
      );
      if (!context.mounted) return;
      if (dialogOpen) Navigator.pop(context);
      AppToast.success(l.get('lan_upload_success'));
    } catch (error) {
      if (!context.mounted) return;
      if (dialogOpen) Navigator.pop(context);
      if (error is DioException && CancelToken.isCancel(error)) return;
      AppToast.error(lanErrorMessage(l, error));
    } finally {
      progress.dispose();
    }
  }
}

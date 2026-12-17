import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../models/unified_shelf_item.dart';
import '../../providers/download_provider.dart';
import '../../providers/shelf_categories_provider.dart';
import '../../providers/shelf_provider.dart';
import '../../widgets/app_toast.dart';

String bookSize(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '$bytes B';
}

Future<bool> importLocalBooks(BuildContext context, WidgetRef ref) async {
  final l = AppLocalizations.of(context);
  try {
    // Native type filters can hide CHM, AZW3 and other unregistered extensions.
    final filterByName = Platform.isAndroid || Platform.isIOS;
    final result = await FilePicker.pickFiles(
      type: filterByName ? FileType.any : FileType.custom,
      allowedExtensions: filterByName ? null : DownloadNotifier.localFormats,
    );
    if (result == null || !context.mounted) return false;
    await ref.read(downloadProvider.notifier).ready;
    if (!context.mounted) return false;
    final names = {
      for (final task in ref.read(downloadProvider))
        if (task.status == DownloadStatus.completed)
          '${task.book.title}.${task.book.extension}'.toLowerCase(),
    };
    final files = <PlatformFile>[];
    for (final file in result.files) {
      final title = DownloadNotifier.localTitle(file.name);
      if (title != null &&
          file.path != null &&
          file.size > 0 &&
          names.add('$title.${file.name.split('.').last}'.toLowerCase())) {
        files.add(file);
      }
    }
    final skipped = result.files.length - files.length;
    if (files.isEmpty) {
      AppToast.error(l.get('local_skip').replaceAll('%d', '$skipped'));
      return false;
    }
    return await _review(context, files: files, skipped: skipped);
  } catch (error) {
    debugPrint('Book picker failed: ${error.runtimeType}');
    AppToast.error(l.get('local_import_failed'));
    return false;
  }
}

Future<bool> addDownloadsToShelf(
  BuildContext context,
  List<DownloadTask> tasks,
) => _review(context, tasks: tasks);

Future<bool> _review(
  BuildContext context, {
  List<PlatformFile> files = const [],
  List<DownloadTask> tasks = const [],
  int skipped = 0,
}) async {
  return await showModalBottomSheet<bool>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) =>
            _ShelfReview(files: files, tasks: tasks, skipped: skipped),
      ) ??
      false;
}

class _ShelfReview extends ConsumerStatefulWidget {
  const _ShelfReview({
    required this.files,
    required this.tasks,
    required this.skipped,
  });
  final List<PlatformFile> files;
  final List<DownloadTask> tasks;
  final int skipped;

  @override
  ConsumerState<_ShelfReview> createState() => _ShelfReviewState();
}

class _ShelfReviewState extends ConsumerState<_ShelfReview> {
  String? category;
  bool keepCategories = false;
  int? processed;
  bool get importing => widget.files.isNotEmpty;
  bool get moving => !importing && widget.tasks.every((t) => t.onLocalShelf);
  late final files = List.of(widget.files);

  @override
  void initState() {
    super.initState();
    if (!importing) {
      final assignments = ref.read(shelfCategoriesProvider(ShelfSource.local));
      final current = widget.tasks
          .map(localShelfItem)
          .map(assignments.categoryFor)
          .toSet();
      keepCategories = current.length > 1;
      if (!keepCategories) category = current.first;
    }
  }

  Future<void> save() async {
    final l = AppLocalizations.of(context);
    final downloads = ref.read(downloadProvider.notifier);
    final categories = ref.read(
      shelfCategoriesProvider(ShelfSource.local).notifier,
    );
    setState(() => processed = 0);
    final added = List.of(widget.tasks);
    try {
      if (importing) {
        for (final file in files) {
          try {
            final task = await downloads.importLocalFile(
              File(file.path!),
              file.name,
            );
            if (task != null) added.add(task);
          } catch (error) {
            debugPrint('Book copy failed: ${error.runtimeType}');
          }
          if (mounted) setState(() => processed = processed! + 1);
        }
      } else if (!moving) {
        await downloads.setLocalShelf(added.map((t) => t.id).toSet(), true);
      }
      if (added.isEmpty) {
        AppToast.error(l.get('local_import_failed'));
        return;
      }
      try {
        if (!keepCategories) {
          await categories.assign(added.map(localShelfItem), category);
        }
        if (importing && added.length < files.length) {
          AppToast.error(
            l
                .get('local_import_result')
                .replaceAll('%i', '${added.length}')
                .replaceAll('%f', '${files.length - added.length}'),
          );
        } else {
          AppToast.success(
            moving
                ? l.get('shelf_category_saved')
                : '${l.get('shelf_source_local')} · ${l.get('shelf_count').replaceAll('{count}', '${added.length}')}',
          );
        }
      } catch (error) {
        AppToast.error(l.get('shelf_category_save_failed'));
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      debugPrint('Shelf update failed: ${error.runtimeType}');
      AppToast.error(l.get('local_import_failed'));
    } finally {
      if (mounted) setState(() => processed = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final categories = ref
        .watch(shelfCategoriesProvider(ShelfSource.local))
        .categories;
    final busy = processed != null;
    final count = importing ? files.length : widget.tasks.length;
    return PopScope(
      canPop: !busy,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l.get(
                  importing
                      ? 'local_preview'
                      : moving
                      ? 'local_move'
                      : 'local_add',
                ),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: count,
                  itemBuilder: (_, i) {
                    final task = importing ? null : widget.tasks[i];
                    final size =
                        task?.fileSize ?? (importing ? files[i].size : 0);
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.menu_book_outlined),
                      title: Text(
                        task?.book.title ??
                            DownloadNotifier.localTitle(files[i].name)!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          if (importing)
                            files[i].name.split('.').last.toUpperCase()
                          else if (task?.book.extension != null)
                            task!.book.extension!.toUpperCase(),
                          if (size > 0) bookSize(size),
                        ].join(' · '),
                      ),
                      trailing: importing
                          ? IconButton(
                              tooltip: l.get('delete'),
                              icon: const Icon(Icons.close_rounded),
                              onPressed: busy
                                  ? null
                                  : () {
                                      setState(() => files.removeAt(i));
                                      if (files.isEmpty) {
                                        Navigator.pop(context, false);
                                      }
                                    },
                            )
                          : null,
                    );
                  },
                ),
              ),
              if (widget.skipped > 0)
                Text(l.get('local_skip').replaceAll('%d', '${widget.skipped}')),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final option in [
                      (null, l.get('shelf_uncategorized')),
                      for (final c in categories) (c.id, c.name),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(option.$2),
                          selected: !keepCategories && category == option.$1,
                          onSelected: busy
                              ? null
                              : (_) => setState(() {
                                  keepCategories = false;
                                  category = option.$1;
                                }),
                        ),
                      ),
                  ],
                ),
              ),
              if (importing)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    l.get('local_copy_hint'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: 16),
              if (busy)
                LinearProgressIndicator(
                  value: importing ? processed! / count : null,
                )
              else
                FilledButton(
                  onPressed: moving && keepCategories ? null : save,
                  child: Text(
                    importing
                        ? l.get('local_shelve').replaceAll('%d', '$count')
                        : moving
                        ? l.save
                        : l.get('local_add'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

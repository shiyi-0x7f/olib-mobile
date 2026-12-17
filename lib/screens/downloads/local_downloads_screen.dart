import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/app_localizations.dart';
import '../../models/unified_shelf_item.dart';
import '../../providers/auth_provider.dart';
import '../../providers/books_provider.dart';
import '../../providers/download_provider.dart';
import '../../routes/app_routes.dart';
import '../../utils/file_utils.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/book_download/book_download_flow.dart';
import '../../widgets/library_panorama.dart';
import '../favorites/favorites_screen.dart';
import 'download_actions.dart';
import 'download_book_tile.dart';
import 'download_queue.dart';
import 'local_book_import.dart';

enum _Order { recent, title, big, small }

class LocalDownloadsScreen extends ConsumerStatefulWidget {
  const LocalDownloadsScreen({
    super.key,
    this.initialCloud = false,
    this.selectForShelf = false,
  });
  final bool initialCloud;
  final bool selectForShelf;

  @override
  ConsumerState<LocalDownloadsScreen> createState() =>
      _LocalDownloadsScreenState();
}

class _LocalDownloadsScreenState extends ConsumerState<LocalDownloadsScreen> {
  late bool cloud = widget.initialCloud;
  late bool selecting = widget.selectForShelf;
  final selected = <int>{};
  final scroll = ScrollController();
  final query = TextEditingController();
  final grid = {false: true, true: false};
  bool searching = false;
  bool onlyMissing = false;
  bool busy = false;
  String format = '';
  _Order order = _Order.recent;

  AppLocalizations get l => AppLocalizations.of(context);

  @override
  void dispose() {
    query.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void _reset(bool toCloud, {bool choose = false}) {
    _top();
    setState(() {
      cloud = toCloud;
      format = '';
      onlyMissing = false;
      query.clear();
      searching = false;
      selected.clear();
      selecting = choose;
      order = _Order.recent;
    });
  }

  void _finish() {
    setState(() {
      if (selecting) {
        selecting = false;
        selected.clear();
      } else {
        searching = false;
        query.clear();
      }
    });
  }

  Future<void> _manage(List<DownloadTask> tasks) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l.get('local_manage'),
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              for (final item in [
                ('local_import', Icons.add_rounded, l.get('local_format_hint')),
                ('local_from_downloads', Icons.download_done_rounded, null),
                if (Platform.isAndroid)
                  ('local_restore', Icons.restore_rounded, 'Download/Olib'),
                if (Platform.isIOS &&
                    tasks.any((t) => t.status == DownloadStatus.completed))
                  ('local_export', Icons.ios_share_rounded, null),
                (
                  'shelf_source_local',
                  Icons.bookmarks_outlined,
                  l
                      .get('shelf_count')
                      .replaceAll(
                        '{count}',
                        '${tasks.where((t) => t.onLocalShelf && t.status == DownloadStatus.completed).length}',
                      ),
                ),
                if (tasks.any((t) => t.status != DownloadStatus.completed))
                  ('local_tasks', Icons.downloading_rounded, null),
                ('open_folder', Icons.folder_open_outlined, null),
              ])
                ListTile(
                  leading: Icon(item.$2),
                  title: Text(l.get(item.$1)),
                  subtitle: item.$3 == null ? null : Text(item.$3!),
                  onTap: () => Navigator.pop(ctx, item.$1),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    switch (result) {
      case 'local_import':
        if (await importLocalBooks(context, ref) && mounted) _reset(false);
      case 'local_from_downloads':
        _reset(
          false,
          choose: tasks.any((t) => t.status == DownloadStatus.completed),
        );
      case 'local_tasks':
        await showDownloadQueue(context);
      case 'local_restore':
        try {
          await ref.read(downloadProvider.notifier).restoreDownloads();
          if (!mounted) return;
          _reset(false);
          final count = ref
              .read(downloadProvider)
              .where((task) => task.status == DownloadStatus.completed)
              .length;
          AppToast.show(l.get('local_available').replaceAll('%d', '$count'));
        } catch (error) {
          debugPrint('Download restore failed: ${error.runtimeType}');
          if (mounted) AppToast.error(l.get('local_restore_failed'));
        }
      case 'local_export':
        await _exportDownloads();
      case 'shelf_source_local':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                const FavoritesScreen(initialSource: ShelfSource.local),
          ),
        );
      case 'open_folder':
        final error = l.get('open_folder_failed');
        try {
          if (!await openDownloadFolder()) AppToast.error(error);
        } catch (exception) {
          AppToast.error(error);
        }
    }
  }

  Future<void> _exportDownloads() async {
    try {
      await ref.read(downloadProvider.notifier).verifyLocalFiles();
      if (!mounted) return;
      final files = [
        for (final task in ref.read(downloadProvider))
          if (task.status == DownloadStatus.completed && task.filePath != null)
            XFile(task.filePath!),
      ];
      if (files.isEmpty) {
        AppToast.show(l.get('no_completed_downloads'));
        return;
      }
      final box = context.findRenderObject() as RenderBox;
      await SharePlus.instance.share(
        ShareParams(
          files: files,
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (error) {
      debugPrint('Export downloads failed: ${error.runtimeType}');
      if (mounted) AppToast.error(l.get('local_export_failed'));
    }
  }

  Future<void> _filter(Set<String> formats) async {
    final result = await showModalBottomSheet<({String format, bool missing})>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cloud) ...[
                for (final missing in [false, true])
                  ListTile(
                    title: Text(
                      l.get(missing ? 'local_missing_only' : 'local_all'),
                    ),
                    trailing: missing == onlyMissing
                        ? const Icon(Icons.check_rounded)
                        : null,
                    onTap: () =>
                        Navigator.pop(ctx, (format: format, missing: missing)),
                  ),
                const Divider(),
              ],
              for (final ext in ['', ...formats])
                ListTile(
                  title: Text(ext.isEmpty ? l.get('local_formats') : ext),
                  trailing: format == ext
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () =>
                      Navigator.pop(ctx, (format: ext, missing: onlyMissing)),
                ),
            ],
          ),
        ),
      ),
    );
    if (result != null && mounted) {
      _top();
      setState(() {
        onlyMissing = result.missing;
        format = result.format;
        selected.clear();
      });
    }
  }

  Widget _tools(Set<String> formats, bool canSelect) {
    final label = format.isEmpty
        ? l.get(
            cloud
                ? (onlyMissing ? 'local_missing_only' : 'local_all')
                : 'local_formats',
          )
        : onlyMissing
        ? '$format · ${l.get('local_missing_only')}'
        : format;
    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 10),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _filter(formats),
              child: SizedBox(
                height: 54,
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: LibraryPanorama.ink(context),
                        ),
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 19),
                  ],
                ),
              ),
            ),
          ),
          PopupMenuButton<_Order>(
            tooltip: l.get('shelf_sort'),
            icon: const Icon(Icons.sort_rounded, size: 21),
            initialValue: order,
            onSelected: (value) {
              _top();
              setState(() => order = value);
            },
            itemBuilder: (_) => [
              for (final item in [
                (_Order.recent, cloud ? 'local_order' : 'local_recent'),
                (_Order.title, 'shelf_sort_title'),
                (_Order.big, 'local_big'),
                (_Order.small, 'local_small'),
              ])
                CheckedPopupMenuItem(
                  value: item.$1,
                  checked: item.$1 == order,
                  child: Text(l.get(item.$2)),
                ),
            ],
          ),
          IconButton(
            tooltip: l.get(grid[cloud]! ? 'local_list' : 'local_grid'),
            icon: Icon(
              grid[cloud]!
                  ? Icons.format_list_bulleted_rounded
                  : Icons.grid_view_rounded,
              size: 20,
            ),
            onPressed: () {
              _top();
              setState(() => grid[cloud] = !grid[cloud]!);
            },
          ),
          if (!selecting) ...[
            const SizedBox(height: 16, child: VerticalDivider(width: 8)),
            TextButton(
              onPressed: canSelect
                  ? () {
                      _top();
                      setState(() => selecting = true);
                    }
                  : null,
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              child: Text(l.get('local_choose')),
            ),
          ],
        ],
      ),
    );
  }

  Widget _header(
    List<DownloadTask> tasks,
    int count,
    String subtitle,
    Set<int> eligible,
    int chosen,
  ) {
    final ink = LibraryPanorama.ink(context);
    final primary = Theme.of(context).colorScheme.primary;
    final compact = searching || selecting;
    final all = eligible.isNotEmpty && selected.containsAll(eligible);
    return SliverAppBar(
      backgroundColor: LibraryPanorama.paper(context),
      surfaceTintColor: Colors.transparent,
      pinned: true,
      foregroundColor: ink,
      centerTitle: false,
      toolbarHeight: 60,
      leadingWidth: 48,
      titleSpacing: 0,
      leading: compact
          ? IconButton(
              tooltip: l.cancel,
              icon: const Icon(Icons.close_rounded),
              onPressed: busy ? null : _finish,
            )
          : const BackButton(),
      expandedHeight: compact ? null : 204,
      flexibleSpace: compact
          ? null
          : FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  LibraryPanorama(focus: cloud ? -.25 : .34),
                  Positioned(
                    left: 22,
                    right: 22,
                    bottom: 52,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 39,
                            fontWeight: FontWeight.w800,
                            color: ink,
                          ),
                        ),
                        if (l.locale.languageCode == 'zh')
                          Text(
                            ' 本',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: ink,
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Container(
                            height: 15,
                            width: 1,
                            color: ink.withValues(alpha: .24),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
      title: selecting
          ? Text(
              '$chosen ${l.get('shelf_selected')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          : searching
          ? TextField(
              controller: query,
              autofocus: true,
              decoration: InputDecoration(
                hintText: l.get('local_search'),
                border: InputBorder.none,
                suffixIcon: query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l.get('clear'),
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(query.clear),
                      ),
              ),
              onChanged: (_) {
                _top();
                setState(() {});
              },
            )
          : Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    for (final tab in [false, true])
                      Semantics(
                        button: true,
                        selected: cloud == tab,
                        child: InkWell(
                          onTap: () {
                            if (tab != cloud) _reset(tab);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 9),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(height: 12),
                                AnimatedDefaultTextStyle(
                                  duration: const Duration(milliseconds: 180),
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium!
                                      .copyWith(
                                        color: cloud == tab
                                            ? ink
                                            : ink.withValues(alpha: .65),
                                        fontSize: cloud == tab ? 20 : 16,
                                        fontWeight: cloud == tab
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                      ),
                                  child: Text(
                                    l.get(
                                      tab ? 'cloud_history' : 'local_downloads',
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: cloud == tab ? 22 : 0,
                                  height: 3,
                                  decoration: BoxDecoration(
                                    color: primary,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
      actions: selecting
          ? [
              TextButton(
                onPressed: busy || eligible.isEmpty
                    ? null
                    : () => setState(() {
                        if (all) {
                          selected.removeAll(eligible);
                        } else {
                          selected.addAll(eligible);
                        }
                      }),
                child: Text(l.get(all ? 'deselect_all' : 'select_all')),
              ),
            ]
          : searching
          ? [const SizedBox(width: 12)]
          : [
              IconButton(
                tooltip: l.search,
                icon: const Icon(Icons.search_rounded, size: 22),
                onPressed: () {
                  _top();
                  setState(() => searching = true);
                },
              ),
              IconButton(
                tooltip: l.get('local_manage'),
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _manage(tasks),
              ),
              const SizedBox(width: 4),
            ],
    );
  }

  Future<void> _batch(
    List<Book> books,
    Map<int, DownloadTask> tasks, {
    bool delete = false,
  }) async {
    setState(() => busy = true);
    try {
      if (cloud) {
        for (final book in books) {
          if (!mounted) return;
          final before = ref
              .read(downloadProvider)
              .where((t) => t.book.id == book.id)
              .firstOrNull;
          if (before?.active == true ||
              before?.status == DownloadStatus.completed) {
            continue;
          }
          await BookDownloadFlow.run(context, ref, book, task: before);
          if (!mounted) return;
          final current = ref
              .read(downloadProvider)
              .where((t) => t.book.id == book.id)
              .firstOrNull;
          if (current == null ||
              identical(current, before) ||
              current.quotaExceeded ||
              current.sessionUnavailable) {
            break;
          }
        }
      } else {
        final list = books.map((book) => tasks[book.id]!).toList();
        final success = delete
            ? await deleteDownloads(context, ref, list)
            : await addDownloadsToShelf(context, list);
        if (!success || !mounted) return;
        if (!delete && widget.selectForShelf) {
          Navigator.pop(context, true);
          return;
        }
      }
      if (mounted) _finish();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _bar(List<Book> chosen, Map<int, DownloadTask> tasks) {
    final disabled = busy || chosen.isEmpty;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
        child: Row(
          children: [
            if (!cloud) ...[
              Expanded(
                child: TextButton(
                  onPressed: disabled
                      ? null
                      : () => _batch(chosen, tasks, delete: true),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  child: Text(l.get('download_delete_file')),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: FilledButton(
                onPressed: disabled ? null : () => _batch(chosen, tasks),
                child: Text(
                  cloud
                      ? l
                            .get('lan_download_selected')
                            .replaceAll('%d', '${chosen.length}')
                      : l.get('local_add'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blank(String title, String action, VoidCallback tap) =>
      SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.auto_stories_outlined, size: 42),
              const SizedBox(height: 14),
              Text(l.get(title)),
              TextButton(onPressed: tap, child: Text(l.get(action))),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(downloadProvider);
    final byId = {for (final task in tasks) task.book.id: task};
    final queue = queuedTasks(tasks);
    final history = cloud ? ref.watch(downloadedBooksProvider) : null;
    final guest =
        cloud && ref.watch(authProvider.select((s) => s.user == null));
    final books = cloud
        ? {
            for (final book in history?.valueOrNull ?? const <Book>[])
              book.id: book,
          }.values.toList()
        : [
            for (final task in tasks)
              if (task.status == DownloadStatus.completed) task.book,
          ];
    bool present(Book book) =>
        byId[book.id]?.status == DownloadStatus.completed;
    int size(Book book) => byId[book.id]?.fileSize ?? book.filesize ?? 0;
    int time(Book book) =>
        byId[book.id]?.downloadedAt?.millisecondsSinceEpoch ?? 0;
    final subtitle = cloud
        ? l
              .get('local_count')
              .replaceAll('%d', '${books.where(present).length}')
        : bookSize(books.fold<int>(0, (sum, b) => sum + size(b)));
    final formats = books
        .map((b) => b.extension?.toUpperCase() ?? '')
        .where((e) => e.isNotEmpty)
        .toSet();
    final term = query.text.trim().toLowerCase();
    final visible = books
        .where(
          (b) =>
              (!onlyMissing || !present(b)) &&
              (format.isEmpty || b.extension?.toUpperCase() == format) &&
              '${b.title} ${b.author ?? ''} ${b.extension ?? ''}'
                  .toLowerCase()
                  .contains(term),
        )
        .toList();
    if (!cloud || order != _Order.recent) {
      visible.sort(
        (a, b) => switch (order) {
          _Order.recent => time(b).compareTo(time(a)),
          _Order.title => a.title.toLowerCase().compareTo(
            b.title.toLowerCase(),
          ),
          _Order.big => size(b).compareTo(size(a)),
          _Order.small => size(a).compareTo(size(b)),
        },
      );
    }
    final eligible = {
      for (final b in visible)
        if (!cloud || (!present(b) && byId[b.id]?.active != true)) b.id,
    };
    final chosen = visible
        .where((b) => eligible.contains(b.id) && selected.contains(b.id))
        .toList();
    final isGrid = grid[cloud]!;
    Widget tile(BuildContext context, int index) {
      final book = visible[index];
      final task = byId[book.id];
      void toggle() {
        if (!eligible.contains(book.id) || busy) return;
        setState(() {
          selecting = true;
          if (!selected.add(book.id)) selected.remove(book.id);
        });
      }

      return DownloadBookTile(
        book: book,
        task: task,
        grid: isGrid,
        cloud: cloud,
        selecting: selecting,
        selected: selected.contains(book.id),
        onLongPress: toggle,
        onTap: selecting
            ? toggle
            : () {
                if (present(book)) {
                  DownloadActions(task!).show(context, ref);
                } else {
                  Navigator.pushNamed(
                    context,
                    AppRoutes.bookDetail,
                    arguments: book,
                  );
                }
              },
        onDownload: () => task?.active == true
            ? showDownloadQueue(context)
            : BookDownloadFlow.run(context, ref, book, task: task),
      );
    }

    return PopScope(
      canPop: !selecting && !searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) _finish();
      },
      child: Scaffold(
        backgroundColor: LibraryPanorama.paper(context),
        bottomNavigationBar: selecting ? _bar(chosen, byId) : null,
        body: RefreshIndicator(
          onRefresh: () async {
            if (cloud) {
              ref.invalidate(downloadedBooksProvider);
              await ref.read(downloadedBooksProvider.future).catchError((
                Object error,
              ) {
                debugPrint('Cloud history failed: ${error.runtimeType}');
                return <Book>[];
              });
            } else {
              await ref.read(downloadProvider.notifier).verifyLocalFiles();
            }
          },
          child: CustomScrollView(
            controller: scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              _header(tasks, books.length, subtitle, eligible, chosen.length),
              if (!cloud && queue.isNotEmpty && !searching && !selecting)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                    child: DownloadQueueRow(
                      task: queue.first,
                      extra: queue.length - 1,
                    ),
                  ),
                ),
              if (books.isNotEmpty)
                SliverToBoxAdapter(child: _tools(formats, eligible.isNotEmpty)),
              if (guest)
                _blank(
                  'no_history',
                  'login',
                  () => Navigator.pushNamed(context, AppRoutes.login),
                )
              else if (history?.isLoading == true && books.isEmpty)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (history?.hasError == true)
                _blank(
                  'local_cloud_error',
                  'retry',
                  () => ref.invalidate(downloadedBooksProvider),
                )
              else if (books.isEmpty && cloud)
                _blank(
                  'no_history',
                  'retry',
                  () => ref.invalidate(downloadedBooksProvider),
                )
              else if (books.isEmpty)
                _blank('no_completed_downloads', 'local_import', () async {
                  if (await importLocalBooks(context, ref) && mounted) {
                    _reset(false);
                  }
                })
              else if (visible.isEmpty)
                _blank(
                  'shelf_no_matches',
                  'shelf_clear_filters',
                  () => _reset(cloud),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    isGrid ? 6 : 0,
                    20,
                    MediaQuery.paddingOf(context).bottom + 18,
                  ),
                  sliver: isGrid
                      ? SliverLayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.crossAxisExtent;
                            final cols = (width / 114).floor().clamp(
                              width < 300 ? 2 : 3,
                              8,
                            );
                            final height =
                                (width - (cols - 1) * 18) / cols * 1.45 +
                                26 +
                                MediaQuery.textScalerOf(context).scale(36);
                            return SliverGrid.builder(
                              itemCount: visible.length,
                              itemBuilder: tile,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: cols,
                                    crossAxisSpacing: 18,
                                    mainAxisSpacing: 10,
                                    mainAxisExtent: height,
                                  ),
                            );
                          },
                        )
                      : SliverList.separated(
                          itemCount: visible.length,
                          itemBuilder: tile,
                          separatorBuilder: (_, _) =>
                              const Divider(indent: 76, height: 1),
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

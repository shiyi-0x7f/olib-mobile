import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/unified_shelf_item.dart';
import '../../../providers/shelf_categories_provider.dart';
import '../../../providers/weread_group_sync.dart';
import '../../../providers/weread_provider.dart';
import '../../../widgets/app_toast.dart';
import '../../../widgets/library_dialog.dart';
import '../../../widgets/library_sheet_header.dart';
import 'cabinet_cover.dart';

typedef _Difference = ({String title, String note, UnifiedShelfItem? item});

class WereadGroupsBar extends ConsumerWidget {
  const WereadGroupsBar({
    super.key,
    required this.items,
    required this.categories,
  });
  final List<UnifiedShelfItem> items;
  final ShelfCategoriesState categories;

  List<_Difference> _compare(AppLocalizations l, ShelfCategoriesState remote) {
    final result = <_Difference>[];
    final localNames = {for (final c in categories.categories) c.id: c.name};
    final remoteNames = {for (final c in remote.categories) c.id: c.name};
    for (final group in categories.categories) {
      final old = remoteNames[group.id];
      if (old == group.name) continue;
      result.add((
        title: old == null ? group.name : '$old → ${group.name}',
        note: l.get(old == null ? 'shelf_group_create' : 'shelf_group_rename'),
        item: null,
      ));
    }
    for (final group in remote.categories) {
      if (!localNames.containsKey(group.id)) {
        result.add((
          title: group.name,
          note: l.get('shelf_group_dissolve'),
          item: null,
        ));
      }
    }
    final none = l.get('shelf_uncategorized');
    for (final book in items) {
      final from = remote.categoryFor(book);
      final to = categories.categoryFor(book);
      if (from != to) {
        result.add((
          title: book.displayBook.title,
          note: '${remoteNames[from] ?? none} → ${localNames[to] ?? none}',
          item: book,
        ));
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = shelfCategoriesProvider(ShelfSource.weread);
    final notifier = ref.watch(provider.notifier);
    final remote = notifier.remote;
    if (identical(remote, categories)) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final differences = remote == null
        ? const <_Difference>[]
        : _compare(l, remote);
    if (remote != null && differences.isEmpty) return const SizedBox.shrink();
    final snapshot = ref.watch(wereadShelfProvider).valueOrNull;
    final sync = remote == null || snapshot == null
        ? null
        : WereadGroupSync(snapshot, categories);

    bool current() =>
        context.mounted &&
        identical(ref.read(provider.notifier), notifier) &&
        identical(ref.read(provider), categories) &&
        notifier.account != null &&
        ref.read(wereadMobileClientProvider).connectedVid == notifier.account;

    Future<void> submit() async {
      final api = ref.read(wereadApiProvider);
      if (api == null || !current()) throw GroupSyncError.changed;
      final confirmed = await sync!.submit(api, isCurrent: current);
      if (!current()) throw GroupSyncError.changed;
      await notifier.followRemote(confirmed: confirmed);
    }

    return SafeArea(
      top: false,
      child: ListTile(
        leading: Icon(
          sync == null
              ? Icons.phone_android_rounded
              : Icons.cloud_upload_outlined,
        ),
        title: Text(
          sync == null
              ? l.get('shelf_local_groups')
              : l
                    .get('shelf_group_pending')
                    .replaceAll('%d', '${differences.length}'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        trailing: Icon(
          sync == null ? Icons.info_outline : Icons.chevron_right_rounded,
        ),
        subtitle: sync == null ? null : Text(l.get('shelf_group_diff')),
        onTap: () async {
          final action = await showModalBottomSheet<_Action>(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            isDismissible: false,
            enableDrag: false,
            builder: (_) => _GroupReview(
              differences: differences,
              temporary: sync?.needsTemporaryGroup ?? false,
              submit: sync == null ? null : submit,
            ),
          );
          if (!context.mounted) return;
          if (action == _Action.synced || action == _Action.refresh) {
            ref.invalidate(wereadShelfProvider);
            if (action == _Action.synced) {
              AppToast.success(l.get('shelf_group_success'));
            }
            return;
          }
          if (action != _Action.follow) return;
          final confirmed = await askLibrary(
            context,
            title: l.get('shelf_group_follow'),
            message: l.get('shelf_group_replace'),
            primary: l.get('shelf_group_follow'),
            secondary: l.cancel,
            destructive: true,
          );
          if (!context.mounted || confirmed != true) return;
          try {
            if (!current()) throw GroupSyncError.changed;
            await notifier.followRemote();
          } catch (error) {
            AppToast.error(l.get('shelf_category_save_failed'));
          }
        },
      ),
    );
  }
}

enum _Action { follow, synced, refresh }

class _GroupReview extends StatefulWidget {
  const _GroupReview({
    required this.differences,
    required this.temporary,
    required this.submit,
  });
  final List<_Difference> differences;
  final bool temporary;
  final Future<void> Function()? submit;

  @override
  State<_GroupReview> createState() => _GroupReviewState();
}

class _GroupReviewState extends State<_GroupReview> {
  bool _busy = false;
  String? _error;

  Future<void> _sync() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.submit!();
      if (mounted) Navigator.pop(context, _Action.synced);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = switch (error) {
          GroupSyncError.changed => 'shelf_group_changed',
          GroupSyncError.unsupported => 'shelf_group_unsupported',
          _ => 'shelf_group_failed',
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final canSubmit = widget.submit != null;
    final refresh = _error != null && _error != 'shelf_group_unsupported';
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IgnorePointer(
                ignoring: _busy,
                child: LibrarySheetHeader(
                  title: l.get(
                    canSubmit ? 'shelf_group_compare' : 'shelf_local_groups',
                  ),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.differences.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                        child: Text(
                          [
                            l.get(
                              canSubmit
                                  ? 'shelf_group_note'
                                  : 'shelf_missing_groups',
                            ),
                            if (widget.temporary)
                              l.get('shelf_group_temporary'),
                          ].join('\n'),
                        ),
                      );
                    }
                    final d = widget.differences[index - 1];
                    return ListTile(
                      leading: d.item == null
                          ? const Icon(Icons.folder_outlined)
                          : SizedBox(
                              width: 34,
                              height: 50,
                              child: CabinetCover(item: d.item!),
                            ),
                      title: Text(d.title),
                      subtitle: Text(d.note),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null)
                      Text(
                        l.get(_error!),
                        semanticsLabel: l.get(_error!),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    if (_busy) const LinearProgressIndicator(),
                    if ((canSubmit && _error == null) || refresh)
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : refresh
                            ? () => Navigator.pop(context, _Action.refresh)
                            : _sync,
                        child: Text(
                          l.get(
                            _busy
                                ? 'shelf_group_syncing'
                                : refresh
                                ? 'shelf_group_refresh'
                                : 'shelf_group_sync',
                          ),
                        ),
                      ),
                    if (!_busy)
                      Wrap(
                        alignment: WrapAlignment.spaceEvenly,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text(l.get('shelf_group_keep')),
                          ),
                          if (canSubmit && !refresh)
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(context, _Action.follow),
                              child: Text(l.get('shelf_group_follow')),
                            ),
                        ],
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/unified_shelf_item.dart';
import '../../../providers/shelf_categories_provider.dart';
import '../../../providers/shelf_provider.dart';
import '../../../widgets/app_toast.dart';
import '../../../widgets/library_dialog.dart';
import '../../../widgets/library_sheet_header.dart';

const uncategorizedId = '__uncategorized__';

typedef CategoryChoice = ({String? id});

typedef _CategoryRow = ({String? id, String name, ShelfCategory? category});

enum _Action { rename, delete }

class ShelfCategorySheet extends ConsumerStatefulWidget {
  const ShelfCategorySheet({
    super.key,
    required this.currentId,
    required this.source,
    this.assign,
  });

  final ShelfSource source;
  final String? currentId;
  final List<UnifiedShelfItem>? assign;

  @override
  ConsumerState<ShelfCategorySheet> createState() => _ShelfCategorySheetState();
}

class _ShelfCategorySheetState extends ConsumerState<ShelfCategorySheet> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  bool _editing = false;
  ShelfCategory? _renaming;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    super.dispose();
  }

  void _edit([ShelfCategory? category]) {
    _name.text = category?.name ?? _search.text.trim();
    _name.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _name.text.length,
    );
    setState(() {
      _editing = true;
      _renaming = category;
      _error = null;
    });
  }

  Future<void> _save({String? choice}) async {
    if (_busy) return;
    if (!_editing && widget.assign == null) {
      Navigator.pop(context, (id: choice));
      return;
    }
    final l = AppLocalizations.of(context);
    final notifier = ref.read(shelfCategoriesProvider(widget.source).notifier);
    setState(() => _busy = true);
    try {
      if (!_editing) {
        await notifier.assign(
          widget.assign!,
          choice == uncategorizedId ? null : choice,
        );
      } else if (_renaming != null) {
        await notifier.rename(_renaming!.id, _name.text);
      } else {
        await notifier.create(_name.text, items: widget.assign ?? const []);
      }
      if (!mounted) return;
      if (widget.assign != null) {
        Navigator.pop(context, (id: choice));
      } else {
        FocusScope.of(context).unfocus();
        _search.clear();
        setState(() => _editing = false);
      }
    } on ArgumentError {
      if (!mounted) return;
      if (_editing) {
        setState(() => _error = l.get('shelf_category_invalid'));
      } else {
        AppToast.error(l.get('shelf_category_save_failed'));
      }
    } catch (error) {
      if (mounted) AppToast.error(l.get('shelf_category_save_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(ShelfCategory category) async {
    final l = AppLocalizations.of(context);
    final count = ref
        .read(shelfCategoriesProvider(widget.source))
        .assignments
        .values
        .where((id) => id == category.id)
        .length;
    final confirmed = await askLibrary(
      context,
      title: l.get('shelf_delete_category'),
      subject:
          "${category.name} · ${l.get('shelf_count').replaceAll('{count}', '$count')}",
      message: l.get('shelf_delete_category_hint'),
      primary: l.get('delete'),
      secondary: l.cancel,
      destructive: true,
    );
    if (!mounted || confirmed != true) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(shelfCategoriesProvider(widget.source).notifier)
          .delete(category.id);
    } catch (error) {
      if (mounted) AppToast.error(l.get('shelf_category_save_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final categories = ref.watch(shelfCategoriesProvider(widget.source));
    final books =
        ref.watch(unifiedShelfProvider).valueOrNull ??
        const <UnifiedShelfItem>[];
    final counts = <String?, int>{};
    for (final book in books) {
      if (widget.source != book.source) continue;
      final id = categories.categoryFor(book) ?? uncategorizedId;
      counts[id] = (counts[id] ?? 0) + 1;
      counts[null] = (counts[null] ?? 0) + 1;
    }
    final assign = widget.assign;
    final current = assign == null
        ? widget.currentId
        : assign
              .map((b) => categories.categoryFor(b) ?? uncategorizedId)
              .toSet()
              .singleOrNull;
    final query = _search.text.trim().toLowerCase();
    final rows = <_CategoryRow>[
      if (assign == null)
        (id: null, name: l.get('shelf_all_categories'), category: null),
      (id: uncategorizedId, name: l.get('shelf_uncategorized'), category: null),
      for (final c in categories.categories)
        (id: c.id, name: c.name, category: c),
    ].where((row) => row.name.toLowerCase().contains(query)).toList();
    final title = _editing
        ? l.get(
            _renaming == null ? 'shelf_new_category' : 'shelf_rename_category',
          )
        : assign == null
        ? l.get('shelf_manage_categories')
        : "${l.get('shelf_add_to_category')} · ${l.get('shelf_count').replaceAll('{count}', '${assign.length}')}";
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: FractionallySizedBox(
        heightFactor: keyboard > 0 ? 1 : .73,
        child: SafeArea(
          top: false,
          child: AbsorbPointer(
            absorbing: _busy,
            child: Column(
              children: [
                LibrarySheetHeader(title: title),
                if (_busy) const LinearProgressIndicator(minHeight: 2),
                if (_editing)
                  Expanded(child: _editor(l))
                else ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 12, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _search,
                            maxLength: 24,
                            decoration: InputDecoration(
                              hintText: l.get('shelf_search_categories'),
                              hintMaxLines: 1,
                              counterText: '',
                              prefixIcon: const Icon(Icons.search_rounded),
                              suffixIcon: _search.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: l.get('clear'),
                                      icon: const Icon(Icons.close_rounded),
                                      onPressed: () => setState(_search.clear),
                                    ),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton.filledTonal(
                          tooltip: l.get('shelf_new_category'),
                          onPressed: () => _edit(),
                          icon: const Icon(Icons.create_new_folder_outlined),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: rows.isEmpty
                        ? Center(
                            child: Text(l.get('shelf_category_no_matches')),
                          )
                        : ListView.builder(
                            key: const PageStorageKey('categories'),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            itemCount: rows.length,
                            itemBuilder: (context, i) {
                              final row = rows[i];
                              return _tile(
                                l,
                                row,
                                counts[row.id] ?? 0,
                                current == row.id,
                              );
                            },
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _editor(AppLocalizations l) {
    final assign = widget.assign;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
      child: Column(
        children: [
          TextField(
            key: const ValueKey('category-name'),
            controller: _name,
            autofocus: true,
            maxLength: 24,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: l.get('shelf_category_name'),
              errorText: _error,
              errorMaxLines: 3,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton(
                onPressed: () => setState(() => _editing = false),
                child: Text(l.cancel),
              ),
              const Spacer(),
              Flexible(
                flex: 3,
                child: FilledButton(
                  onPressed: _save,
                  child: Text(
                    l.get(assign == null ? 'save' : 'shelf_add_to_category'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tile(AppLocalizations l, _CategoryRow row, int count, bool selected) {
    final cs = Theme.of(context).colorScheme;
    final assign = widget.assign;
    final category = row.category;

    return ListTile(
      contentPadding: const EdgeInsets.only(left: 20, right: 8),
      selected: selected,
      leading: Icon(
        selected
            ? Icons.check_circle_rounded
            : row.id == null
            ? Icons.library_books_outlined
            : row.id == uncategorizedId
            ? Icons.inbox_outlined
            : Icons.folder_outlined,
        color: selected ? cs.primary : cs.onSurfaceVariant,
      ),
      title: Text(row.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      onTap: () => _save(choice: row.id),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$count',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (assign == null && category != null)
            PopupMenuButton<_Action>(
              tooltip: l.get('more'),
              icon: const Icon(Icons.more_horiz),
              onSelected: (action) => action == _Action.rename
                  ? _edit(category)
                  : _delete(category),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _Action.rename,
                  child: Text(l.get('shelf_rename_category')),
                ),
                PopupMenuItem(
                  value: _Action.delete,
                  child: Text(
                    l.get('delete'),
                    style: TextStyle(color: cs.error),
                  ),
                ),
              ],
            )
          else
            SizedBox(width: assign == null ? 48 : 16),
        ],
      ),
    );
  }
}

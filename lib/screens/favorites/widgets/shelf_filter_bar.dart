import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/unified_shelf_item.dart';
import '../../../widgets/library_panorama.dart';

enum ShelfView { spines, grid, list }

enum ShelfSort { defaultOrder, title, author }

class ShelfTabs extends StatelessWidget implements PreferredSizeWidget {
  const ShelfTabs({
    super.key,
    required this.source,
    required this.onChanged,
    required this.onManage,
  });
  final ShelfSource source;
  final ValueChanged<ShelfSource> onChanged;
  final VoidCallback? onManage;

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final labels = {
      ShelfSource.library: l.get('shelf_source_library'),
      ShelfSource.weread: l.get('shelf_source_weread'),
      ShelfSource.local: l.get('shelf_local_tab'),
    };
    final paper = LibraryPanorama.paper(context);
    final compact =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(16) > 18;
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            paper.withValues(alpha: .16),
            paper.withValues(alpha: .85),
            paper,
          ],
          stops: const [0, .52, 1],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final entry in labels.entries)
                    _tab(entry.key, entry.value, cs, compact),
                ],
              ),
            ),
          ),
          if (compact)
            IconButton(
              tooltip: l.get('shelf_organize'),
              onPressed: onManage,
              icon: const Icon(Icons.done_all_rounded),
            )
          else
            TextButton.icon(
              onPressed: onManage,
              icon: const Icon(Icons.done_all_rounded, size: 18),
              label: Text(l.get('shelf_organize')),
            ),
        ],
      ),
    );
  }

  Widget _tab(ShelfSource value, String label, ColorScheme cs, bool compact) {
    final selected = value == source;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: () => onChanged(value),
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10),
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: compact ? 14 : 16,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? cs.primary : cs.onSurface,
                ),
              ),
              const SizedBox(height: 5),
              Container(
                height: 3,
                width: 24,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: selected ? cs.primary : Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ShelfFilterBar extends StatelessWidget {
  const ShelfFilterBar({
    super.key,
    required this.onSelect,
    required this.view,
    required this.onViewChanged,
    required this.sort,
    required this.onSortChanged,
  });

  final VoidCallback? onSelect;
  final ShelfView view;
  final ValueChanged<ShelfView> onViewChanged;
  final ShelfSort sort;
  final ValueChanged<ShelfSort> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sorting = {
      ShelfSort.defaultOrder: l.get('shelf_sort_default'),
      ShelfSort.title: l.get('shelf_sort_title'),
      ShelfSort.author: l.get('shelf_sort_author'),
    };

    return Material(
      color: cs.surface,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: PopupMenuButton<ShelfSort>(
                  tooltip: l.get('shelf_sort'),
                  initialValue: sort,
                  onSelected: onSortChanged,
                  itemBuilder: (_) => [
                    for (final entry in sorting.entries)
                      CheckedPopupMenuItem(
                        value: entry.key,
                        checked: entry.key == sort,
                        child: Text(entry.value),
                      ),
                  ],
                  child: _Tool(
                    Icons.swap_vert_rounded,
                    sort == ShelfSort.defaultOrder
                        ? l.get('shelf_sort')
                        : sorting[sort]!,
                    active: sort != ShelfSort.defaultOrder,
                  ),
                ),
              ),
              Expanded(
                child: ShelfViewMenu(view: view, onViewChanged: onViewChanged),
              ),
              if (onSelect != null)
                Expanded(
                  child: Tooltip(
                    message: l.get('shelf_manage'),
                    child: InkWell(
                      onTap: onSelect,
                      child: _Tool(
                        Icons.checklist_rounded,
                        l.get('shelf_manage'),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ShelfViewMenu extends StatelessWidget {
  const ShelfViewMenu({
    super.key,
    required this.view,
    required this.onViewChanged,
    this.compact = false,
  });
  final ShelfView view;
  final ValueChanged<ShelfView> onViewChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final views = {
      ShelfView.spines: (Icons.view_week_rounded, l.get('shelf_spines')),
      ShelfView.grid: (Icons.grid_view_rounded, l.get('grid_view')),
      ShelfView.list: (Icons.view_list_rounded, l.get('list_view')),
    };
    final selected = views[view]!;
    return PopupMenuButton<ShelfView>(
      tooltip: l.get('shelf_view'),
      initialValue: view,
      onSelected: onViewChanged,
      itemBuilder: (_) => [
        for (final entry in views.entries)
          PopupMenuItem(
            value: entry.key,
            child: Row(
              children: [
                Icon(entry.value.$1),
                const SizedBox(width: 12),
                Flexible(child: Text(entry.value.$2)),
              ],
            ),
          ),
      ],
      child: compact
          ? SizedBox.square(dimension: 48, child: Icon(selected.$1))
          : _Tool(selected.$1, selected.$2, active: true),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool(this.icon, this.label, {this.active = false});
  final IconData icon;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = active ? cs.primary : cs.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 22, color: color),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

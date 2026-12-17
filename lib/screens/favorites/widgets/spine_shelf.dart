import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../../models/unified_shelf_item.dart';
import '../../../providers/shelf_categories_provider.dart';
import 'shelf_category_sheet.dart';
import 'spine_book.dart';

/// 仅划分展示范围，未分类的书不产生新的分类记录。
class CabinetRow {
  const CabinetRow(this.categoryId, this.title, this.items, {this.start = 0});

  final String categoryId;
  final String title;
  final List<UnifiedShelfItem> items;
  final int start;
  String get id => '$categoryId:$start';

  static List<CabinetRow> group(
    List<UnifiedShelfItem> visible,
    ShelfCategoriesState categories,
    String uncategorized, {
    String? current,
    required bool filtering,
  }) {
    final grouped = <String, List<UnifiedShelfItem>>{
      for (final category in categories.categories) category.id: [],
      uncategorizedId: [],
    };
    for (final item in visible) {
      (grouped[categories.categoryFor(item)] ?? grouped[uncategorizedId]!).add(
        item,
      );
    }
    final result = <CabinetRow>[];
    for (final category in categories.categories) {
      if (current != null && current != category.id) continue;
      final books = grouped[category.id]!;
      if (books.isEmpty && filtering) continue;
      result.add(CabinetRow(category.id, category.name, books));
    }
    final rest = grouped[uncategorizedId]!;
    if (rest.isNotEmpty) {
      const batch = 12;
      if (current != null || rest.length <= batch) {
        result.add(CabinetRow(uncategorizedId, uncategorized, rest));
      } else {
        for (var i = 0; i < rest.length; i += batch) {
          final end = math.min(rest.length, i + batch);
          result.add(
            CabinetRow(
              uncategorizedId,
              uncategorized,
              rest.sublist(i, end),
              start: i,
            ),
          );
        }
      }
    }
    return result;
  }
}

class SpineShelf extends StatelessWidget {
  const SpineShelf({
    super.key,
    required this.row,
    required this.height,
    required this.openKey,
    required this.onTurn,
    required this.selection,
    required this.onOpen,
    required this.onManage,
    required this.onMove,
    required this.onCategory,
    required this.showHeader,
    required this.categoryCount,
    required this.selecting,
  });

  final CabinetRow row;
  final double height;
  final String? openKey;
  final ValueChanged<String> onTurn;
  final bool? Function(UnifiedShelfItem) selection;
  final ValueChanged<UnifiedShelfItem> onOpen;
  final ValueChanged<UnifiedShelfItem> onManage;
  final ValueChanged<UnifiedShelfItem> onMove;
  final VoidCallback onCategory;
  final bool showHeader;
  final int categoryCount;
  final bool selecting;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final count = row.items.length;
    final selectedCount = selecting
        ? row.items.where((book) => selection(book) == true).length
        : 0;
    final continued = row.start > 0;
    // 续层的选择栏占用书脊上方空间，避免在长书架中途切换模式时累积位移。
    const gap = 18.0;
    const headerHeight = 52.0;
    final bookHeight = continued && selecting
        ? height - (headerHeight - gap)
        : height;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = cs.primary;
    return DragTarget<ShelfDrag>(
      onWillAcceptWithDetails: (details) =>
          details.data.origin != row.categoryId &&
          (!selecting || selection(details.data.item) == true),
      onAcceptWithDetails: (details) => onMove(details.data.item),
      builder: (context, candidates, rejected) {
        final target = candidates.isNotEmpty;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: target ? surface.withValues(alpha: .10) : null,
            borderRadius: BorderRadius.circular(8),
            border: target ? Border.all(color: surface) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showHeader && (!continued || selecting))
                InkWell(
                  onTap: selecting && count == 0 ? null : onCategory,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 16, 4),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: headerHeight - 12,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                if (!continued) ...[
                                  Flexible(
                                    child: Text(
                                      row.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        color: target ? surface : cs.onSurface,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                ],
                                Text(
                                  continued
                                      ? '${row.start + 1}–${row.start + count}'
                                      : '$categoryCount',
                                  style: TextStyle(
                                    color: cs.onSurfaceVariant,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (selecting && count > 0) ...[
                            Text(
                              '$selectedCount / $count',
                              style: TextStyle(
                                color: selectedCount > 0
                                    ? surface
                                    : cs.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Checkbox(
                              tristate: true,
                              value: selectedCount == count
                                  ? true
                                  : selectedCount == 0
                                  ? false
                                  : null,
                              onChanged: (_) => onCategory(),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                            ),
                          ] else if (!selecting)
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: cs.onSurfaceVariant,
                            ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (continued)
                const SizedBox(height: gap),
              if (count > 0)
                SizedBox(
                  height: bookHeight + 14,
                  child: ListView.builder(
                    key: PageStorageKey('bay:${row.id}'),
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollCacheExtent: const ScrollCacheExtent.pixels(90),
                    itemCount: count,
                    itemBuilder: (context, i) {
                      final item = row.items[i];
                      final open = item.categoryKey == openKey;
                      return SpineBook(
                        key: ValueKey(item.categoryKey),
                        item: item,
                        height: bookHeight,
                        open: open,
                        selected: selection(item),
                        origin: row.categoryId,
                        onTap: () => selecting || open
                            ? onOpen(item)
                            : onTurn(item.categoryKey),
                        onLongPress: () => onManage(item),
                      );
                    },
                  ),
                )
              else
                const SizedBox(height: 48),
              _Ledge(dark: dark, active: target),
            ],
          ),
        );
      },
    );
  }
}

class _Ledge extends StatelessWidget {
  const _Ledge({required this.dark, required this.active});
  final bool dark;
  final bool active;
  @override
  Widget build(BuildContext context) {
    final edge = dark
        ? const [
            Color(0xff425778),
            Color(0xff516789),
            Color(0xff273858),
            Color(0xff1e2b46),
          ]
        : const [
            Color(0xffe1ebfa),
            Color(0xfffaffff),
            Color(0xffc7d8ee),
            Color(0xffb7cce7),
          ];
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 5),
      height: 8,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: edge,
          stops: const [0, .40, .53, 1],
        ),
        boxShadow: [
          const BoxShadow(
            color: Color(0x24132958),
            offset: Offset(0, -2),
            blurRadius: 5,
          ),
          BoxShadow(
            color: active
                ? Theme.of(context).colorScheme.primary.withValues(alpha: .4)
                : const Color(0x3030528F),
            offset: const Offset(0, 6),
            blurRadius: 9,
            spreadRadius: -3,
          ),
        ],
      ),
    );
  }
}

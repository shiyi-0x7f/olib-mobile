import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/unified_shelf_item.dart';
import '../services/hive_service.dart';
import '../services/weread/weread_models.dart';
import 'weread_provider.dart';

class ShelfCategory {
  const ShelfCategory({required this.id, required this.name});

  final String id;
  final String name;
}

class ShelfCategoriesState {
  const ShelfCategoriesState(this.categories, this.assignments);

  final List<ShelfCategory> categories;
  final Map<String, String> assignments;

  static const empty = ShelfCategoriesState([], {});

  factory ShelfCategoriesState.fromShelf(ShelfSyncResponse shelf) {
    final groups = <String, ShelfCategory>{};
    final assignments = <String, String>{};
    final books = shelf.books.map((b) => b.bookId).toSet();
    for (final archive in shelf.archive ?? const <ShelfArchive>[]) {
      final name = archive.name.trim();
      if (name.isEmpty) continue;
      final key = name.toLowerCase();
      final id = archive.archiveId;
      final groupId = id == null || id.isEmpty || id == '0'
          ? 'name:$key'
          : 'archive:$id';
      final group = groups.putIfAbsent(
        groupId,
        () => ShelfCategory(id: groupId, name: name),
      );
      for (final book in archive.bookIds) {
        if (books.contains(book)) {
          assignments.putIfAbsent('weread:$book', () => group.id);
        }
      }
    }
    return ShelfCategoriesState(groups.values.toList(), assignments);
  }

  String? categoryFor(UnifiedShelfItem item) => assignments[item.categoryKey];

  int countFor(String categoryId, Iterable<UnifiedShelfItem> items) =>
      items.where((item) => categoryFor(item) == categoryId).length;
}

class ShelfCategoriesNotifier extends StateNotifier<ShelfCategoriesState> {
  ShelfCategoriesNotifier(
    this.source, {
    this.account,
    this.remote,
    Set<String>? books,
  }) : super(_load(source, account, remote, books));

  final ShelfSource source;
  final String? account;
  final ShelfCategoriesState? remote;

  static String _key(ShelfSource source, String? account) =>
      'shelf_categories_v2.${source.name}${account == null ? '' : '.$account'}';

  static ShelfCategoriesState _load(
    ShelfSource source,
    String? account,
    ShelfCategoriesState? remote,
    Set<String>? books,
  ) {
    if (source == ShelfSource.weread && (books == null || account == null)) {
      return remote ?? ShelfCategoriesState.empty;
    }
    final box = HiveService.settingsBox;
    final saved = box.get(_key(source, account));
    if (saved == 'follow') return remote ?? ShelfCategoriesState.empty;
    final raw = saved ?? box.get('shelf_categories_v1');
    if (raw is! String) return remote ?? ShelfCategoriesState.empty;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final categories = (data['categories'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map(
            (value) => ShelfCategory(
              id: value['id'].toString(),
              name: value['name'].toString(),
            ),
          )
          .toList();
      final assignments =
          (data['assignments'] as Map?)?.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          ) ??
          <String, String>{};
      if (saved != null) {
        if (remote != null) {
          final known = (data['remoteIds'] as List?)?.toSet() ?? {};
          for (final group in remote.categories) {
            if (categories.any((c) => c.id == group.id) ||
                known.contains(group.id)) {
              continue;
            }
            // 上次提交可能已经建组，但回读被中断。只认领同名同成员的本机新组。
            final index = categories.indexWhere(
              (c) =>
                  !c.id.startsWith('archive:') &&
                  c.name == group.name &&
                  setEquals(
                    _members(assignments, c.id),
                    _members(remote.assignments, group.id),
                  ),
            );
            if (index >= 0) {
              final old = categories[index].id;
              categories[index] = group;
              assignments.updateAll(
                (key, value) => value == old ? group.id : value,
              );
            } else {
              // 其他设备新增的组不应被本机旧快照当成用户主动删除的组。
              categories.add(group);
              for (final key in _members(remote.assignments, group.id)) {
                assignments.putIfAbsent(key, () => group.id);
              }
            }
          }
        }
        return ShelfCategoriesState(categories, assignments);
      }

      // 旧版共用分类。保留当前来源使用的分类，未使用的分类留在图书馆。
      final used = assignments.values.toSet();
      assignments.removeWhere(
        (key, _) =>
            !key.startsWith('${source.name}:') ||
            books != null && !books.contains(key),
      );
      final mine = assignments.values.toSet();
      categories.removeWhere(
        (c) =>
            !mine.contains(c.id) &&
            (source != ShelfSource.library || used.contains(c.id)),
      );
      if (remote == null) return ShelfCategoriesState(categories, assignments);
      if (categories.isEmpty) return remote;
      final merged = [...remote.categories];
      final remap = <String, String>{};
      for (final c in categories) {
        final match = merged
            .where((x) => x.name.toLowerCase() == c.name.toLowerCase())
            .firstOrNull;
        if (match == null) merged.add(c);
        remap[c.id] = match?.id ?? c.id;
      }
      return ShelfCategoriesState(merged, {
        ...remote.assignments,
        for (final a in assignments.entries) a.key: remap[a.value] ?? a.value,
      });
    } catch (error) {
      debugPrint('Could not load shelf categories: ${error.runtimeType}');
      return remote ?? ShelfCategoriesState.empty;
    }
  }

  static Set<String> _members(Map<String, String> assignments, String id) =>
      assignments.keys.where((key) => assignments[key] == id).toSet();

  Future<void> followRemote({ShelfCategoriesState? confirmed}) async {
    if (remote == null || source != ShelfSource.weread || account == null) {
      throw StateError('No remote groups');
    }
    await HiveService.settingsBox.put(_key(source, account), 'follow');
    if (mounted) state = confirmed ?? remote!;
  }

  Future<void> _save(ShelfCategoriesState next) async {
    if (source == ShelfSource.weread && account == null) {
      throw StateError('No active WeRead account');
    }
    final data = jsonEncode({
      'categories': [
        for (final category in next.categories)
          {'id': category.id, 'name': category.name},
      ],
      'assignments': next.assignments,
      if (remote != null)
        'remoteIds': [for (final group in remote!.categories) group.id],
    });
    await HiveService.settingsBox.put(_key(source, account), data);
    if (mounted) state = next;
  }

  void _validate(Iterable<UnifiedShelfItem> items) {
    if (items.any((item) => item.source != source)) {
      throw ArgumentError('Wrong shelf');
    }
  }

  Future<void> create(
    String name, {
    Iterable<UnifiedShelfItem> items = const [],
  }) async {
    _validate(items);
    final cleaned = name.trim();
    if (cleaned.isEmpty ||
        state.categories.any(
          (category) => category.name.toLowerCase() == cleaned.toLowerCase(),
        )) {
      throw ArgumentError('Duplicate or empty category');
    }
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    await _save(
      ShelfCategoriesState(
        [...state.categories, ShelfCategory(id: id, name: cleaned)],
        {...state.assignments, for (final book in items) book.categoryKey: id},
      ),
    );
  }

  Future<void> rename(String id, String name) async {
    final cleaned = name.trim();
    if (cleaned.isEmpty ||
        state.categories.any(
          (category) =>
              category.id != id &&
              category.name.toLowerCase() == cleaned.toLowerCase(),
        )) {
      throw ArgumentError('Duplicate or empty category');
    }
    await _save(
      ShelfCategoriesState([
        for (final category in state.categories)
          category.id == id ? ShelfCategory(id: id, name: cleaned) : category,
      ], state.assignments),
    );
  }

  Future<void> delete(String id) async {
    await _save(
      ShelfCategoriesState(
        state.categories.where((category) => category.id != id).toList(),
        Map.of(state.assignments)..removeWhere((_, value) => value == id),
      ),
    );
  }

  Future<void> assign(
    Iterable<UnifiedShelfItem> items,
    String? categoryId,
  ) async {
    _validate(items);
    if (categoryId != null &&
        !state.categories.any((category) => category.id == categoryId)) {
      throw ArgumentError('Unknown category');
    }
    final assignments = Map<String, String>.of(state.assignments);
    for (final item in items) {
      if (categoryId == null) {
        assignments.remove(item.categoryKey);
      } else {
        assignments[item.categoryKey] = categoryId;
      }
    }
    await _save(ShelfCategoriesState(state.categories, assignments));
  }
}

final shelfCategoriesProvider =
    StateNotifierProvider.family<
      ShelfCategoriesNotifier,
      ShelfCategoriesState,
      ShelfSource
    >((ref, source) {
      if (source != ShelfSource.weread) return ShelfCategoriesNotifier(source);
      final shelf = ref.watch(wereadShelfProvider).valueOrNull;
      return ShelfCategoriesNotifier(
        source,
        account: shelf == null
            ? null
            : ref.watch(wereadMobileClientProvider).connectedVid,
        remote: shelf?.archive == null
            ? null
            : ShelfCategoriesState.fromShelf(shelf!),
        books: shelf?.books.map((b) => 'weread:${b.bookId}').toSet(),
      );
    });

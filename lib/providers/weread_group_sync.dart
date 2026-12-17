import 'package:flutter/foundation.dart';

import '../services/weread/weread_api.dart';
import '../services/weread/weread_models.dart';
import 'shelf_categories_provider.dart';

enum GroupSyncError { changed, unsupported, unverified }

/// One confirmed review. Never retry writes, including when only the read-back failed.
class WereadGroupSync {
  WereadGroupSync(this.reviewed, this.local)
    : remote = ShelfCategoriesState.fromShelf(reviewed);

  final ShelfSyncResponse reviewed;
  final ShelfCategoriesState local;
  final ShelfCategoriesState remote;

  static Map<String, String> _names(ShelfCategoriesState state) => {
    for (final group in state.categories) group.id: group.name,
  };

  // Removing a subset from a group requires moving it to a temporary group,
  // then dissolving only that group while keeping its books.
  List<String> get _unassigned {
    final retained = _names(local);
    return [
      for (final entry in remote.assignments.entries)
        if (retained.containsKey(entry.value) &&
            !local.assignments.containsKey(entry.key))
          entry.key.substring('weread:'.length),
    ];
  }

  bool get needsTemporaryGroup => _unassigned.isNotEmpty;

  static int _id(String key) {
    final id = key.startsWith('archive:')
        ? int.tryParse(key.substring(8))
        : null;
    if (id == null || id <= 0 || key != 'archive:$id') {
      throw GroupSyncError.unsupported;
    }
    return id;
  }

  Set<String> _books(ShelfSyncResponse shelf) =>
      shelf.books.map((book) => 'weread:${book.bookId}').toSet();

  void _checkSnapshot(
    ShelfSyncResponse shelf,
    Map<String, String> names,
    Map<String, String> assignments,
    GroupSyncError mismatch,
  ) {
    final actual = ShelfCategoriesState.fromShelf(shelf);
    final groups = shelf.archive;
    if (groups == null ||
        !setEquals(_books(reviewed), _books(shelf)) ||
        !mapEquals(_names(actual), names) ||
        !mapEquals(actual.assignments, assignments)) {
      throw mismatch;
    }
    // A lossy read (e.g. duplicate membership) cannot authorize a write.
    if (groups.length != names.length ||
        groups.fold<int>(0, (sum, g) => sum + g.bookIds.length) !=
            assignments.length) {
      throw GroupSyncError.unsupported;
    }
    for (final group in groups) {
      final id = 'archive:${group.archiveId}';
      _id(id);
      if (group.hasOtherMembers &&
          (local.categories.every((c) => c.id != id || c.name != group.name) ||
              group.bookIds.any(
                (book) => local.assignments['weread:$book'] != id,
              ) ||
              local.assignments.entries.any(
                (e) => e.value == id && assignments[e.key] != id,
              ))) {
        throw GroupSyncError.unsupported;
      }
    }
  }

  Future<ShelfCategoriesState> submit(
    WereadApi api, {
    required bool Function() isCurrent,
  }) async {
    void guard() {
      if (!isCurrent()) throw GroupSyncError.changed;
    }

    final names = _names(remote);
    final assignments = Map.of(remote.assignments);
    final wanted = _names(local);
    final books = _books(reviewed);
    if (wanted.length != local.categories.length ||
        wanted.values.any((name) => name.trim().isEmpty) ||
        wanted.values.map((s) => s.toLowerCase()).toSet().length !=
            wanted.length ||
        wanted.keys.any(
          (k) => k.startsWith('archive:') && !names.containsKey(k),
        ) ||
        local.assignments.entries.any(
          (e) => !books.contains(e.key) || !wanted.containsKey(e.value),
        )) {
      throw GroupSyncError.unsupported;
    }
    _checkSnapshot(reviewed, names, assignments, GroupSyncError.changed);
    guard();
    final fresh = await api.shelfSync();
    _checkSnapshot(fresh, names, assignments, GroupSyncError.changed);
    final reserved = {
      ...reviewed.reservedArchiveIds,
      ...fresh.reservedArchiveIds,
      for (final key in names.keys) _id(key).toString(),
    };
    var next = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 90;
    String allocate() {
      while (!reserved.add(next.toString())) {
        next--;
      }
      return 'archive:${next--}';
    }

    final mapping = {
      for (final key in wanted.keys)
        key: names.containsKey(key) ? key : allocate(),
    };
    final target = {for (final e in wanted.entries) mapping[e.key]!: e.value};
    final members = <String, List<String>>{};
    for (final entry in local.assignments.entries) {
      final key = mapping[entry.value]!;
      (members[key] ??= []).add(entry.key.substring('weread:'.length));
    }

    var verified = fresh;
    Future<void> verify() async {
      for (final ms in [0, 400, 1000, 2200]) {
        if (ms > 0) await Future<void>.delayed(Duration(milliseconds: ms));
        guard();
        final snapshot = await api.shelfSync();
        try {
          _checkSnapshot(
            snapshot,
            names,
            assignments,
            GroupSyncError.unverified,
          );
          verified = snapshot;
          return;
        } on GroupSyncError catch (error) {
          if (error != GroupSyncError.unverified) rethrow;
        }
      }
      throw GroupSyncError.unverified;
    }

    Future<void> save(String key, String name, List<String> ids) async {
      guard();
      await api.saveShelfGroup(_id(key), name, ids);
      names[key] = name;
      for (final id in ids) {
        assignments['weread:$id'] = key;
      }
      await verify();
    }

    Future<void> dissolve(String key) async {
      guard();
      await api.dissolveShelfGroup(_id(key));
      names.remove(key);
      assignments.removeWhere((_, value) => value == key);
      await verify();
    }

    final unassigned = _unassigned;
    if (unassigned.isNotEmpty) {
      final temp = allocate();
      final name = 'Olib-${_id(temp)}';
      if (names.containsValue(name) || wanted.containsValue(name)) {
        throw GroupSyncError.unsupported;
      }
      await save(temp, name, unassigned);
      await dissolve(temp);
    }
    // /shelf/archive adds to the target and removes from the previous group.
    // Move first, then dissolve obsolete groups with removeBooks: 0.
    for (final entry in target.entries) {
      final key = entry.key;
      final ids = members[key] ?? <String>[];
      final added = ids
          .where((id) => assignments['weread:$id'] != key)
          .toList();
      if (names[key] != entry.value || added.isNotEmpty) {
        await save(key, entry.value, added.isEmpty ? ids : added);
      }
    }
    for (final key in names.keys.toSet().difference(target.keys.toSet())) {
      await dissolve(key);
    }
    guard();
    _checkSnapshot(verified, target, {
      for (final e in local.assignments.entries) e.key: mapping[e.value]!,
    }, GroupSyncError.unverified);
    return ShelfCategoriesState.fromShelf(verified);
  }
}

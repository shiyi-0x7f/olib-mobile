import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:olib_mobile/providers/shelf_categories_provider.dart';
import 'package:olib_mobile/providers/weread_group_sync.dart';
import 'package:olib_mobile/services/weread/weread_api.dart';
import 'package:olib_mobile/services/weread/weread_mobile_client.dart';
import 'package:olib_mobile/services/weread/weread_models.dart';

const a = ShelfCategory(id: 'archive:10', name: 'A');
const b = ShelfCategory(id: 'archive:20', name: 'B');
const combined = ShelfCategoriesState(
  [a, b],
  {
    'weread:1': 'archive:20',
    'weread:2': 'archive:20',
    'weread:3': 'archive:20',
  },
);

/// Simulate the additive archive behavior observed by weread-groups-live.mjs.
class _Client extends WereadMobileClient {
  final names = {10: 'A', 20: 'B'};
  final members = {'1': 10, '2': 10, '3': 20};
  final writes = <Map<String, dynamic>>[];
  int reads = 0;
  bool ignoreWrites = false;
  bool mixed = false;
  int succ = 1;

  Map<String, dynamic> get data => {
    'books': [
      for (final id in ['1', '2', '3']) {'bookId': id, 'title': id},
    ],
    'archive': [
      for (final entry in names.entries)
        {
          'archiveId': entry.key,
          'name': entry.value,
          'bookIds': [
            for (final m in members.entries)
              if (m.value == entry.key) m.key,
          ],
          if (mixed && entry.key == 10) 'lectureBookIds': ['other'],
        },
      {
        'archiveId': 30,
        'name': 'deleted',
        'removed': 1,
        'bookIds': ['1'],
      },
    ],
    'removedArchive': [40],
  };
  ShelfSyncResponse get shelf => ShelfSyncResponse.fromJson(data);
  @override
  Future<Map<String, dynamic>> call(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    bool replayable = false,
    CancelToken? cancelToken,
  }) async {
    if (method == 'GET') {
      expect(path, '/shelf/sync');
      reads++;
      return data;
    }
    expect(method, 'POST');
    expect(replayable, isFalse);
    writes.add(body!);
    final id = body['archiveId'] as int;
    expect(id, greaterThan(0));
    if (!ignoreWrites && succ == 1) {
      if (path == '/shelf/archive') {
        expect(body['lectureBookIds'], isEmpty);
        expect(body['albumIds'], isEmpty);
        names[id] = body['name'] as String;
        for (final book in body['bookIds'] as List<String>) {
          members[book] = id;
        }
      } else {
        expect(path, '/shelf/deleteArchive');
        expect(body['removeBooks'], 0);
        names.remove(id);
        members.removeWhere((_, value) => value == id);
      }
    }
    return {'succ': succ};
  }
}

void main() {
  late _Client client;
  late WereadApi api;
  setUp(() {
    client = _Client();
    api = WereadApi(client);
  });
  Future<ShelfCategoriesState> sync(ShelfCategoriesState local) =>
      WereadGroupSync(client.shelf, local).submit(api, isCurrent: () => true);

  test(
    'one batch cross-group write preserves the original target and empty source',
    () async {
      expect(
        client.shelf.reservedArchiveIds,
        containsAll(['10', '20', '30', '40']),
      );
      final verified = await sync(combined);
      expect(client.writes.single['bookIds'], ['1', '2']);
      expect(client.writes.single['archiveId'], 20);
      expect(client.reads, 2);
      expect(verified.assignments, combined.assignments);
      expect(verified.categories.length, 2);
    },
  );

  test(
    'new group and rename preserve membership before dissolving obsolete group',
    () async {
      final verified = await sync(
        const ShelfCategoriesState(
          [
            ShelfCategory(id: 'new', name: 'C'),
            ShelfCategory(id: 'archive:20', name: 'Renamed'),
          ],
          {'weread:1': 'new', 'weread:2': 'new', 'weread:3': 'archive:20'},
        ),
      );
      expect(client.writes.first['bookIds'], ['1', '2']);
      expect(
        verified.assignments['weread:1'],
        'archive:${client.writes.first['archiveId']}',
      );
      expect(client.writes[1]['name'], 'Renamed');
      expect(client.writes[1]['bookIds'], ['3']);
      expect(client.writes.last, {'archiveId': 10, 'removeBooks': 0});
      expect(client.reads, 4);
    },
  );

  test(
    'ungrouping a subset dissolves only the verified temporary group',
    () async {
      const local = ShelfCategoriesState(
        [a, b],
        {'weread:2': 'archive:10', 'weread:3': 'archive:20'},
      );
      expect(WereadGroupSync(client.shelf, local).needsTemporaryGroup, isTrue);
      final verified = await sync(local);
      expect(client.writes.first['bookIds'], ['1']);
      expect(client.writes.last, {
        'archiveId': client.writes.first['archiveId'],
        'removeBooks': 0,
      });
      expect(verified.assignments, local.assignments);
      expect(client.names, {10: 'A', 20: 'B'});
    },
  );

  test('stale review and mixed media stop before writing', () async {
    final review = WereadGroupSync(client.shelf, combined);
    client.names[10] = 'Elsewhere';
    await expectLater(
      review.submit(api, isCurrent: () => true),
      throwsA(GroupSyncError.changed),
    );
    client.mixed = true;
    await expectLater(sync(combined), throwsA(GroupSyncError.unsupported));
    expect(client.writes, isEmpty);
  });

  test(
    'account switch during a multi-step operation stops before dissolve',
    () async {
      const local = ShelfCategoriesState(
        [b],
        {
          'weread:1': 'archive:20',
          'weread:2': 'archive:20',
          'weread:3': 'archive:20',
        },
      );
      final review = WereadGroupSync(client.shelf, local);
      await expectLater(
        review.submit(api, isCurrent: () => client.reads < 2),
        throwsA(GroupSyncError.changed),
      );
      expect(client.writes.length, 1);
      expect(client.names.containsKey(10), isTrue);
    },
  );

  test('application rejection is not replayed', () async {
    client.succ = 0;
    await expectLater(sync(combined), throwsA(isA<WereadMobileException>()));
    expect(client.writes.length, 1);
  });

  test('succ 1 without a matching snapshot retries only reads', () async {
    client.ignoreWrites = true;
    await expectLater(sync(combined), throwsA(GroupSyncError.unverified));
    expect(client.writes.length, 1);
    expect(client.reads, 5);
  });
}

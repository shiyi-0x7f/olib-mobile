import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:olib_mobile/services/download_permissions.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const files = Permission.manageExternalStorage;
  const notifications = Permission.notification;
  final granted = <Permission>{};
  final requests = <Permission>[];
  late DownloadPermissions permissions;
  int? sdk;
  var confirmations = 0;
  Future<void> Function(Permission)? onRequest;

  Future<void> launch({bool proceed = true}) =>
      permissions.requestOnFirstLaunch(
        confirmFileAccess: () async {
          confirmations++;
          return proceed;
        },
      );

  setUp(() async {
    await Hive.openBox('settings', bytes: Uint8List(0));
    sdk = 33;
    permissions = DownloadPermissions(androidSdk: () async => sdk);
    granted.clear();
    requests.clear();
    confirmations = 0;
    onRequest = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'checkPermissionStatus') {
        return granted.contains(Permission.byValue(call.arguments)) ? 1 : 0;
      }
      if (call.method == 'requestPermissions') {
        final permission = Permission.byValue(call.arguments.single);
        requests.add(permission);
        await onRequest?.call(permission);
        return {permission.value: granted.contains(permission) ? 1 : 0};
      }
      throw UnsupportedError(call.method);
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    await Hive.close();
  });

  test(
    'Android 13 waits for settings and tolerates denied notifications',
    () async {
      final opened = Completer<void>();
      final returned = Completer<void>();
      onRequest = (permission) async {
        if (permission == files) {
          opened.complete();
          await returned.future;
          granted.add(files);
        }
      };
      final firstLaunch = launch();
      await opened.future;
      expect(requests, [files]);
      returned.complete();
      await firstLaunch;
      await launch();
      await permissions.ensureStorageForDownload();
      expect(confirmations, 1);
      expect(requests, [files, notifications]);
    },
  );

  test('skip once, then request only file access on download', () async {
    await launch(proceed: false);
    await launch();
    expect(confirmations, 1);
    expect(requests, isEmpty);
    onRequest = (permission) async => granted.add(permission);
    await permissions.ensureStorageForDownload();
    expect(requests, [files]);
  });

  test('upgrade requests only missing notification permission', () async {
    granted.add(files);
    await launch();
    await launch();
    expect(confirmations, 0);
    expect(requests, [notifications]);
  });

  test('denial does not block startup or repeat on relaunch', () async {
    sdk = 30;
    await launch();
    await launch();
    expect(confirmations, 1);
    expect(requests, [files]);
    await expectLater(permissions.ensureStorageForDownload(), throwsException);
    expect(requests, [files, files]);
  });

  test(
    'rechecks revoked storage even after fully authorized startup',
    () async {
      granted.addAll([files, notifications]);
      await launch();
      expect(confirmations, 0);
      expect(requests, isEmpty);
      granted.remove(files);
      await launch();
      expect(requests, isEmpty);
      await expectLater(
        permissions.ensureStorageForDownload(),
        throwsException,
      );
      expect(requests, [files]);
    },
  );

  test('Android 10 requests regular storage only', () async {
    sdk = 29;
    await launch();
    expect(confirmations, 0);
    expect(requests, [Permission.storage]);
  });

  test('other platforms and Android before API 23 do not prompt', () async {
    for (final version in [null, 22]) {
      sdk = version;
      await launch();
      await permissions.ensureStorageForDownload();
    }
    expect(confirmations, 0);
    expect(requests, isEmpty);
  });

  test('plugin errors do not interrupt startup', () async {
    onRequest = (_) async => throw PlatformException(code: 'unavailable');
    await launch();
    expect(requests, [files]);
  });
}

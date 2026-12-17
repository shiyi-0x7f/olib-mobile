import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import 'hive_service.dart';

Future<int?> _androidSdk() async {
  if (kIsWeb || !Platform.isAndroid) return null;
  return (await DeviceInfoPlugin().androidInfo).version.sdkInt;
}

class DownloadPermissions {
  const DownloadPermissions({this.androidSdk = _androidSdk});

  final Future<int?> Function() androidSdk;
  static const _promptedKey = 'download_permissions_prompted';

  static Permission _storage(int sdk) =>
      sdk >= 30 ? Permission.manageExternalStorage : Permission.storage;

  /// 只记录是否已引导。实际权限随时可能被系统或用户撤回。
  Future<void> requestOnFirstLaunch({
    required Future<bool> Function() confirmFileAccess,
  }) async {
    try {
      final settings = HiveService.settingsBox;
      if (settings.get(_promptedKey) == true) return;
      final sdk = await androidSdk();
      if (sdk == null || sdk < 23) return;

      final storage = _storage(sdk);
      final needsStorage = !await storage.isGranted;
      // 跳转系统设置时进程可能被回收，提前记录，避免返回时重复引导。
      final proceed = !needsStorage || sdk < 30 || await confirmFileAccess();
      await settings.put(_promptedKey, true);
      if (!proceed) return;

      // permission_handler 同时只能处理一个系统请求。
      if (needsStorage) await storage.request();
      if (sdk >= 33 && !await Permission.notification.isGranted) {
        await Permission.notification.request();
      }
    } catch (error) {
      // 权限插件异常不应阻止登录、搜索和阅读。
      debugPrint('Startup download permissions failed: ${error.runtimeType}');
    }
  }

  Future<void> ensureStorageForDownload() async {
    final sdk = await androidSdk();
    if (sdk == null || sdk < 23) return;
    final storage = _storage(sdk);
    if (await storage.isGranted || (await storage.request()).isGranted) return;
    throw Exception(sdk >= 30 ? '需要文件访问权限才能下载。请在设置中授予权限。' : '需要存储权限才能下载。');
  }
}

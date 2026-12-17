import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../constants/search_filters.dart';

/// Public Android storage belongs to the active profile, not necessarily user 0.
Future<Directory?> publicDownloadDirectory() async {
  if (!Platform.isAndroid) return null;
  final external = await getExternalStorageDirectory();
  if (external == null) return null;
  final marker = external.path.indexOf('/Android/');
  if (marker <= 0) return null;
  return Directory('${external.path.substring(0, marker)}/Download/Olib');
}

/// Only Olib's final file names can be matched to a download ID after reinstall.
/// Never traverse subdirectories, follow links or trust paths from shared files.
final _managedName = RegExp(r'^([^.].*) - ([1-9][0-9]*)\.([a-zA-Z0-9]{1,10})$');

Future<Map<String, Map<String, Object?>>> discoverDownloads(
  Directory directory, {
  required Set<String> knownIds,
  required Set<String> knownPaths,
  required List<String> localFormats,
}) async {
  final found = <String, Map<String, Object?>>{};
  if (await FileSystemEntity.type(directory.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    return found;
  }
  await for (final entity in directory.list(followLinks: false)) {
    if (entity is! File || knownPaths.contains(entity.path)) continue;
    final match = _managedName.firstMatch(entity.uri.pathSegments.last);
    if (match == null) continue;
    final id = match[2]!;
    final ext = match[3]!.toLowerCase();
    if (knownIds.contains(id) ||
        int.tryParse(id) == null ||
        (!localFormats.contains(ext) && searchExtensions[ext] == null)) {
      continue;
    }
    final stat = await entity.stat();
    if (stat.type != FileSystemEntityType.file || stat.size <= 0) continue;
    final date = stat.modified.toIso8601String();
    final previous = found[id];
    if (previous != null &&
        (previous['downloadTime'] as String).compareTo(date) >= 0) {
      continue;
    }
    found[id] = {
      'title': match[1]!,
      'filePath': entity.path,
      'extension': ext,
      'downloadTime': date,
      'onLocalShelf': false,
    };
  }
  return found;
}

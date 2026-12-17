import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import '../l10n/app_localizations.dart';
import '../services/download_background_service.dart';
import '../services/download_permissions.dart';
import '../services/download_recovery.dart';
import '../services/storage_service.dart';
import '../utils/download_speed.dart';
import '../utils/safe_filename.dart';
import 'auth_provider.dart';
import 'settings_provider.dart';
import 'zlibrary_provider.dart';

enum DownloadStatus { pending, downloading, completed, error, cancelled }

class DownloadTask {
  final String id;
  final Book book;
  final double progress;
  final DownloadStatus status;
  final String? filePath;
  final String? error;
  final DateTime? downloadedAt;
  final int? fileSize;
  final bool needsFreshLink;
  final bool missingFile;
  final bool onLocalShelf;
  bool get active =>
      status == DownloadStatus.downloading || status == DownloadStatus.pending;

  /// 用户自己 Z 站账号当日下载次数已用尽导致的失败。
  final bool quotaExceeded;

  /// Z 站账号会话不可用（未登录或当前线路连不上）导致的失败。
  final bool sessionUnavailable;

  /// 网络超时 / 连接中断（已自动重试过）导致的失败。
  final bool networkError;

  /// 下载中实时数据：已接收字节、总字节（未知为 null）、速度（字节/秒）。
  final int receivedBytes;
  final int? totalBytes;
  final int speed;

  bool get canRetry =>
      (status == DownloadStatus.error || status == DownloadStatus.cancelled) &&
      !needsFreshLink &&
      !missingFile &&
      book.id > 0 &&
      (book.hash?.isNotEmpty ?? false);

  const DownloadTask({
    required this.id,
    required this.book,
    this.progress = 0.0,
    this.status = DownloadStatus.pending,
    this.filePath,
    this.error,
    this.downloadedAt,
    this.fileSize,
    this.needsFreshLink = false,
    this.missingFile = false,
    this.onLocalShelf = false,
    this.quotaExceeded = false,
    this.sessionUnavailable = false,
    this.networkError = false,
    this.receivedBytes = 0,
    this.totalBytes,
    this.speed = 0,
  });

  DownloadTask copyWith({
    String? id,
    Book? book,
    double? progress,
    DownloadStatus? status,
    String? filePath,
    String? error,
    DateTime? downloadedAt,
    int? fileSize,
    bool? needsFreshLink,
    bool? missingFile,
    bool? onLocalShelf,
    bool? quotaExceeded,
    bool? sessionUnavailable,
    bool? networkError,
    int? receivedBytes,
    int? totalBytes,
    int? speed,
  }) {
    return DownloadTask(
      id: id ?? this.id,
      book: book ?? this.book,
      progress: progress ?? this.progress,
      status: status ?? this.status,
      filePath: filePath ?? this.filePath,
      error: error ?? this.error,
      downloadedAt: downloadedAt ?? this.downloadedAt,
      fileSize: fileSize ?? this.fileSize,
      needsFreshLink: needsFreshLink ?? this.needsFreshLink,
      missingFile: missingFile ?? this.missingFile,
      onLocalShelf: onLocalShelf ?? this.onLocalShelf,
      quotaExceeded: quotaExceeded ?? this.quotaExceeded,
      sessionUnavailable: sessionUnavailable ?? this.sessionUnavailable,
      networkError: networkError ?? this.networkError,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      speed: speed ?? this.speed,
    );
  }
}

/// Z 站账号会话不可用（未登录 / 线路不通），下载无法开始。
class DownloadSessionUnavailableException implements Exception {
  const DownloadSessionUnavailableException();

  @override
  String toString() => 'Account session unavailable';
}

/// 超时 / 连接中断这类可重试的传输层错误。
bool _isTransientNetworkError(Object e) =>
    e is DioException &&
    (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError);

class DownloadNotifier extends StateNotifier<List<DownloadTask>> {
  final ZLibraryApi _api;
  final StorageService _storage;
  final Future<bool> Function() _ensureSession;
  final Map<String, CancelToken> _cancelTokens = {};
  late final Future<void> ready;

  /// 下载服务器卡住时自动重新取链重下的次数（不支持断点续传，只能整本重下）。
  static const _transientRetries = 1;

  final Directory? _documents;
  final Future<Directory?> Function() _publicDirectory;
  Future<void>? _verification;
  final _importing = <String>{};

  DownloadNotifier(
    this._api,
    this._storage,
    this._ensureSession, {
    Directory? documents,
    Future<Directory?> Function() publicDirectory = publicDownloadDirectory,
  }) : _documents = documents,
       _publicDirectory = publicDirectory,
       super([]) {
    // Load persisted download history on initialization
    ready = _initialize();
  }

  Future<void> _initialize() async {
    await _restorePublicDownloads();
    if (mounted) await _loadDownloadHistory();
  }

  Future<bool> _restorePublicDownloads({bool reportErrors = false}) async {
    try {
      final directory = await _publicDirectory();
      if (!mounted) return false;
      if (directory == null) {
        if (reportErrors && Platform.isAndroid) {
          throw const FileSystemException('Download/Olib unavailable');
        }
        return false;
      }
      final history = await _storage.getDownloadHistory();
      if (!mounted) return false;
      final found = await discoverDownloads(
        directory,
        knownIds: {...history.keys, for (final task in state) task.id},
        knownPaths: {
          for (final record in history.values.whereType<Map>())
            if (record['filePath'] is String) record['filePath'] as String,
        },
        localFormats: localFormats,
      );
      if (!mounted || found.isEmpty) return false;
      await _storage.restoreDownloads(found);
      return true;
    } catch (error) {
      // Access can be granted later. Keep existing records and retry on refresh.
      if (reportErrors) rethrow;
      debugPrint('Download recovery unavailable: ${error.runtimeType}');
      return false;
    }
  }

  /// Load completed downloads from storage on app startup
  Future<void> _loadDownloadHistory() async {
    try {
      final history = await _storage.getDownloadHistory();
      final List<DownloadTask> loadedTasks = [];
      Directory? imports;

      for (final entry in history.entries) {
        final bookId = entry.key;
        final data = entry.value as Map<String, dynamic>;

        var filePath = data['filePath'] as String?;
        // iOS may move the application container between launches.
        if (filePath != null && bookId.startsWith('-')) {
          final name = File(filePath).uri.pathSegments.last;
          imports ??= await _importDirectory();
          filePath = '${imports.path}/$name';
        } else if (filePath != null && Platform.isIOS) {
          final root = _documents ?? await getApplicationDocumentsDirectory();
          filePath = '${root.path}/${File(filePath).uri.pathSegments.last}';
        }

        if (filePath != null) {
          final stat = await FileStat.stat(filePath);
          final fileExists =
              stat.type == FileSystemEntityType.file && stat.size > 0;

          // Create a minimal Book object from stored data
          final book = Book(
            id: int.tryParse(bookId) ?? 0,
            title: data['title'] as String? ?? 'Unknown',
            author: data['author'] as String?,
            cover: data['cover'] as String?,
            extension: filePath.contains('.')
                ? filePath.split('.').last.toLowerCase()
                : data['extension'] as String?,
          );

          loadedTasks.add(
            DownloadTask(
              id: bookId,
              book: book,
              progress: 1.0,
              status: fileExists
                  ? DownloadStatus.completed
                  : DownloadStatus.error,
              filePath: filePath,
              error: fileExists ? null : 'File not found',
              downloadedAt: DateTime.tryParse(
                data['downloadTime']?.toString() ?? '',
              ),
              fileSize: fileExists ? stat.size : null,
              missingFile: !fileExists,
              onLocalShelf: data['onLocalShelf'] == true,
            ),
          );
        }
      }

      // Update state with loaded tasks
      if (mounted && loadedTasks.isNotEmpty) {
        final activeIds = state.map((t) => t.id).toSet();
        state = [
          ...state,
          ...loadedTasks.where((t) => !activeIds.contains(t.id)),
        ];
      }
    } catch (e) {
      // History failure should not break new downloads.
      debugPrint('Could not load download history: ${e.runtimeType}');
    }
  }

  /// 下载保存目录（各平台统一入口，下载与「文件已存在」判断共用）。
  Future<String> _resolveSaveDir() async {
    if (Platform.isAndroid) {
      final directory = await _publicDirectory();
      if (directory == null) {
        throw const FileSystemException('Download/Olib unavailable');
      }
      // App-specific storage would silently lose these downloads on uninstall.
      return (await directory.create(recursive: true)).path;
    }
    if (Platform.isIOS) return (await getApplicationDocumentsDirectory()).path;

    final customPath = await _storage.getDownloadPath();
    if (customPath != null && customPath.isNotEmpty) {
      final dir = Directory(customPath);
      if (!await dir.exists()) await dir.create(recursive: true);
      return customPath;
    }
    return (await getApplicationDocumentsDirectory()).path;
  }

  /// Check if file already exists for a book
  /// Returns the file path if exists, null otherwise
  Future<String?> checkFileExists(Book book) async {
    await ready;
    // First check download history
    final historyPath = await _storage.getDownloadedFilePath(
      book.id.toString(),
    );
    if (historyPath != null) {
      final file = File(historyPath);
      if (await file.exists() && await file.length() > 0) {
        return historyPath;
      }
    }

    // Also check if file exists in download directory (may have been downloaded elsewhere)
    final savePath = await _buildSavePath(book);
    if (savePath != null) {
      final file = File(savePath);
      if (await file.exists() && await file.length() > 0) {
        return savePath;
      }
    }

    return null;
  }

  /// Build a safe filename for a book
  String _buildSafeFileName(Book book) {
    String safeTitle = sanitizeFileStem(book.title);

    if (safeTitle.isEmpty) {
      safeTitle = 'book_${book.id}';
      if (book.author != null && book.author!.isNotEmpty) {
        final safeAuthor = sanitizeFileStem(book.author!);
        if (safeAuthor.isNotEmpty) {
          safeTitle = '$safeAuthor - $safeTitle';
        }
      }
    }

    final cleanExtension = sanitizeExtension(book.extension ?? 'epub');
    final ext = cleanExtension.isEmpty ? 'epub' : cleanExtension;
    return '$safeTitle - ${book.id}.$ext';
  }

  /// 进度回调：同步更新进度、已收字节与速度；每次下载尝试新建一个计速器。
  /// 总大小未知（-1）时只更新字节与速度，进度条保持不确定态。
  ProgressCallback _progressHandler(String id) {
    final meter = DownloadSpeedMeter();
    return (received, total) {
      final speed = meter.sample(received);
      final known = total > 0;
      _updateTask(
        id,
        (t) => t.copyWith(
          progress: known ? received / total : null,
          receivedBytes: received,
          totalBytes: known ? total : null,
          speed: speed,
        ),
      );
    };
  }

  /// Build save path for a book (for non-MediaStore platforms)
  Future<String?> _buildSavePath(Book book) async {
    try {
      final baseDir = await _resolveSaveDir();
      return '$baseDir/${_buildSafeFileName(book)}';
    } catch (e) {
      return null;
    }
  }

  Future<Directory> _importDirectory() async {
    final root = _documents ?? await getApplicationDocumentsDirectory();
    return Directory('${root.path}/olib-imports');
  }

  static const localFormats = [
    'epub',
    'pdf',
    'txt',
    'chm',
    'mobi',
    'azw',
    'azw3',
    'fb2',
    'md',
    'markdown',
    'html',
    'htm',
    'rtf',
    'doc',
    'docx',
    'odt',
  ];

  static String? localTitle(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 ||
        !localFormats.contains(name.substring(dot + 1).toLowerCase())) {
      return null;
    }
    final title = name.substring(0, dot).trim();
    return sanitizeFileStem(title).isEmpty ? null : title;
  }

  /// Negative IDs are private to this device. Only the managed copy is registered.
  Future<DownloadTask?> importLocalFile(File source, String name) async {
    await ready;
    final title = localTitle(name);
    if (title == null) throw const FormatException('Unsupported book');
    final ext = name.split('.').last.toLowerCase();
    final key = '$title.$ext'.toLowerCase();
    if (state.any(
          (t) =>
              t.status == DownloadStatus.completed &&
              '${t.book.title}.${t.book.extension}'.toLowerCase() == key,
        ) ||
        !_importing.add(key)) {
      return null;
    }
    try {
      final size = await source.length();
      if (size == 0) throw const FormatException('Empty book');
      final dir = await (await _importDirectory()).create(recursive: true);
      var id = -DateTime.now().microsecondsSinceEpoch;
      while (state.any((t) => t.book.id == id)) {
        id--;
      }
      final copy = File('${dir.path}/${sanitizeFileStem(title)}$id.$ext');
      await copy.create(exclusive: true);
      try {
        await source.copy(copy.path);
        if (await copy.length() != size) {
          throw const FileSystemException('Incomplete copy');
        }
        await _storage.addToDownloadHistory(
          '$id',
          title,
          null,
          copy.path,
          extension: ext,
          onLocalShelf: true,
        );
      } catch (error) {
        if (await copy.exists()) await copy.delete();
        rethrow;
      }
      final task = DownloadTask(
        id: '$id',
        book: Book(id: id, title: title, extension: ext),
        status: DownloadStatus.completed,
        progress: 1,
        filePath: copy.path,
        fileSize: size,
        downloadedAt: DateTime.now(),
        onLocalShelf: true,
      );
      if (mounted) _updateOrAddTask(task);
      return task;
    } finally {
      _importing.remove(key);
    }
  }

  Future<void> setLocalShelf(Set<String> ids, bool value) async {
    await ready;
    await _storage.setLocalShelf(ids, value);
    if (mounted) {
      state = [
        for (final task in state)
          ids.contains(task.id) ? task.copyWith(onLocalShelf: value) : task,
      ];
    }
  }

  /// Start a download.
  ///
  /// 默认走 ZLibraryApi（用户自己账号查 URL + 下载）。
  /// [presetUrl] 传入时跳过 URL 获取，直接用此 URL 下文件 —
  /// 用于 AI 寻书结果走 backend 拿到的签名 URL，不消耗用户自己的 z站
  /// 配额（但消耗已在 backend 端记账的免费下载配额）。
  Future<void> startDownload(Book book, {String? presetUrl}) async {
    await ready;
    final id = book.id.toString();
    final onShelf = state.any((t) => t.id == id && t.onLocalShelf);

    // Check if already downloading
    if (state.any(
      (t) =>
          t.id == id &&
          (t.status == DownloadStatus.downloading ||
              t.status == DownloadStatus.pending),
    )) {
      return;
    }

    // Add or update task to pending
    final cancelToken = CancelToken();
    _cancelTokens[id] = cancelToken;
    _updateOrAddTask(
      DownloadTask(
        id: id,
        book: book,
        status: DownloadStatus.pending,
        needsFreshLink: presetUrl != null,
        onLocalShelf: onShelf,
      ),
    );

    String? temporaryPath;
    try {
      await const DownloadPermissions().ensureStorageForDownload();

      final finalPath =
          '${await _resolveSaveDir()}/${_buildSafeFileName(book)}';

      if (cancelToken.isCancelled) return;

      temporaryPath =
          '$finalPath.${DateTime.now().microsecondsSinceEpoch}.part';

      // Update to downloading
      _updateTask(
        id,
        (t) => t.copyWith(
          status: DownloadStatus.downloading,
          progress: 0.0,
          receivedBytes: 0,
          speed: 0,
        ),
      );

      // Write to a task-specific temporary file so cancellation never leaves
      // a partial book under its final name.
      final existing = await FileStat.stat(finalPath);
      final alreadyExists =
          existing.type == FileSystemEntityType.file && existing.size > 0;
      if (!alreadyExists && presetUrl != null) {
        // AI 寻书路径：backend 已签发 URL，直接 stream 到本地
        // 用独立 Dio，不带 z站 cookie / auth
        final dio = Dio();
        await dio.download(
          presetUrl,
          temporaryPath,
          onReceiveProgress: _progressHandler(id),
          cancelToken: cancelToken,
        );
      } else if (!alreadyExists) {
        // 默认路径：用户自己 z站 账号查 URL + 下载
        if (!await _ensureSession()) {
          throw const DownloadSessionUnavailableException();
        }
        try {
          for (var attempt = 0; ; attempt++) {
            try {
              final hash = book.hash;
              if (hash == null || hash.isEmpty) {
                throw StateError('Missing book hash');
              }
              await _api.downloadBook(
                book.id.toString(),
                hash,
                temporaryPath,
                onProgress: _progressHandler(id),
                cancelToken: cancelToken,
              );
              break;
            } catch (e) {
              if (cancelToken.isCancelled ||
                  attempt >= _transientRetries ||
                  !_isTransientNetworkError(e)) {
                rethrow;
              }
              // 下载服务器卡住：重新取链整本重下
              _updateTask(
                id,
                (t) => t.copyWith(progress: 0.0, receivedBytes: 0, speed: 0),
              );
            }
          }
        } on DownloadLimitReachedException {
          rethrow;
        } catch (e) {
          // Z 站额度用尽的返回形态不稳定，失败后再查一次资料兜底识别
          if (!cancelToken.isCancelled && await _isOwnQuotaExhausted()) {
            throw DownloadLimitReachedException();
          }
          rethrow;
        }
      }

      if (cancelToken.isCancelled) return;
      if (identical(_cancelTokens[id], cancelToken)) _cancelTokens.remove(id);

      if (await File(temporaryPath).exists()) {
        await File(temporaryPath).rename(finalPath);
      }

      final completedAt = DateTime.now();
      final fileSize = await File(finalPath).length();
      // Save to download history (with cover and extension for persistence)
      await _storage.addToDownloadHistory(
        book.id.toString(),
        book.title,
        book.author,
        finalPath,
        cover: book.cover,
        extension: book.extension,
        onLocalShelf: onShelf,
      );
      _updateTask(
        id,
        (t) => t.copyWith(
          status: DownloadStatus.completed,
          progress: 1.0,
          filePath: finalPath,
          downloadedAt: completedAt,
          fileSize: fileSize,
        ),
      );
    } on DownloadLimitReachedException catch (e) {
      if (!cancelToken.isCancelled) {
        _updateTask(
          id,
          (t) => t.copyWith(
            status: DownloadStatus.error,
            error: e.toString(),
            quotaExceeded: true,
          ),
        );
      }
    } on DownloadSessionUnavailableException catch (e) {
      _updateTask(
        id,
        (t) => t.copyWith(
          status: DownloadStatus.error,
          error: e.toString(),
          sessionUnavailable: true,
        ),
      );
    } catch (e) {
      if (!cancelToken.isCancelled) {
        _updateTask(
          id,
          (t) => t.copyWith(
            status: DownloadStatus.error,
            error: e.toString(),
            networkError: _isTransientNetworkError(e),
          ),
        );
      }
    } finally {
      if (temporaryPath != null) {
        final partial = File(temporaryPath);
        try {
          if (await partial.exists()) await partial.delete();
        } catch (error) {
          debugPrint('Could not remove partial download: ${error.runtimeType}');
        }
      }
      if (identical(_cancelTokens[id], cancelToken)) _cancelTokens.remove(id);
    }
  }

  Future<bool> _isOwnQuotaExhausted() async {
    try {
      final profile = await _api.getProfile();
      return profile.success &&
          profile.data != null &&
          profile.data!.downloadsLeft <= 0;
    } catch (e) {
      debugPrint('Could not check download quota: ${e.runtimeType}');
      return false;
    }
  }

  /// Cancel a download
  void cancelDownload(String id) {
    final token = _cancelTokens[id];
    if (token == null) return;
    token.cancel();
    _updateTask(id, (t) => t.copyWith(status: DownloadStatus.cancelled));
  }

  Future<void> restoreDownloads() async {
    await const DownloadPermissions().ensureStorageForDownload();
    await ready;
    if (!mounted) return;
    await _verifyLocalFiles(reportErrors: true);
  }

  Future<void> verifyLocalFiles() {
    return _verification ??= _verifyLocalFiles().whenComplete(() {
      _verification = null;
    });
  }

  Future<void> _verifyLocalFiles({bool reportErrors = false}) async {
    await ready;
    if (!mounted) return;
    if (await _restorePublicDownloads(reportErrors: reportErrors) && mounted) {
      await _loadDownloadHistory();
    }
    if (!mounted) return;
    for (final task in state) {
      if (task.status != DownloadStatus.completed && !task.missingFile) {
        continue;
      }
      final path = task.filePath;
      if (path == null) continue;
      final stat = await FileStat.stat(path);
      final exists = stat.type == FileSystemEntityType.file && stat.size > 0;
      if (!mounted) return;
      if (exists == task.missingFile ||
          (exists && task.fileSize != stat.size)) {
        final size = exists ? stat.size : null;
        _updateTask(
          task.id,
          (current) => identical(current, task)
              ? task.copyWith(
                  missingFile: !exists,
                  status: exists
                      ? DownloadStatus.completed
                      : DownloadStatus.error,
                  fileSize: size,
                )
              : current,
        );
      }
    }
  }

  void markMissingFile(String id) {
    _updateTask(
      id,
      (task) => task.copyWith(
        status: DownloadStatus.error,
        missingFile: true,
        error: 'File not found',
      ),
    );
  }

  /// Remove task and delete file
  Future<void> removeTask(String id) async {
    cancelDownload(id);
    final task = state.firstWhere(
      (t) => t.id == id,
      orElse: () => throw Exception("Task not found"),
    );

    // Delete file if exists
    if (task.filePath != null) {
      final file = File(task.filePath!);
      if (await file.exists()) {
        await file.delete();
      }
    }

    // Remove from persistent storage
    await _storage.removeFromDownloadHistory(id);

    // Remove from state
    state = state.where((t) => t.id != id).toList();
  }

  void _updateOrAddTask(DownloadTask task) {
    if (state.any((t) => t.id == task.id)) {
      state = state.map((t) => t.id == task.id ? task : t).toList();
    } else {
      state = [...state, task];
    }
  }

  void _updateTask(String id, DownloadTask Function(DownloadTask) updater) {
    state = state.map((t) {
      if (t.id == id) {
        return updater(t);
      }
      return t;
    }).toList();
  }
}

final downloadProvider =
    StateNotifierProvider<DownloadNotifier, List<DownloadTask>>((ref) {
      final api = ref.watch(zlibraryApiProvider);
      final storage = ref.watch(storageServiceProvider);
      final notifier = DownloadNotifier(
        api,
        storage,
        () => ref.read(authProvider.notifier).ensureSession(),
      );

      // Android：下载进行中挂前台服务通知，切后台继续下载
      final background = DownloadBackgroundService(
        (key) => AppLocalizations(
          ref.read(localeProvider) ?? PlatformDispatcher.instance.locale,
        ).get(key),
      );
      final removeListener = notifier.addListener(
        background.sync,
        fireImmediately: false,
      );
      ref.onDispose(() {
        removeListener();
        background.stop();
      });
      return notifier;
    });

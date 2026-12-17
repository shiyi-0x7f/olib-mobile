import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:open_filex/open_filex.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../providers/download_provider.dart';
import '../../routes/app_navigator.dart';
import '../../routes/app_routes.dart';
import '../../screens/book_detail/widgets/download_quota_dialog.dart';
import '../../services/update_service.dart';
import '../library_dialog.dart';
import '../app_toast.dart';
import '../domain_selector.dart';
import '../update_dialog.dart';

/// z站 书籍下载的统一流程（详情页底栏与搜索结果行内下载共用）。
///
/// 依次处理：强制更新拦截 → 已下载则打开 → 本地已存在询问 → 按入口取链并启动下载。
class BookDownloadFlow {
  BookDownloadFlow._();

  /// [task] 为该书当前的下载任务（可空）。
  static Future<void> run(
    BuildContext context,
    WidgetRef ref,
    Book book, {
    DownloadTask? task,
  }) async {
    final isCompleted = task?.status == DownloadStatus.completed;
    if (UpdateService.isBlocked && !isCompleted) {
      showUpdateDialog(context);
      return;
    }

    if (isCompleted && task?.filePath != null) {
      OpenFilex.open(task!.filePath!);
      return;
    }

    final existingPath = await ref
        .read(downloadProvider.notifier)
        .checkFileExists(book);

    if (existingPath != null && context.mounted) {
      final isZh = Localizations.localeOf(context).languageCode == 'zh';
      final open = await askLibrary(
        context,
        title: isZh ? '文件已存在' : 'Already downloaded',
        message: book.title,
        primary: isZh ? '打开文件' : 'Open file',
        secondary: isZh ? '重新下载' : 'Download again',
      );
      if (!context.mounted || open == null) return;
      if (open) {
        await OpenFilex.open(existingPath);
      } else {
        await _kickoff(context, ref, book);
      }
      return;
    }

    if (!context.mounted) return;
    await _kickoff(context, ref, book);
  }

  /// 真正触发下载的统一入口：用户自己 z站 账号（社群版可经 olibai 中介）。
  static Future<void> _kickoff(
    BuildContext context,
    WidgetRef ref,
    Book book,
  ) async {
    final downloadingMsg = AppLocalizations.of(context).get('downloading');
    final notifier = ref.read(downloadProvider.notifier);

    if (book.hash?.isEmpty ?? true) {
      final isZh = Localizations.localeOf(context).languageCode == 'zh';
      _toast(
        context,
        isZh
            ? '当前书目没有可用的下载入口，请重新搜索。'
            : 'No download is available. Search again.',
      );
      return;
    }

    if (!context.mounted) return;
    if (!await ref.read(authProvider.notifier).ensureSession()) {
      if (context.mounted) _promptSessionUnavailable(context, ref);
      return;
    }
    if (!context.mounted) return;
    if (await _ownQuotaExhausted(ref)) {
      if (context.mounted) showDownloadQuotaDialog(context);
      return;
    }
    if (!context.mounted) return;
    // 下载结束后刷新资料，保持本地剩余次数准确
    final auth = ref.read(authProvider.notifier);
    final download = notifier
        .startDownload(book)
        .whenComplete(auth.refreshProfile);
    _toast(context, downloadingMsg);
    await download;
    if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final result = ref
        .read(downloadProvider)
        .where((t) => t.book.id == book.id)
        .firstOrNull;
    if (result == null ||
        result.status != DownloadStatus.error ||
        result.quotaExceeded) {
      return;
    }
    if (result.sessionUnavailable) {
      _promptSessionUnavailable(context, ref);
      return;
    }
    final t = AppLocalizations.of(context);
    AppToast.show(
      t.get(result.networkError ? 'download_network_error' : 'download_failed'),
      kind: ToastKind.error,
      actionLabel: t.get('retry'),
      onAction: () {
        if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
          run(context, ref, book, task: result);
        }
      },
    );
  }

  /// 本地缓存显示用户自己 Z 站账号额度已用尽时，刷新资料再确认一次
  /// （额度按天重置，缓存可能过期）。
  static Future<bool> _ownQuotaExhausted(WidgetRef ref) async {
    bool exhausted(AuthState state) {
      final limit = state.user?.downloadsLimit;
      final used = state.user?.downloadsToday;
      return !state.lineUnavailable &&
          limit != null &&
          limit > 0 &&
          used != null &&
          used >= limit;
    }

    if (!exhausted(ref.read(authProvider))) return false;
    await ref.read(authProvider.notifier).refreshProfile();
    return ref.context.mounted && exhausted(ref.read(authProvider));
  }


  /// Z 站账号会话不可用：未登录 → 引导登录；已登录但线路不通 → 引导切换线路。
  static void _promptSessionUnavailable(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    if (!ref.read(authProvider).isAuthenticated) {
      AppToast.show(
        l.get('download_login_required'),
        kind: ToastKind.error,
        actionLabel: l.get('login'),
        onAction: () =>
            rootNavigatorKey.currentState?.pushNamed(AppRoutes.login),
      );
      return;
    }
    AppToast.show(
      l.get('download_line_unavailable'),
      kind: ToastKind.error,
      actionLabel: l.get('download_switch_line'),
      onAction: () {
        final ctx = rootNavigatorKey.currentContext;
        if (ctx == null) return;
        showDialog(context: ctx, builder: (_) => const DomainSelectionDialog());
      },
    );
  }

  static void _toast(BuildContext context, String message) =>
      AppToast.show(message);
}

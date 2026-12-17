import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import '../../../providers/download_provider.dart';
import '../../../providers/domain_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../routes/app_routes.dart';
import '../../../utils/download_speed.dart';
import '../../../widgets/book_download/book_download_flow.dart';
import '../../reader/reader_screen.dart';
import 'book_detail_actions.dart';

class BookActionBar extends ConsumerWidget {
  final Book book;
  final DownloadTask? downloadTask;
  final bool isDownloading;
  final bool isCompleted;

  const BookActionBar({
    super.key,
    required this.book,
    required this.downloadTask,
    required this.isDownloading,
    required this.isCompleted,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasReadOnline = book.readOnlineUrl?.isNotEmpty ?? false;
    final IconData icon;
    final String label;

    if (isCompleted) {
      icon = Icons.folder_open_rounded;
      label = l10n.get('open_file');
    } else if (isDownloading) {
      icon = Icons.downloading_rounded;
      final task = downloadTask!;
      final percent = '${(task.progress * 100).toStringAsFixed(0)}%';
      // 与「在线阅读」并排时按钮只有半宽，放不下速度，只显示百分比
      label = !hasReadOnline && task.speed > 0
          ? '$percent · ${formatSpeed(task.speed)}'
          : percent;
    } else if (downloadTask?.status == DownloadStatus.error) {
      icon = Icons.refresh_rounded;
      label = l10n.get('retry');
    } else {
      icon = Icons.download_rounded;
      label = l10n.get('download');
    }

    final DetailAction download = (
      icon: icon,
      label: label,
      onPressed: isDownloading ? null : () => _handleDownload(context, ref),
    );
    if (!hasReadOnline) return BookDetailActions(primary: download);
    return BookDetailActions(
      secondary: download,
      primary: (
        icon: Icons.menu_book_rounded,
        label: l10n.get('preview'),
        onPressed: () => _handleRead(context, ref),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════
  //  ACTION HANDLERS
  // ════════════════════════════════════════════════════════════
  void _handleRead(BuildContext context, WidgetRef ref) {
    final customDomain = ref.read(domainProvider);
    final authState = ref.read(authProvider);
    final user = authState.user;

    // Build the reader domain from the custom domain
    final String readerDomain;
    final languagePrefixes = {
      'zh',
      'en',
      'de',
      'fr',
      'es',
      'it',
      'pt',
      'ja',
      'ko',
      'ru',
      'ar',
    };
    final dotIndex = customDomain.indexOf('.');
    if (dotIndex > 0) {
      final prefix = customDomain.substring(0, dotIndex);
      if (languagePrefixes.contains(prefix)) {
        readerDomain = 'reader${customDomain.substring(dotIndex)}';
      } else {
        readerDomain = 'reader.$customDomain';
      }
    } else {
      readerDomain = 'reader.$customDomain';
    }

    String url = book.readOnlineUrl!;
    url = url.replaceAll(RegExp(r'cdn\.reader\.'), 'reader.');
    url = url.replaceAll(RegExp(r'reader\.[a-zA-Z0-9.-]+'), readerDomain);
    url = url.replaceAll(RegExp(r'z-library\.[a-zA-Z]+'), customDomain);

    if (user != null) {
      final separator = url.contains('?') ? '&' : '?';
      url =
          '$url${separator}remix_userkey=${user.remixUserkey}&remix_userid=${user.id}';
    }

    Navigator.of(context).pushNamed(
      AppRoutes.reader,
      arguments: ReaderArgs(url: url, title: book.title),
    );
  }

  /// 下载流程见 [BookDownloadFlow]（与搜索结果行内下载共用）。
  void _handleDownload(BuildContext context, WidgetRef ref) {
    BookDownloadFlow.run(context, ref, book, task: downloadTask);
  }
}

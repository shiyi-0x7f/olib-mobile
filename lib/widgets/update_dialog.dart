import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/update_service.dart';
import 'app_toast.dart';
import 'library_dialog.dart';
import 'loading_widget.dart';

/// 更新对话框：Release 清单里的下载渠道（网盘等）+ 官网 + GitHub，用户自选。
///
/// 强制更新时不可关闭（返回键 / 点遮罩均无效）。
Future<void> showUpdateDialog(BuildContext context) {
  final forced = UpdateService.forceUpdate;
  return showLibraryDialog<void>(
    context,
    dismissible: !forced,
    builder: (_) => PopScope(canPop: !forced, child: const _UpdateDialog()),
  );
}

/// 「关于 Olib」中的「检查更新」会强制请求一次，有新版本弹更新对话框，否则提示已是最新
Future<void> showManualUpdateCheck(BuildContext context) async {
  final isZh = Localizations.localeOf(context).languageCode == 'zh';

  final nav = Navigator.of(context, rootNavigator: true);
  final loading = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: Dialog(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: LoadingWidget(
            message: isZh ? '正在检查更新' : 'Checking for updates',
          ),
        ),
      ),
    ),
  );
  nav.push(loading);
  var offline = false;
  final bool hasUpdate;
  try {
    hasUpdate = await UpdateService.checkForUpdate(
      force: true,
      onUnavailable: () => offline = true,
    );
  } finally {
    if (nav.mounted && loading.isActive) nav.removeRoute(loading);
  }
  if (!context.mounted) return;
  if (hasUpdate) {
    await showUpdateDialog(context);
  } else if (offline) {
    final retry = await askLibrary(
      context,
      title: isZh ? '无法检查更新' : 'Update check failed',
      message: isZh ? '请检查网络连接后重试。' : 'Check your connection and try again.',
      primary: isZh ? '重试' : 'Retry',
      secondary: isZh ? '取消' : 'Cancel',
    );
    if (retry == true && context.mounted) await showManualUpdateCheck(context);
  } else {
    AppToast.success(isZh ? '已是最新版本' : 'Up to date');
  }
}

class _Channel {
  final String name;
  final String url;
  final IconData icon;

  const _Channel(this.name, this.url, this.icon);
}

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final forced = UpdateService.forceUpdate;
    final notes = UpdateService.getChangelog(isZh ? 'zh' : 'en');

    final channels = [
      for (final l in UpdateService.links)
        _Channel(l.name, l.url, Icons.cloud_download_outlined),
      if (UpdateService.downloadUrl != null)
        _Channel(
          isZh ? '官网下载' : 'Website',
          UpdateService.downloadUrl!,
          Icons.language,
        ),
      if (UpdateService.releaseUrl != null)
        _Channel('GitHub', UpdateService.releaseUrl!, Icons.code),
    ];

    return LibraryDialog(
      title: 'Olib  v${UpdateService.latestVersion}',
      subject: forced
          ? (isZh ? '更新后可继续使用' : 'Update required')
          : (isZh
                ? '当前版本 v${UpdateService.currentVersion}'
                : 'Installed v${UpdateService.currentVersion}'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (notes.trim().isNotEmpty) ...[
            Text(
              notes.trim(),
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.65),
            ),
            const SizedBox(height: 22),
          ],
          if (channels.isNotEmpty)
            _ChannelButton(channel: channels.first, primary: true),
          if (channels.length > 1) ...[
            const SizedBox(height: 8),
            for (final channel in channels.skip(1))
              _ChannelButton(channel: channel, primary: false),
          ],
          if (!forced)
            TextButton(
              onPressed: () {
                UpdateService.dismissUpdate();
                Navigator.pop(context);
              },
              style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant),
              child: Text(isZh ? '稍后再说' : 'Later'),
            ),
        ],
      ),
    );
  }
}

class _ChannelButton extends StatelessWidget {
  final _Channel channel;
  final bool primary;

  const _ChannelButton({required this.channel, required this.primary});

  Future<void> _open(BuildContext context) async {
    var ok = false;
    try {
      ok = await launchUrl(
        Uri.parse(channel.url),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('UpdateDialog: failed to open link: ${e.runtimeType}');
    }
    // 打不开时把链接显示出来，方便用户手动复制
    // error 样式文字可选中
    if (!ok) AppToast.error(channel.url);
  }

  @override
  Widget build(BuildContext context) {
    final child = Row(
      children: [
        Icon(channel.icon, size: 18),
        const SizedBox(width: 10),
        Expanded(child: Text(channel.name)),
        const Icon(Icons.open_in_new, size: 16),
      ],
    );
    return primary
        ? FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
            onPressed: () => _open(context),
            child: child,
          )
        : TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              foregroundColor: Theme.of(context).colorScheme.onSurface,
            ),
            onPressed: () => _open(context),
            child: child,
          );
  }
}

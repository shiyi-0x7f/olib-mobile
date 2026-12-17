import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/desktop_link_provider.dart';
import '../../services/lan_client.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/library_panorama.dart';
import 'paired_devices.dart';
import 'lan_connect.dart';
import 'lan_import_screen.dart';
import 'send_books_flow.dart';

/// 电脑联动：记住配对过的电脑，取书 / 发书集中在一页。
///
/// 连接本身复用 [connectToDesktop]（记住的电脑在线直接用，否则引导扫码），
/// 这里只负责展示状态和入口。
class DesktopLinkScreen extends ConsumerWidget {
  const DesktopLinkScreen({super.key});

  /// 电脑端 Olib 下载页（官网项目页，走 CDN 域名，与 update_service 一致）。
  static const _desktopDownloadUrl =
      'https://www.11xy.cn/projects/olib-%E7%94%B5%E8%84%91%E7%AB%AF';

  /// 打不开浏览器时退回复制链接，用户可以自己发到电脑上打开。
  Future<void> _openDownloadPage(
    BuildContext context,
    AppLocalizations l,
  ) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(_desktopDownloadUrl),
        mode: LaunchMode.externalApplication,
      );
    } on PlatformException catch (e) {
      debugPrint('[DesktopLink] open download page failed: $e');
    }
    if (!opened && context.mounted) await _copyDownloadLink(context, l);
  }

  Future<void> _copyDownloadLink(
    BuildContext context,
    AppLocalizations l,
  ) async {
    await Clipboard.setData(const ClipboardData(text: _desktopDownloadUrl));
    AppToast.success(l.get('desktop_link_link_copied'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final link = ref.watch(desktopLinkProvider);
    final notifier = ref.read(desktopLinkProvider.notifier);

    Future<void> pair({bool fresh = false}) async {
      if (fresh) await notifier.forget();
      if (!context.mounted) return;
      final client = await connectToDesktop(
        context,
        title: l.get('desktop_link_title'),
      );
      if (client != null) await notifier.refresh();
    }

    /// 需要连接的操作：在线直接用，否则先走配对。
    Future<void> withClient(
      Future<void> Function(LanClient client) action,
    ) async {
      final client =
          link.client ??
          await connectToDesktop(context, title: l.get('desktop_link_title'));
      if (client == null || !context.mounted) return;
      await action(client);
      await notifier.refresh();
    }

    return Scaffold(
      backgroundColor: LibraryPanorama.paper(context),
      appBar: LibraryAppBar(
        title: l.get('desktop_link_title'),
        compact: true,
        focus: .64,
      ),
      body: RefreshIndicator(
        onRefresh: notifier.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            PairedDevices(connected: link.status == DesktopLinkStatus.online),
            const SizedBox(height: 16),
            _ConnectionStatus(
              state: link,
              onPair: () => pair(),
              onRepair: () => pair(fresh: true),
              onRetry: notifier.refresh,
            ),
            const SizedBox(height: 28),
            _ActionTile(
              icon: Icons.move_to_inbox_outlined,
              title: l.get('lan_import_title'),
              onTap: () => withClient(
                (c) => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LanImportScreen(peer: c.peer),
                  ),
                ),
              ),
            ),
            const Divider(height: 1, indent: 46),
            _ActionTile(
              icon: Icons.upload_file_outlined,
              title: l.get('lan_send_to_computer'),
              onTap: () =>
                  withClient((c) => sendBooksToDesktop(context, ref, c)),
            ),
            const Divider(height: 1, indent: 46),
            _ActionTile(
              icon: Icons.desktop_windows_outlined,
              title: l.get('desktop_link_get_app'),
              onTap: () => _openDownloadPage(context, l),
              trailing: IconButton(
                tooltip: l.get('desktop_link_copy_link'),
                icon: const Icon(Icons.copy_rounded, size: 20),
                onPressed: () => _copyDownloadLink(context, l),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectionStatus extends StatelessWidget {
  final DesktopLinkState state;
  final VoidCallback onPair;
  final VoidCallback onRepair;
  final VoidCallback onRetry;

  const _ConnectionStatus({
    required this.state,
    required this.onPair,
    required this.onRepair,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final name = state.saved?.deviceName ?? '';

    final online = state.status == DesktopLinkStatus.online;
    final checking = state.status == DesktopLinkStatus.checking;
    final offline = state.status == DesktopLinkStatus.offline;
    final title = switch (state.status) {
      DesktopLinkStatus.none => l.get('desktop_link_none'),
      DesktopLinkStatus.checking => l.get('desktop_link_checking'),
      DesktopLinkStatus.online =>
        name.isEmpty ? l.get('desktop_link_online') : name,
      DesktopLinkStatus.offline => l.get('desktop_link_offline'),
    };
    return Column(
      children: [
        Semantics(
          liveRegion: true,
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: LibraryPanorama.titleStyle(context).copyWith(fontSize: 22),
          ),
        ),
        if (checking)
          const Padding(
            padding: EdgeInsets.only(top: 18),
            child: SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else if (online)
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            children: [
              if (name.isNotEmpty)
                Text(
                  l.get('desktop_link_online'),
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              TextButton(
                onPressed: onRepair,
                child: Text(l.get('desktop_link_repair')),
              ),
            ],
          )
        else ...[
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              l.get(
                offline
                    ? 'desktop_link_offline_hint'
                    : 'desktop_link_none_hint',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                height: 1.65,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(164, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: offline ? onRetry : onPair,
                icon: Icon(
                  offline
                      ? Icons.refresh_rounded
                      : Icons.qr_code_scanner_rounded,
                  size: 19,
                ),
                label: Text(l.get(offline ? 'retry' : 'desktop_link_pair')),
              ),
              if (offline)
                TextButton(
                  onPressed: onRepair,
                  child: Text(l.get('desktop_link_repair')),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  /// 默认为右箭头。
  final Widget? trailing;

  const _ActionTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: trailing == null ? 18 : 7),
        child: Row(
          children: [
            Icon(icon, color: cs.primary, size: 25),
            const SizedBox(width: 18),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: LibraryPanorama.ink(context),
                ),
              ),
            ),
            const SizedBox(width: 8),
            trailing ??
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: cs.onSurfaceVariant,
                ),
          ],
        ),
      ),
    );
  }
}

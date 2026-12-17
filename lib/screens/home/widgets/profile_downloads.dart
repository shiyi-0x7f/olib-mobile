import 'package:flutter/material.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';

import '../../../l10n/app_localizations.dart';
import '../../../widgets/library_panorama.dart';

class ProfileDownloads extends StatelessWidget {
  const ProfileDownloads({
    super.key,
    required this.user,
    required this.offline,
    required this.onLocal,
    required this.onCloud,
  });

  final User? user;
  final bool offline;
  final VoidCallback onLocal;
  final VoidCallback onCloud;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = AppLocalizations.of(context);
    final account = user;
    final labelWidth =
        MediaQuery.textScalerOf(context).scale(15) *
        (Localizations.localeOf(context).languageCode == 'en' ? 8.5 : 4.5);
    Widget link(
      IconData icon,
      String label,
      VoidCallback onTap,
      bool stacked,
    ) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: stacked ? 13 : 17,
          horizontal: stacked ? 20 : 6,
        ),
        child: Row(
          mainAxisAlignment: stacked
              ? MainAxisAlignment.start
              : MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: cs.primary),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 15,
                  color: LibraryPanorama.ink(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Material(
      color: theme.brightness == Brightness.dark
          ? const Color(0xff172641)
          : Colors.white,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (account != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
              child: _Quota(user: account, offline: offline),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 2 * (labelWidth + 43) + 1;
              final local = link(
                Icons.file_download_outlined,
                t.get('local_downloads'),
                onLocal,
                stacked,
              );
              final cloud = link(
                Icons.cloud_outlined,
                t.get('cloud_history'),
                onCloud,
                stacked,
              );
              if (stacked) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    local,
                    const Divider(height: 1, indent: 51, endIndent: 20),
                    cloud,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: local),
                  SizedBox(
                    height: 20,
                    child: VerticalDivider(width: 1, color: cs.outlineVariant),
                  ),
                  Expanded(child: cloud),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Quota extends StatelessWidget {
  const _Quota({required this.user, required this.offline});
  final User user;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = AppLocalizations.of(context);
    final limit = user.downloadsLimit;
    final used = user.downloadsToday;
    // 额度字段缺失时避免使用默认值推算余额。
    if (offline || limit == null || limit <= 0 || used == null || used < 0) {
      return Text(
        t.get(offline ? 'quota_offline' : 'quota_unknown'),
        style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
      );
    }
    final left = (limit - used).clamp(0, limit);
    final accent = left == 0 ? cs.error : cs.primary;
    // 大额度用连续进度条，避免分段过密。
    final segments = limit > 20 ? 1 : limit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 4,
          children: [
            Text(
              t.get('quota_label'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: LibraryPanorama.ink(context),
              ),
            ),
            Text(
              t.get('downloads_left_short').replaceAll('%d', '$left'),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ExcludeSemantics(
          child: Row(
            children: [
              for (int i = 0; i < segments; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: LinearProgressIndicator(
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(4),
                    value: segments == 1 ? left / limit : (i < left ? 1 : 0),
                    color: accent,
                    backgroundColor: cs.primary.withValues(alpha: .12),
                    stopIndicatorRadius: 0,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

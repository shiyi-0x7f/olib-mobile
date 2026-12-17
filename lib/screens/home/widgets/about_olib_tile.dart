import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/app_localizations.dart';
import '../../../widgets/app_toast.dart';
import '../../../widgets/preference_list.dart';
import '../../../widgets/update_dialog.dart';

class AboutOlibTile extends StatefulWidget {
  const AboutOlibTile({super.key});

  @override
  State<AboutOlibTile> createState() => _AboutOlibTileState();
}

class _AboutOlibTileState extends State<AboutOlibTile> {
  final _info = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return PreferenceTile(
      icon: Icons.info_outline_rounded,
      title: t.get('about_zlibrary'),
      value: FutureBuilder<PackageInfo>(
        future: _info,
        builder: (context, snapshot) => Text(
          snapshot.hasData
              ? 'v${snapshot.requireData.version}'
              : snapshot.hasError
              ? '—'
              : '…',
        ),
      ),
      onTap: () async {
        final check = await showModalBottomSheet<bool>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => const _AboutSheet(),
        );
        if (check == true && context.mounted) {
          await showManualUpdateCheck(context);
        }
      },
    );
  }
}

class _AboutSheet extends StatelessWidget {
  const _AboutSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = AppLocalizations.of(context);
    final secondary = theme.textTheme.bodyMedium?.copyWith(
      height: 1.55,
      color: cs.onSurfaceVariant,
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.auto_stories_rounded, color: cs.primary, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Olib',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t.close,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(t.get('about_description'), style: secondary),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text(
                t.get('open_source_thanks'),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final (name, repo, description) in [
              ('heartleo/zlib', 'heartleo/zlib', t.get('thanks_zlib')),
              ('Flutter', 'flutter/flutter', t.get('thanks_flutter')),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(name),
                subtitle: Text(description, style: secondary),
                trailing: Icon(
                  Icons.open_in_new_rounded,
                  color: cs.primary,
                  size: 18,
                ),
                onTap: () => _openRepository(t, repo),
              ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.code_rounded),
                  label: Text(t.get('olib_source')),
                  onPressed: () => _openRepository(t, 'shiyi-0x7f/olib-mobile'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(t.get('check_update')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openRepository(AppLocalizations t, String repo) async {
    try {
      final opened = await launchUrl(
        Uri.https('github.com', '/$repo'),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) AppToast.error(t.get('open_link_failed'));
    } on Exception {
      AppToast.error(t.get('open_link_failed'));
    }
  }
}

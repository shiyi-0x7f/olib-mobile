import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/file_utils.dart';
import '../../../widgets/app_toast.dart';
import '../../../widgets/preference_list.dart';

class DownloadPathSection extends ConsumerWidget {
  const DownloadPathSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final path = Platform.isAndroid ? null : ref.watch(downloadPathProvider);
    final label = Platform.isAndroid
        ? t.get('system_downloads')
        : path == null || path.isEmpty
        ? t.get('default_directory')
        : path;
    return PreferenceTile(
      icon: Icons.folder_outlined,
      title: t.get('download_folder'),
      value: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Platform.isAndroid
          ? Icons.open_in_new_rounded
          : Icons.chevron_right_rounded,
      onTap: () async {
        try {
          if (Platform.isAndroid) {
            if (!await openDownloadFolder()) {
              AppToast.error(t.get('open_folder_failed'));
            }
            return;
          }
          final reset = await showModalBottomSheet<bool>(
            context: context,
            showDragHandle: true,
            useSafeArea: true,
            builder: (context) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    leading: const Icon(Icons.folder_open_rounded),
                    title: Text(t.get('select_directory')),
                    onTap: () => Navigator.pop(context, false),
                  ),
                  ListTile(
                    leading: const Icon(Icons.restore_rounded),
                    title: Text(t.get('reset_directory')),
                    subtitle: Text(t.get('default_directory')),
                    onTap: () => Navigator.pop(context, true),
                  ),
                ],
              ),
            ),
          );
          if (reset == null || !context.mounted) return;
          if (reset) {
            await ref.read(downloadPathProvider.notifier).clearDownloadPath();
          } else {
            final selected = await FilePicker.getDirectoryPath();
            if (selected == null || !context.mounted) return;
            await ref
                .read(downloadPathProvider.notifier)
                .setDownloadPath(selected);
          }
          AppToast.success(t.get('directory_updated'));
        } on Exception {
          AppToast.error(
            t.get(
              Platform.isAndroid ? 'open_folder_failed' : 'directory_failed',
            ),
          );
        }
      },
    );
  }
}

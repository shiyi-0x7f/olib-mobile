import 'dart:io';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../widgets/preference_list.dart';
import 'widgets/download_path_section.dart';
import 'widgets/language_section.dart';
import 'widgets/network_section.dart';
import 'widgets/theme_section.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return PreferenceList(
      title: t.settings,
      children: [
        const SizedBox(height: 18),
        const ThemeSection(),
        const SizedBox(height: 32),
        PreferenceGroup(
          title: t.get('general'),
          children: [
            const LanguageSection(),
            const NetworkSection(),
            if (!Platform.isIOS) const DownloadPathSection(),
          ],
        ),
      ],
    );
  }
}

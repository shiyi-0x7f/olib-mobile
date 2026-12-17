import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/settings_provider.dart';
import '../../../widgets/preference_list.dart';

class LanguageSection extends ConsumerWidget {
  const LanguageSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final current = ref.watch(localeProvider);
    String label(Locale? locale) => locale == null
        ? t.get('system')
        : localeDisplayNames[locale.languageCode] ?? locale.languageCode;

    return PreferenceTile(
      icon: Icons.translate_rounded,
      title: t.get('language_setting'),
      value: Text(label(current)),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final locale in <Locale?>[null, ...supportedLocales])
                ListTile(
                  title: Text(label(locale)),
                  selected: current == locale,
                  trailing: current == locale
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () {
                    Navigator.of(context).pop();
                    ref.read(localeProvider.notifier).setLocale(locale);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

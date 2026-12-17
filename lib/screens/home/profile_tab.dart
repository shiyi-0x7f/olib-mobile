import 'package:flutter/material.dart';
import '../../widgets/library_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/ai_settings_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_routes.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/library_panorama.dart';
import '../../widgets/preference_list.dart';
import '../auth/login_screen.dart';
import '../auth/widgets/account_manager_sheet.dart';
import 'widgets/about_olib_tile.dart';
import 'widgets/profile_downloads.dart';

class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    final t = AppLocalizations.of(context);
    final nav = Navigator.of(context);
    final mode = ref.watch(themeModeProvider);
    final language = Localizations.localeOf(context).languageCode;
    final ai = ref.watch(
      aiSettingsProvider.select(
        (settings) => settings?.isComplete == true
            ? 'ai_ready'
            : settings == null
            ? 'ai_setup'
            : 'ai_pending',
      ),
    );

    void signIn() => nav.pushReplacementNamed(AppRoutes.login);

    return PreferenceList(
      title: t.get('profile'),
      action: Builder(
        builder: (anchor) => IconButton(
          tooltip: t.get('share_app'),
          onPressed: () => _shareApp(anchor),
          icon: const Icon(Icons.ios_share_rounded, size: 21),
        ),
      ),
      account: _AccountHeader(
        auth: auth,
        onTap: user == null ? signIn : () => _manageAccounts(context, user.id),
      ),
      children: [
        ProfileDownloads(
          user: user,
          offline: auth.lineUnavailable,
          onLocal: () => nav.pushNamed(AppRoutes.downloads),
          onCloud: user == null
              ? signIn
              : () => nav.pushNamed(AppRoutes.history),
        ),
        const SizedBox(height: 16),
        PreferenceGroup(
          children: [
            PreferenceTile(
              icon: Icons.settings_outlined,
              title: t.settings,
              value: Text(
                '${t.get(mode.name)} · ${localeDisplayNames[language] ?? language}',
              ),
              onTap: () => nav.pushNamed(AppRoutes.settings),
            ),
            PreferenceTile(
              icon: Icons.auto_awesome_outlined,
              title: t.get('ai_settings'),
              value: Text(
                t.get(ai),
                style: TextStyle(
                  color: ai == 'ai_setup'
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
              ),
              onTap: () => nav.pushNamed(AppRoutes.aiConfig),
            ),
            PreferenceTile(
              icon: Icons.chat_bubble_outline_rounded,
              title: t.get('home_quick_feedback'),
              onTap: () => nav.pushNamed(AppRoutes.feedback),
            ),
            const AboutOlibTile(),
          ],
        ),
        if (user != null) ...[
          const SizedBox(height: 20),
          Center(
            child: TextButton(
              onPressed: () => _confirmLogout(context, ref),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              child: Text(t.logout),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _manageAccounts(
    BuildContext context,
    String currentUserId,
  ) async {
    final result = await showAccountManagerSheet(
      context,
      currentUserId: currentUserId,
    );
    if (result != AccountManagerResult.addAccount || !context.mounted) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const LoginScreen(addAccountMode: true),
      ),
    );
  }

  Future<void> _shareApp(BuildContext context) async {
    final t = AppLocalizations.of(context);
    final box = context.findRenderObject()! as RenderBox;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: t.get('share_app_message'),
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } on Exception {
      AppToast.error(t.get('share_app_failed'));
    }
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final t = AppLocalizations.of(context);
    final user = ref.read(authProvider).user;
    final confirmed = await askLibrary(
      context,
      title: t.get('confirm_logout'),
      subject: user?.email.isNotEmpty == true ? user!.email : user?.name,
      message: t.get('logout_hint'),
      secondary: t.cancel,
      primary: t.logout,
      destructive: true,
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(authProvider.notifier).logout();
    if (context.mounted) {
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
    }
  }
}

class _AccountHeader extends StatelessWidget {
  const _AccountHeader({required this.auth, required this.onTap});

  final AuthState auth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = AppLocalizations.of(context);
    final user = auth.user;
    final name = user?.name.trim() ?? '';
    final loading = user == null && auth.isLoading;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: loading ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: LibraryPanorama.paper(context),
                    width: 3,
                  ),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xff668de7), Color(0xff214aaa)],
                  ),
                ),
                child: name.isEmpty
                    ? const Icon(
                        Icons.person_outline_rounded,
                        color: Colors.white,
                        size: 31,
                      )
                    : Text(
                        name.characters.first.toUpperCase(),
                        textScaler: TextScaler.noScaling,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loading
                        ? t.get('loading')
                        : user == null
                        ? t.login
                        : name.isEmpty
                        ? 'Olib'
                        : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: LibraryPanorama.ink(context),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (user != null && user.email.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      user.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (!loading)
              Tooltip(
                message: user == null ? t.login : t.get('manage_accounts'),
                child: Icon(
                  user == null
                      ? Icons.chevron_right_rounded
                      : Icons.swap_horiz_rounded,
                  color: cs.primary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

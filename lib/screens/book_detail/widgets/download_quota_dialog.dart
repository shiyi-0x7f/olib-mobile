import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/library_dialog.dart';
import '../../auth/login_screen.dart';
import '../../auth/widgets/account_manager_sheet.dart';

Future<void> showDownloadQuotaDialog(BuildContext context) async {
  final t = AppLocalizations.of(context);
  final change = await askLibrary(
    context,
    title: t.get('download_quota_title'),
    message: t.get('download_quota_desc'),
    secondary: t.cancel,
    primary: t.get('switch_account'),
  );
  if (change != true || !context.mounted) return;
  final user = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(authProvider).user;
  final result = await showAccountManagerSheet(
    context,
    currentUserId: user?.id,
  );
  if (result != AccountManagerResult.addAccount || !context.mounted) return;
  await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => const LoginScreen(addAccountMode: true)),
  );
}

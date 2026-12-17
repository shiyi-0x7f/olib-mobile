import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/library_dialog.dart';
import '../../../widgets/library_panorama.dart';
import '../../../widgets/library_sheet_header.dart';
import '../../../widgets/loading_widget.dart';
import '../../../widgets/app_toast.dart';

enum AccountManagerResult { switched, addAccount }

Future<AccountManagerResult?> showAccountManagerSheet(
  BuildContext context, {
  String? currentUserId,
}) {
  return showModalBottomSheet<AccountManagerResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => AccountManagerSheet(currentUserId: currentUserId),
  );
}

class AccountManagerSheet extends ConsumerStatefulWidget {
  final String? currentUserId;

  const AccountManagerSheet({super.key, this.currentUserId});

  @override
  ConsumerState<AccountManagerSheet> createState() =>
      _AccountManagerSheetState();
}

class _AccountManagerSheetState extends ConsumerState<AccountManagerSheet> {
  List<Map<String, dynamic>> _accounts = const [];
  String? _switchingUserId;
  bool _isLoading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    final List<Map<dynamic, dynamic>> stored;
    try {
      stored = await ref.read(authProvider.notifier).getSavedAccounts();
    } catch (error) {
      debugPrint('Account list unavailable: ${error.runtimeType}');
      if (mounted) {
        setState(() {
          _failed = true;
          _isLoading = false;
        });
      }
      return;
    }
    if (!mounted) return;

    setState(() {
      _accounts = stored.map((account) {
        return Map<String, dynamic>.from(account);
      }).toList();
      final index = _accounts.indexWhere((a) => _current(a));
      if (index > 0) _accounts.insert(0, _accounts.removeAt(index));
      _failed = false;
      _isLoading = false;
    });
  }

  Future<void> _switchAccount(Map<String, dynamic> account) async {
    final userId = account['userId']?.toString();
    if (_switchingUserId != null ||
        userId == null ||
        userId == widget.currentUserId) {
      return;
    }

    setState(() => _switchingUserId = userId);
    var success = false;
    try {
      success = await ref.read(authProvider.notifier).switchAccount(account);
    } catch (error) {
      debugPrint('Account switch failed: ${error.runtimeType}');
    }
    if (!mounted) return;

    if (success) {
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(AccountManagerResult.switched);
      }
      return;
    }

    setState(() => _switchingUserId = null);
    AppToast.error(AppLocalizations.of(context).get('switch_account_failed'));
  }

  Future<void> _confirmRemove(Map<String, dynamic> account) async {
    final l10n = AppLocalizations.of(context);
    final email = account['email']?.toString().trim() ?? '';
    final name = _name(account);
    final message = l10n.get('remove_account_message');
    final confirmed = await askLibrary(
      context,
      title: l10n.get('remove_account_title'),
      subject: name,
      message: email.isEmpty || email == name ? message : '$email\n$message',
      secondary: l10n.cancel,
      primary: l10n.get('remove'),
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    final id = account['userId'].toString();
    setState(() => _switchingUserId = id);
    try {
      await ref.read(authProvider.notifier).removeAccount(id);
      if (!mounted) return;
      setState(
        () => _accounts.removeWhere((a) => a['userId'].toString() == id),
      );
      AppToast.success(l10n.get('account_removed'));
    } catch (error) {
      debugPrint('Account removal failed: ${error.runtimeType}');
      if (mounted) {
        AppToast.error(
          l10n.locale.languageCode == 'zh'
              ? '移除失败，请重试'
              : 'Could not remove account. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _switchingUserId = null);
    }
  }

  bool _current(Map<String, dynamic> account) =>
      widget.currentUserId != null &&
      account['userId']?.toString() == widget.currentUserId;

  String _name(Map<String, dynamic> account) {
    for (final key in ['name', 'email', 'userId']) {
      final value = account[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return AppLocalizations.of(context).get('unknown');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final zh = l.locale.languageCode == 'zh';
    final cs = Theme.of(context).colorScheme;
    final busy = _switchingUserId != null;
    return Material(
      color: LibraryPanorama.paper(context),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LibrarySheetHeader(title: l.get('account_management')),
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: LoadingWidget(),
                )
              else if (_failed)
                Column(
                  children: [
                    Text(zh ? '无法读取账号' : 'Accounts unavailable'),
                    TextButton(
                      onPressed: _loadAccounts,
                      child: Text(l.get('retry')),
                    ),
                  ],
                )
              else if (_accounts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    l.get('no_saved_accounts'),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                for (final account in _accounts) ...[
                  _row(account, l, cs),
                  Divider(
                    height: 1,
                    indent: 76,
                    endIndent: 20,
                    color: cs.outlineVariant,
                  ),
                ],
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                  onPressed: busy
                      ? null
                      : () => Navigator.of(
                          context,
                        ).pop(AccountManagerResult.addAccount),
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
                  label: Text(l.get('add_account')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(
    Map<String, dynamic> account,
    AppLocalizations l,
    ColorScheme cs,
  ) {
    final name = _name(account);
    final email = account['email']?.toString().trim() ?? '';
    final current = _current(account);
    final busy = _switchingUserId != null;
    final active = busy && account['userId']?.toString() == _switchingUserId;
    return Semantics(
      selected: current,
      child: InkWell(
        onTap: current || busy ? null : () => _switchAccount(account),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: current
                    ? cs.primary
                    : cs.surfaceContainerHighest,
                foregroundColor: current ? cs.onPrimary : cs.onSurfaceVariant,
                child: Text(name.characters.first.toUpperCase()),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: LibraryPanorama.ink(context),
                      ),
                    ),
                    if (email.isNotEmpty && email != name)
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    if (current)
                      Text(
                        l.get('current_account'),
                        style: TextStyle(
                          color: cs.primary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              if (active)
                const SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (current)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Icon(Icons.check_rounded, color: cs.primary),
                )
              else
                IconButton(
                  tooltip: l.get('remove_account'),
                  onPressed: busy ? null : () => _confirmRemove(account),
                  icon: Icon(
                    Icons.remove_circle_outline_rounded,
                    size: 21,
                    color: cs.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

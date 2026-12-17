import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../widgets/library_dialog.dart';
import '../../providers/auth_provider.dart';
import '../../providers/domain_provider.dart';
import '../../routes/app_routes.dart';
import '../../theme/app_colors.dart';
import '../../services/update_service.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/domain_selector.dart';
import '../../widgets/report_problem_button.dart';
import '../../widgets/update_dialog.dart';
import '../../l10n/app_localizations.dart';
import 'widgets/account_manager_sheet.dart';
import 'widgets/login_page.dart';
import 'login_failure.dart';

class LoginScreen extends ConsumerStatefulWidget {
  final bool addAccountMode;

  const LoginScreen({super.key, this.addAccountMode = false});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  List<Map<String, dynamic>> _savedAccounts = const [];
  bool _obscurePassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Check for updates after frame is rendered
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForUpdates();
      _loadSavedAccounts(prefillCredentials: !widget.addAccountMode);
    });
  }

  Future<void> _checkForUpdates() async {
    final hasUpdate = await UpdateService.checkForUpdate(force: true);

    if (!hasUpdate || !mounted) return;

    final locale = Localizations.localeOf(context).languageCode;
    final isZh = locale == 'zh';

    if (UpdateService.forceUpdate) {
      // Force update - non-dismissable dialog with download channels
      showUpdateDialog(context);
    } else {
      // Normal update - just show info toast
      AppToast.show(
        isZh
            ? '发现新版本 ${UpdateService.latestVersion}'
            : 'New version ${UpdateService.latestVersion} available',
        actionLabel: isZh ? '更新' : 'Update',
        onAction: () {
          if (mounted) showUpdateDialog(context);
        },
      );
    }
  }

  Future<void> _loadSavedAccounts({bool prefillCredentials = false}) async {
    final accounts = await ref.read(authProvider.notifier).getSavedAccounts();
    if (!mounted) return;

    final savedAccounts = accounts
        .map((account) => Map<String, dynamic>.from(account))
        .toList();

    if (prefillCredentials &&
        savedAccounts.isNotEmpty &&
        _emailController.text.isEmpty &&
        _passwordController.text.isEmpty &&
        !_isLoading) {
      final lastAccount = savedAccounts.last;
      final email = lastAccount['email'] as String?;
      final password = lastAccount['password'] as String?;

      if (email != null && password != null) {
        _emailController.text = email;
        _passwordController.text = password;
      }
    }

    setState(() => _savedAccounts = savedAccounts);
  }

  Future<void> _handleLogin() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final currentDomain = ref.read(domainProvider);
    final lineIndex = ref.read(domainListProvider).indexOf(currentDomain);
    final lineName = lineIndex >= 0 ? 'Line ${lineIndex + 1}' : 'Custom';
    setState(() => _isLoading = true);

    final success = await ref
        .read(authProvider.notifier)
        .login(email, password);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (success) {
      _navigateAfterAuthentication();
    } else {
      final error = ref.read(authProvider).error;
      final locale = Localizations.localeOf(context).languageCode;
      final isZh = locale == 'zh';
      final occurredAt = DateTime.now()
          .toLocal()
          .toIso8601String()
          .split('.')
          .first;

      final failureKind = classifyLoginFailure(error);
      final line = failureKind == LoginFailureKind.line;
      final credentials = failureKind == LoginFailureKind.credentials;
      final incomplete = error == 'protocol_error';
      final report = !line && !credentials && !incomplete;
      final message = switch ((incomplete, line, credentials)) {
        (true, _, _) =>
          isZh
              ? '账号信息不完整，未保存此次登录。请稍后重试。'
              : 'Account details were incomplete. Please try again later.',
        (_, true, _) =>
          isZh ? '当前线路连接失败，请换一条线路后重试。' : 'Try another line and sign in again.',
        (_, _, true) =>
          isZh
              ? '用户未注册或账号密码错误'
              : 'User not registered or incorrect credentials',
        _ =>
          isZh
              ? '暂时无法登录，请稍后重试或反馈此问题。'
              : 'Try again later or report this issue.',
      };
      final choice = await askLibrary(
        context,
        title: line
            ? (isZh ? '线路不可用' : 'Line unavailable')
            : (isZh ? '登录失败' : 'Login failed'),
        message: message,
        primary: line ? (isZh ? '切换线路' : 'Switch line') : (isZh ? '知道了' : 'OK'),
        secondary: line
            ? (isZh ? '关闭' : 'Close')
            : report
            ? (isZh ? '反馈此问题' : 'Report')
            : null,
      );
      if (!mounted) return;
      if (line && choice == true) {
        await showDialog<void>(
          context: context,
          builder: (_) => const DomainSelectionDialog(),
        );
      } else if (report && choice == false) {
        await openFeedbackForError(
          context,
          area: 'account',
          summary: isZh ? '登录失败，原因不明' : 'Login failed for an unknown reason',
          errorDetail:
              'Line: $lineName\nTime: $occurredAt\n${safeLoginErrorDetail(error, email, password)}',
        );
      }
    }
  }

  Future<void> _showSavedAccounts() async {
    final currentUserId = widget.addAccountMode
        ? ref.read(authProvider).user?.id.toString()
        : null;
    final result = await showAccountManagerSheet(
      context,
      currentUserId: currentUserId,
    );
    if (!mounted) return;

    await _loadSavedAccounts();
    if (!mounted) return;

    switch (result) {
      case AccountManagerResult.switched:
        _navigateAfterAuthentication();
      case AccountManagerResult.addAccount:
        _emailController.clear();
        _passwordController.clear();
        _emailFocusNode.requestFocus();
      case null:
        break;
    }
  }

  void _navigateAfterAuthentication() {
    if (widget.addAccountMode) {
      Navigator.of(context).pop(true);
    } else {
      Navigator.of(context).pushReplacementNamed(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isZh = l10n.locale.languageCode == 'zh';
    final night = Theme.of(context).brightness == Brightness.dark;
    final ink = night ? const Color(0xFFF3F6FF) : const Color(0xFF12244A);
    final muted = night ? const Color(0xFFABBAD8) : const Color(0xFF63718D);
    final accent = night ? AppColors.primaryDark : AppColors.primary;
    final line = ref
        .watch(domainListProvider)
        .indexOf(ref.watch(domainProvider));
    final name = _savedAccounts.lastOrNull?['name']?.toString().trim();
    final compact =
        MediaQuery.sizeOf(context).height < 700 ||
        MediaQuery.viewInsetsOf(context).bottom > 0;

    InputDecoration decoration(String label, IconData icon, {Widget? suffix}) {
      final border = UnderlineInputBorder(
        borderSide: BorderSide(color: muted.withValues(alpha: .28)),
      );
      return InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: muted, fontSize: 16),
        floatingLabelStyle: TextStyle(color: accent),
        filled: false,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        prefixIconConstraints: const BoxConstraints(minWidth: 40),
        prefixIcon: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Icon(icon, size: 22),
        ),
        prefixIconColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.focused) ? accent : muted,
        ),
        suffixIcon: suffix,
        border: border,
        enabledBorder: border,
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: accent, width: 1.6),
        ),
        errorMaxLines: 2,
      );
    }

    return LoginPage(
      network: TextButton.icon(
        onPressed: _isLoading
            ? null
            : () => showDialog<void>(
                context: context,
                builder: (_) => const DomainSelectionDialog(),
              ),
        style: TextButton.styleFrom(
          foregroundColor: night ? Colors.white : const Color(0xFF143D93),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        icon: const Icon(Icons.signal_cellular_alt_rounded, size: 19),
        label: Text(
          line < 0
              ? (isZh ? '自定义线路' : 'Custom')
              : (isZh ? '线路 ${line + 1}' : 'Line ${line + 1}'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      form: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 64),
              child: Text(
                l10n.get(
                  widget.addAccountMode ? 'add_account' : 'welcome_back',
                ),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  height: 1.28,
                  color: ink,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isZh ? '使用 Z 站官网账号登录' : 'Sign in with your Z Site account',
              style: TextStyle(color: muted, fontSize: 14),
            ),
            SizedBox(height: compact ? 12 : 24),
            TextFormField(
              controller: _emailController,
              focusNode: _emailFocusNode,
              readOnly: _isLoading,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              autocorrect: false,
              style: TextStyle(color: ink),
              decoration: decoration(
                l10n.get('email'),
                Icons.mail_outline_rounded,
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isEmpty) return l10n.get('enter_email');
                if (!email.contains('@')) return l10n.get('valid_email');
                return null;
              },
            ),
            SizedBox(height: compact ? 8 : 16),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              readOnly: _isLoading,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _handleLogin(),
              scrollPadding: const EdgeInsets.only(bottom: 112),
              style: TextStyle(color: ink),
              decoration: decoration(
                l10n.get('password'),
                Icons.lock_outline_rounded,
                suffix: IconButton(
                  tooltip: _obscurePassword
                      ? (isZh ? '显示密码' : 'Show password')
                      : (isZh ? '隐藏密码' : 'Hide password'),
                  color: muted,
                  iconSize: 21,
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return l10n.get('enter_password');
                }
                if (value.length < 6) return l10n.get('password_min_length');
                return null;
              },
            ),
            SizedBox(height: compact ? 24 : 36),
            FilledButton(
              onPressed: _isLoading ? null : _handleLogin,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.primary.withValues(
                  alpha: .75,
                ),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(9),
                    bottomRight: Radius.circular(9),
                    topRight: Radius.circular(28),
                    bottomLeft: Radius.circular(28),
                  ),
                ),
                textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontSize: 17,
                  letterSpacing: isZh ? 3 : .2,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: _isLoading
                  ? SizedBox.square(
                      dimension: 21,
                      child: CircularProgressIndicator(
                        semanticsLabel: isZh ? '正在登录' : 'Signing in',
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(l10n.login),
            ),
            const SizedBox(height: 12),
            if (_savedAccounts.isNotEmpty)
              TextButton.icon(
                onPressed: _isLoading ? null : _showSavedAccounts,
                icon: const Icon(Icons.manage_accounts_outlined, size: 20),
                style: TextButton.styleFrom(foregroundColor: accent),
                label: Text(
                  name == null || name.isEmpty
                      ? l10n.get('manage_accounts')
                      : '${l10n.get('manage_accounts')} · $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            TextButton(
              onPressed: _isLoading
                  ? null
                  : () => Navigator.of(
                      context,
                    ).pushReplacementNamed(AppRoutes.home),
              style: TextButton.styleFrom(foregroundColor: muted),
              child: Text(isZh ? '跳过登录，先逛逛' : 'Skip login, explore first'),
            ),
          ],
        ),
      ),
    );
  }
}

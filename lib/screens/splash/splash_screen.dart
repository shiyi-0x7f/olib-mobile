import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart' show ZLibraryApi;
import '../../providers/auth_provider.dart';
import '../../providers/domain_provider.dart';
import '../../providers/speed_test_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/download_permissions.dart';
import '../../widgets/library_dialog.dart';
import '../../widgets/domain_selector.dart';
import 'splash_artwork.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

enum _LineAction { retry, proceed }

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _retrying = false;
  final _packageInfo = PackageInfo.fromPlatform();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(speedTestProvider.notifier).runTest();
    });
    _initialize();
  }

  Future<bool> _confirmFileAccess() async {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return false;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final result = await askLibrary(
      context,
      title: isZh ? '设置下载权限' : 'Set up downloads',
      message: isZh
          ? '允许访问所有文件后，可在 Download/Olib 保存和恢复图书。也可以下载时再授权。'
          : 'Allow access to all files to save and restore books in Download/Olib. You can also grant access when downloading.',
      secondary: isZh ? '稍后再说' : 'Later',
      primary: isZh ? '去设置' : 'Open settings',
    );
    return result ?? false;
  }

  Future<void> _initialize() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await const DownloadPermissions().requestOnFirstLaunch(
      confirmFileAccess: _confirmFileAccess,
    );
    if (!mounted) return;

    // Step 1: Check network on the current line
    var networkOk = await _checkNetwork();
    if (!mounted) return;

    if (!networkOk) {
      setState(() => _retrying = true);
      await Future.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      networkOk = await _checkNetwork();
    }

    // Still unreachable — prompt user to switch line before continuing.
    while (!networkOk && mounted) {
      final action = await _showLineUnavailableDialog();
      if (!mounted) return;
      if (action == _LineAction.proceed) break;
      setState(() => _retrying = false);
      networkOk = await _checkNetwork();
    }

    // Step 2: Wait for auth state
    if (!mounted) return;
    if (_retrying) setState(() => _retrying = false);
    await _waitForAuth();
  }

  Future<_LineAction?> _showLineUnavailableDialog() async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    return showLibraryDialog<_LineAction>(
      context,
      dismissible: false,
      builder: (ctx) => LibraryDialog(
        title: isZh ? '线路不可用' : 'Line unavailable',
        content: Text(
          isZh
              ? '暂时无法连接图书馆，请重试或切换线路。'
              : 'Cannot reach the library. Retry or switch lines.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, _LineAction.proceed),
            child: Text(isZh ? '仍然继续' : 'Continue anyway'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, _LineAction.retry),
            child: Text(isZh ? '重试' : 'Retry'),
          ),
          FilledButton(
            onPressed: () async {
              await showDialog(
                context: ctx,
                builder: (_) => const DomainSelectionDialog(),
              );
              if (ctx.mounted) Navigator.pop(ctx, _LineAction.retry);
            },
            child: Text(isZh ? '切换线路' : 'Switch line'),
          ),
        ],
      ),
    );
  }

  Future<bool> _checkNetwork() async {
    final latency = await ZLibraryApi.probeDomain(ref.read(domainProvider));
    return latency != null;
  }

  Future<void> _waitForAuth() async {
    // Wait for auth state to finish loading (max 10 seconds)
    int attempts = 0;
    while (mounted && attempts < 20) {
      final authState = ref.read(authProvider);
      if (!authState.isLoading) {
        if (!mounted) return;
        if (authState.isAuthenticated) {
          Navigator.of(context).pushReplacementNamed(AppRoutes.home);
        } else {
          Navigator.of(context).pushReplacementNamed(AppRoutes.login);
        }
        return;
      }
      await Future.delayed(const Duration(milliseconds: 500));
      attempts++;
    }

    // Timeout - go to login
    if (mounted) {
      Navigator.of(context).pushReplacementNamed(AppRoutes.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: _packageInfo,
      builder: (context, snapshot) =>
          SplashArtwork(retrying: _retrying, version: snapshot.data?.version),
    );
  }
}

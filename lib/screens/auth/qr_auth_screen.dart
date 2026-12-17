import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/backend_auth_provider.dart';
import '../../widgets/library_panorama.dart';
import '../../widgets/loading_widget.dart';
import '../../widgets/empty_state.dart';

/// 微信扫码授权页面
class QrAuthScreen extends ConsumerStatefulWidget {
  const QrAuthScreen({super.key});

  @override
  ConsumerState<QrAuthScreen> createState() => _QrAuthScreenState();
}

class _QrAuthScreenState extends ConsumerState<QrAuthScreen> {
  late final BackendAuthNotifier _auth;
  bool _loading = true;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _auth = ref.read(backendAuthProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  Future<void> _refresh() async {
    if (_finished || ref.read(backendAuthProvider).isAuthorized) return;
    setState(() => _loading = true);
    await _auth.fetchQrCode();
    if (!mounted || _finished) return;
    _auth.startPolling();
    setState(() => _loading = false);
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (!MediaQuery.disableAnimationsOf(context)) {
        await Future<void>.delayed(const Duration(milliseconds: 450));
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(backendAuthProvider);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final small = MediaQuery.sizeOf(context).height < 670;
    if (state.isAuthorized) _finish();
    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (popped) {
          _finished = true;
          _auth.stopPolling();
        }
      },
      child: Scaffold(
        backgroundColor: LibraryPanorama.paper(context),
        appBar: LibraryAppBar(
          title: zh ? '微信授权' : 'WeChat',
          compact: small,
          focus: .65,
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(24, 16, 24, small ? 16 : 62),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: state.isAuthorized
                    ? EmptyState(
                        icon: Icons.check_rounded,
                        title: zh ? '授权成功' : 'Authorized',
                      )
                    : _prompt(state, zh, small),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _prompt(BackendAuthState state, bool zh, bool small) {
    final url = state.qrUrl;
    final expired = state.error == 'qr_expired';
    final ready =
        !_loading && state.error == null && url != null && url.isNotEmpty;
    final side = (MediaQuery.sizeOf(context).width - 64).clamp(
      0.0,
      small ? 204.0 : 264.0,
    );
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          zh
              ? (_auth.lastAuthorizedAt() == null ? '用微信扫码' : '请重新扫码授权')
              : 'Scan with WeChat',
          textAlign: TextAlign.center,
          style: LibraryPanorama.titleStyle(context).copyWith(fontSize: 22),
        ),
        const SizedBox(height: 8),
        Text(
          zh
              ? '授权后可提交反馈、查看处理进度'
              : 'Authorize to send feedback and track replies.',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted, height: 1.5),
        ),
        const SizedBox(height: 26),
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          child: SizedBox(
            key: ValueKey((_loading, state.error, url)),
            width: side,
            height: ready ? side : 160,
            child: _loading
                ? LoadingWidget(message: zh ? '正在获取二维码' : 'Loading code')
                : ready
                ? _code(url, zh)
                : EmptyState(
                    icon: expired
                        ? Icons.timer_off_outlined
                        : Icons.cloud_off_outlined,
                    title: expired
                        ? (zh ? '二维码已过期' : 'Code expired')
                        : (zh ? '暂时无法获取二维码' : 'Code unavailable'),
                  ),
          ),
        ),
        if (ready) ...[
          const SizedBox(height: 16),
          Text(
            zh ? '扫码将关注公众号' : 'Scanning follows the official account.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 13),
          ),
        ],
        if (!_loading)
          TextButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded, size: 19),
            label: Text(
              ready || expired
                  ? (zh ? '刷新二维码' : 'Refresh code')
                  : (zh ? '重试' : 'Retry'),
            ),
          ),
      ],
    );
  }

  Widget _code(String url, bool zh) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
    ),
    padding: const EdgeInsets.all(18),
    child: Image.network(
      url,
      fit: BoxFit.contain,
      semanticLabel: zh ? '微信授权二维码' : 'WeChat authorization code',
      frameBuilder: (context, child, frame, sync) => frame == null
          ? const Center(child: CircularProgressIndicator())
          : child,
      errorBuilder: (_, _, _) => Center(
        child: Text(
          zh ? '二维码加载失败' : 'Image unavailable',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.black87),
        ),
      ),
    ),
  );
}

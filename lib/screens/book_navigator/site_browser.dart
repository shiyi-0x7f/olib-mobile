import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../services/weread/weread_launcher.dart';
import '../../utils/locale_utils.dart';
import '../../widgets/app_toast.dart';
import '../reader/reader_frame.dart';
import 'book_site.dart';

enum _Action { refresh, copy, browser, close }

class SiteBrowser extends StatefulWidget {
  const SiteBrowser({super.key, required this.site});
  final BookSite site;

  @override
  State<SiteBrowser> createState() => _SiteBrowserState();
}

class _SiteBrowserState extends State<SiteBrowser> {
  InAppWebViewController? _controller;
  late final Widget _page = _webView();
  late Uri _current = Uri.parse(widget.site.url);
  bool _loading = true;
  bool _failed = false;
  bool _canGoBack = false;
  bool _goingBack = false;
  int _progress = 0;

  void _remember(Uri? url) {
    if (url != null && BookSite.isWebUrl(url) && !BookSite.isWeRead(url)) {
      _current = url;
    }
  }

  Future<void> _historyChanged(
    InAppWebViewController controller,
    Uri? url,
  ) async {
    if (!mounted) return;
    final oldHost = _current.host;
    _remember(url);
    if (_current.host != oldHost) setState(() {});
    try {
      final back = await controller.canGoBack();
      if (mounted && _canGoBack != back) setState(() => _canGoBack = back);
    } on PlatformException catch (error) {
      debugPrint('Web history unavailable: ${error.code}');
    }
  }

  Future<void> _back() async {
    final controller = _controller;
    if (_goingBack || controller == null) return;
    _goingBack = true;
    try {
      if (await controller.canGoBack()) {
        if (mounted) await controller.goBack();
      } else if (mounted) {
        Navigator.of(context).pop();
      }
    } on PlatformException {
      if (mounted) Navigator.of(context).pop();
    } finally {
      _goingBack = false;
    }
  }

  void _fail() {
    if (!mounted) return;
    setState(() {
      _failed = true;
      _loading = false;
    });
  }

  Future<void> _refresh() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      if (_failed) {
        await controller.loadUrl(
          urlRequest: URLRequest(url: WebUri(_current.toString())),
        );
      } else {
        await controller.reload();
      }
    } on PlatformException {
      _fail();
    }
  }

  Future<void> _select(_Action action) async {
    final t = AppLocalizations.of(context);
    final zh = isZhLocale(context);
    switch (action) {
      case _Action.refresh:
        await _refresh();
      case _Action.close:
        Navigator.of(context).pop();
      case _Action.copy:
        try {
          await Clipboard.setData(ClipboardData(text: _current.toString()));
          AppToast.success(zh ? '已复制链接' : 'Link copied');
        } on PlatformException {
          AppToast.error(zh ? '复制失败，请重试' : 'Could not copy the link');
        }
      case _Action.browser:
        try {
          if (!await launchUrl(
            _current,
            mode: LaunchMode.externalApplication,
          )) {
            AppToast.error(t.get('open_link_failed'));
          }
        } on Exception {
          AppToast.error(t.get('open_link_failed'));
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = isZhLocale(context);
    final available = InAppWebViewPlatform.instance != null;
    final external = zh ? '用浏览器打开' : 'Open in browser';
    return PopScope<void>(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _canGoBack) _back();
      },
      child: ReaderFrame(
        title: _current.host == Uri.parse(widget.site.url).host
            ? widget.site.name
            : _current.host,
        showReaderControls: false,
        loading: available && _loading,
        failed: _failed,
        progress: _progress / 100,
        onReload: _refresh,
        actions: [
          PopupMenuButton<_Action>(
            onSelected: _select,
            itemBuilder: (_) => [
              if (available)
                PopupMenuItem(
                  value: _Action.refresh,
                  child: Text(zh ? '刷新' : 'Refresh'),
                ),
              PopupMenuItem(
                value: _Action.copy,
                child: Text(zh ? '复制链接' : 'Copy link'),
              ),
              PopupMenuItem(value: _Action.browser, child: Text(external)),
              PopupMenuItem(
                value: _Action.close,
                child: Text(zh ? '关闭网页' : 'Close page'),
              ),
            ],
          ),
        ],
        child: available
            ? _page
            : Center(
                child: TextButton.icon(
                  icon: const Icon(Icons.open_in_browser_rounded),
                  label: Text(external),
                  onPressed: () => _select(_Action.browser),
                ),
              ),
      ),
    );
  }

  Widget _webView() => InAppWebView(
    initialUrlRequest: URLRequest(url: WebUri(widget.site.url)),
    initialSettings: InAppWebViewSettings(
      useShouldOverrideUrlLoading: true,
      allowFileAccess: false,
      allowContentAccess: false,
      displayZoomControls: false,
    ),
    onWebViewCreated: (controller) => _controller = controller,
    shouldOverrideUrlLoading: (_, action) async {
      final url = action.request.url;
      if (url == null || !BookSite.isWebUrl(url)) {
        return NavigationActionPolicy.CANCEL;
      }
      if (BookSite.isWeRead(url)) {
        if (mounted && action.isForMainFrame && action.hasGesture != false) {
          await openWeReadApp(context);
        }
        return NavigationActionPolicy.CANCEL;
      }
      return NavigationActionPolicy.ALLOW;
    },
    onLoadStart: (_, url) {
      if (!mounted) return;
      _remember(url);
      setState(() {
        _loading = true;
        _failed = false;
        _progress = 0;
      });
    },
    onUpdateVisitedHistory: (controller, url, _) =>
        _historyChanged(controller, url),
    onLoadStop: (controller, url) {
      if (!mounted) return;
      setState(() => _loading = false);
      _historyChanged(controller, url);
    },
    onProgressChanged: (_, progress) {
      if (mounted && _loading) setState(() => _progress = progress);
    },
    onReceivedError: (_, request, error) {
      if (request.isForMainFrame == true &&
          error.type != WebResourceErrorType.CANCELLED) {
        _remember(request.url);
        _fail();
      }
    },
    onReceivedHttpError: (_, request, response) {
      if (request.isForMainFrame == true && (response.statusCode ?? 0) >= 400) {
        _remember(request.url);
        _fail();
      }
    },
  );
}

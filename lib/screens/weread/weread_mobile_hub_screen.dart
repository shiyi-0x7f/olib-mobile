import 'dart:io';

import 'package:dio/dio.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/download_provider.dart';
import '../../providers/weread_provider.dart';
import '../../providers/weread_qr_login_provider.dart';
import '../../services/weread/weread_mobile_client.dart';
import '../../utils/share_utils.dart';
import '../../widgets/library_panorama.dart';
import 'widgets/download_picker.dart';

/// WeRead account connection and personal book import.
class WereadMobileHubScreen extends ConsumerStatefulWidget {
  final String? initialFilePath;

  const WereadMobileHubScreen({super.key, this.initialFilePath});

  @override
  ConsumerState<WereadMobileHubScreen> createState() =>
      _WereadMobileHubScreenState();
}

class _WereadMobileHubScreenState extends ConsumerState<WereadMobileHubScreen> {
  final _qrShareKey = GlobalKey();
  late Future<bool> _connected;
  CancelToken? _uploadCancel;
  File? _file;
  String? _fileName;
  double? _progress;
  bool _uploading = false;
  String? _message;
  WereadImportResult? _result;

  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    _connected = ref.read(wereadMobileClientProvider).isConnected;
    if (widget.initialFilePath != null) {
      _file = File(widget.initialFilePath!);
      _fileName = widget.initialFilePath!.replaceAll('\\', '/').split('/').last;
    }
  }

  @override
  void dispose() {
    // 扫码登录由 wereadQrLoginProvider 全局保活：离开页面不中断，电脑上的二维码保留
    _uploadCancel?.cancel();
    super.dispose();
  }

  void _startLogin() {
    setState(() => _message = null);
    ref.read(wereadQrLoginProvider.notifier).start();
  }

  Future<void> _shareQrImage() async {
    if (ref.read(wereadQrLoginProvider).qr == null) return;
    try {
      await ShareUtils.captureAndShare(
        _qrShareKey,
        filePrefix: 'olib_weread_login',
      );
    } catch (error) {
      debugPrint('Could not share WeChat QR: ${error.runtimeType}');
      if (mounted) {
        setState(
          () => _message = AppLocalizations.of(
            context,
          ).get('weread_mobile_share_failed'),
        );
      }
    }
  }

  Future<void> _disconnect() async {
    ref.read(wereadQrLoginProvider.notifier).cancel();
    try {
      await ref.read(wereadMobileClientProvider).disconnect();
      ref.read(wereadConnectionProvider.notifier).setConnected(false);
      if (mounted) {
        setState(() {
          _connected = Future.value(false);
          _message = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _message = 'Could not disconnect: ${error.runtimeType}');
      }
    }
  }

  Future<void> _pickFile() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: WereadMobileClient.importFormats,
      );
      if (!mounted || picked == null) return;
      if (picked.path == null) {
        setState(() => _message = 'The selected file is unavailable');
        return;
      }
      setState(() {
        _file = File(picked.path!);
        _fileName = picked.name;
        _message = null;
        _result = null;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = 'Could not select file: ${error.runtimeType}',
        );
      }
    }
  }

  Future<void> _pickDownload() async {
    final t = AppLocalizations.of(context);
    final choice = await showModalBottomSheet<DownloadTask>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const DownloadPicker(),
    );
    if (!mounted || choice == null) return;
    final file = File(choice.filePath!);
    final stat = await file.stat();
    if (!mounted) return;
    if (stat.type != FileSystemEntityType.file ||
        !WereadMobileClient.canImport(file.path, stat.size)) {
      setState(() => _message = t.get('weread_import_file_missing'));
      return;
    }
    setState(() {
      _file = file;
      _fileName = file.uri.pathSegments.last;
      _message = null;
      _result = null;
    });
  }

  Future<void> _import() async {
    final file = _file;
    final name = _fileName;
    if (file == null || name == null || _uploading) return;
    final token = CancelToken();
    _uploadCancel = token;
    setState(() {
      _uploading = true;
      _progress = 0;
      _message = null;
      _result = null;
    });
    try {
      final result = await ref
          .read(wereadMobileClientProvider)
          .importBook(
            file,
            name,
            cancelToken: token,
            onProgress: (sent, total) {
              if (mounted && total > 0) {
                setState(() => _progress = sent / total);
              }
            },
          );
      if (mounted) {
        setState(() {
          _result = result;
          _message = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = error is WereadMobileException
              ? error.message
              : 'Import failed: ${error.runtimeType}',
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _openImported() async {
    final uri = _result?.deepLink;
    if (uri == null) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        await AndroidIntent(
          action: 'android.intent.action.VIEW',
          data: uri.toString(),
          package: 'com.tencent.weread',
        ).launch();
        return;
      }
      if (await launchUrl(
        uri,
        mode: LaunchMode.externalNonBrowserApplication,
      )) {
        return;
      }
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (error) {
      debugPrint('Failed to open imported WeRead book: ${error.runtimeType}');
    }
    if (mounted) {
      setState(() => _message = 'Could not open weread');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final login = ref.watch(wereadQrLoginProvider);
    // 扫码登录在全局完成（可能发生在离开本页期间），连上后切到已连接视图
    ref.listen(wereadConnectionProvider, (prev, next) {
      if (next.valueOrNull == true && prev?.valueOrNull != true) {
        setState(() {
          _connected = Future.value(true);
        });
      }
    });
    return Scaffold(
      backgroundColor: LibraryPanorama.paper(context),
      appBar: LibraryAppBar(
        title: t.get('weread_mobile_title'),
        compact: login.qr != null,
        focus: -.36,
      ),
      body: !_supported
          ? Center(child: Text(t.get('weread_mobile_platform')))
          : FutureBuilder<bool>(
              future: _connected,
              builder: (context, snapshot) {
                if (!snapshot.hasData && !snapshot.hasError) {
                  return const Center(child: CircularProgressIndicator());
                }
                final connected = snapshot.data == true;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(22, 16, 22, 40),
                  children: [
                    if (connected)
                      ..._importPanel(t, cs)
                    else ...[
                      if (login.qr == null)
                        Text(
                          t.get('weread_mobile_scan_intro'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: cs.onSurfaceVariant,
                                height: 1.65,
                              ),
                        ),
                      if (login.qr != null && login.relayCode != null)
                        ..._relayedQr(t, cs, login)
                      else if (login.qr != null)
                        ..._phoneQr(t, cs, login),
                      const SizedBox(height: 22),
                      if (login.qr == null)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          onPressed: login.phase == WereadQrPhase.loading
                              ? null
                              : _startLogin,
                          icon: login.phase == WereadQrPhase.loading
                              ? const SizedBox.square(
                                  dimension: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.qr_code_rounded),
                          label: Text(t.get('weread_mobile_scan')),
                        )
                      else
                        TextButton.icon(
                          onPressed: login.phase == WereadQrPhase.loading
                              ? null
                              : _startLogin,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: Text(t.get('weread_mobile_scan')),
                        ),
                      if (login.error != null) ...[
                        const SizedBox(height: 16),
                        SelectableText(
                          login.error!,
                          style: TextStyle(color: cs.error),
                        ),
                      ],
                    ],
                    if (_message != null) ...[
                      const SizedBox(height: 16),
                      Text(_message!, style: TextStyle(color: cs.error)),
                    ],
                  ],
                );
              },
            ),
    );
  }

  List<Widget> _importPanel(AppLocalizations t, ColorScheme cs) {
    final theme = Theme.of(context);
    Widget source(IconData icon, String label, VoidCallback onTap) => ListTile(
      enabled: !_uploading,
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      leading: Icon(icon, color: cs.primary),
      title: Text(label, style: theme.textTheme.titleSmall),
      trailing: const Icon(Icons.chevron_right_rounded, size: 19),
    );
    return [
      Text(
        t.get('weread_import_title'),
        style: LibraryPanorama.titleStyle(context).copyWith(fontSize: 22),
      ),
      const SizedBox(height: 9),
      Text(
        t.get('weread_import_hint'),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: cs.onSurfaceVariant,
          height: 1.6,
        ),
      ),
      const SizedBox(height: 20),
      Material(
        color: theme.brightness == Brightness.dark
            ? const Color(0xff172641)
            : Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            source(
              Icons.download_done_rounded,
              t.get('weread_import_choose_download'),
              _pickDownload,
            ),
            const Divider(indent: 56, height: 1),
            source(
              Icons.folder_outlined,
              t.get('weread_import_choose'),
              _pickFile,
            ),
          ],
        ),
      ),
      if (_fileName != null) ...[
        const SizedBox(height: 20),
        if (_result != null)
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            tileColor: cs.primary.withValues(alpha: .08),
            leading: Icon(
              Icons.check_circle_outline_rounded,
              color: cs.primary,
            ),
            title: Text(t.get('weread_import_success')),
            subtitle: Text(
              _fileName!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: _openImported,
          )
        else ...[
          Text(
            _fileName!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: LibraryPanorama.ink(context),
            ),
          ),
          const SizedBox(height: 14),
          if (_uploading) ...[
            LinearProgressIndicator(
              value: _progress,
              borderRadius: BorderRadius.circular(5),
              minHeight: 6,
            ),
            TextButton(
              onPressed: () => _uploadCancel?.cancel(),
              child: Text(t.get('weread_import_cancel')),
            ),
          ] else
            FilledButton.icon(
              onPressed: _import,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: Text(t.get('weread_import_start')),
            ),
        ],
      ],
      const SizedBox(height: 30),
      const Divider(height: 1),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.link_rounded, color: cs.primary),
        title: Text(
          t.get('weread_mobile_connected'),
          style: theme.textTheme.titleSmall,
        ),
        trailing: TextButton(
          onPressed: _uploading ? null : _disconnect,
          child: Text(t.get('weread_mobile_disconnect')),
        ),
      ),
    ];
  }

  /// 二维码已推到电脑：本机只显示识别码，请用户扫电脑屏幕
  List<Widget> _relayedQr(
    AppLocalizations t,
    ColorScheme cs,
    WereadQrLoginState login,
  ) => [
    const SizedBox(height: 18),
    Card(
      color: cs.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Text(
              t.get('weread_relay_code_label'),
              style: TextStyle(color: cs.onPrimaryContainer),
            ),
            Text(
              login.relayCode!,
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: 8,
                color: cs.onPrimaryContainer,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              t.get(
                login.phase == WereadQrPhase.scanned
                    ? 'weread_mobile_scanned'
                    : 'weread_relay_code_hint',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: cs.onPrimaryContainer),
            ),
          ],
        ),
      ),
    ),
    TextButton(
      onPressed: () => ref.read(wereadQrLoginProvider.notifier).showOnPhone(),
      child: Text(t.get('weread_relay_show_on_phone')),
    ),
  ];

  /// 二维码只在本机显示（未配对电脑 / 电脑不在线 / 用户改为本机）：可分享到其他设备
  List<Widget> _phoneQr(
    AppLocalizations t,
    ColorScheme cs,
    WereadQrLoginState login,
  ) => [
    const SizedBox(height: 18),
    Center(
      child: RepaintBoundary(
        key: _qrShareKey,
        child: ColoredBox(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: QrImageView(data: login.qr!.confirmUrl, size: 220),
          ),
        ),
      ),
    ),
    const SizedBox(height: 10),
    Center(
      child: Text(
        t.get(
          login.phase == WereadQrPhase.scanned
              ? 'weread_mobile_scanned'
              : 'weread_mobile_waiting',
        ),
      ),
    ),
    if (login.relayIssue != WereadRelayIssue.none) ...[
      const SizedBox(height: 6),
      Text(
        login.relayIssue == WereadRelayIssue.outdated
            ? t.get('weread_relay_outdated')
            : '${t.get('weread_relay_failed')}'
                  '${login.relayDetail != null ? '：${login.relayDetail}' : ''}',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
      ),
    ],
    OutlinedButton.icon(
      onPressed: _shareQrImage,
      icon: const Icon(Icons.share_outlined),
      label: Text(t.get('weread_mobile_share_qr')),
    ),
    Text(
      t.get('weread_mobile_same_device_hint'),
      style: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
    ),
  ];
}

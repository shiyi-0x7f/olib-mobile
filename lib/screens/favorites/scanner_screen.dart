import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:permission_handler/permission_handler.dart';

import '../../widgets/empty_state.dart';
import '../../widgets/library_panorama.dart';
import '../../widgets/loading_widget.dart';
import '../../l10n/app_localizations.dart';

class ScannerScreen extends StatefulWidget {
  /// 底部提示浮层文案（如「对准电脑上的无线传书二维码」）；默认扫描书单。
  final String? hint;

  const ScannerScreen({super.key, this.hint});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen>
    with WidgetsBindingObserver {
  bool _handled = false;
  bool _settings = false;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _settings && mounted) {
      _settings = false;
      _retry();
    }
  }

  void _retry() => setState(() => _attempt++);

  Future<void> _settingsPage() async {
    _settings = true;
    try {
      if (await openAppSettings()) return;
    } catch (e) {
      debugPrint('Opening camera settings failed: ${e.runtimeType}');
    }
    _settings = false;
    if (mounted) _retry();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final zh = t.locale.languageCode == 'zh';
    final title = widget.hint == null
        ? t.get('import_from_scan')
        : t.get('desktop_link_pair');
    return Scaffold(
      backgroundColor: LibraryPanorama.paper(context),
      appBar: LibraryAppBar(title: title, compact: true),
      body: MobileScanner(
        key: ValueKey(_attempt),
        onDetect: (capture) {
          if (!mounted ||
              _handled ||
              ModalRoute.of(context)?.isCurrent != true) {
            return;
          }
          for (final barcode in capture.barcodes) {
            final raw = barcode.rawValue?.trim();
            if (raw == null || raw.isEmpty) continue;
            _handled = true;
            Navigator.pop(context, raw);
            break;
          }
        },
        placeholderBuilder: (_) =>
            LoadingWidget(message: zh ? '正在打开相机' : 'Opening camera'),
        errorBuilder: (_, error) {
          final denied =
              error.errorCode == MobileScannerErrorCode.permissionDenied;
          return SafeArea(
            child: EmptyState(
              icon: Icons.no_photography_outlined,
              title: denied
                  ? (zh ? '需要相机权限' : 'Camera access needed')
                  : (zh ? '无法打开相机' : 'Camera unavailable'),
              message: denied
                  ? (zh
                        ? '在系统设置中允许 Olib 使用相机后即可扫码。'
                        : 'Allow camera access in Settings to scan a code.')
                  : null,
              action: Wrap(
                alignment: WrapAlignment.center,
                children: [
                  if (denied)
                    TextButton(onPressed: _retry, child: Text(t.get('retry'))),
                  FilledButton(
                    onPressed: denied ? _settingsPage : _retry,
                    child: Text(
                      denied ? (zh ? '打开设置' : 'Settings') : t.get('retry'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
        overlayBuilder: (_, box) => _Viewfinder(
          hint:
              widget.hint ??
              (zh
                  ? '将书单二维码放入框内'
                  : 'Align the book list QR code inside the frame'),
        ),
      ),
    );
  }
}

class _Viewfinder extends StatefulWidget {
  const _Viewfinder({required this.hint});
  final String hint;
  @override
  State<_Viewfinder> createState() => _ViewfinderState();
}

class _ViewfinderState extends State<_Viewfinder>
    with SingleTickerProviderStateMixin {
  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep.stop();
      _sweep.value = 0;
    } else if (!_sweep.isAnimating) {
      _sweep.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Column(
        children: [
          Expanded(
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: _ScanWindow(
                  _sweep,
                  Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            color: Colors.black54,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                child: Text(
                  widget.hint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanWindow extends CustomPainter {
  _ScanWindow(this.sweep, this.color) : super(repaint: sweep);
  final Animation<double> sweep;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final side = (size.shortestSide * .72).clamp(0.0, 300.0);
    final frame = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: side,
      height: side,
    );
    final window = RRect.fromRectAndRadius(frame, const Radius.circular(22));
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRRect(window),
      Paint()..color = Colors.black54,
    );
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final corner in [
      frame.topLeft,
      frame.topRight,
      frame.bottomLeft,
      frame.bottomRight,
    ]) {
      canvas.save();
      canvas.translate(corner.dx, corner.dy);
      canvas.scale(
        corner.dx < frame.center.dx ? 1 : -1,
        corner.dy < frame.center.dy ? 1 : -1,
      );
      canvas.drawPath(
        Path()
          ..moveTo(0, 42)
          ..lineTo(0, 22)
          ..quadraticBezierTo(0, 0, 22, 0)
          ..lineTo(42, 0),
        paint,
      );
      canvas.restore();
    }
    if (!sweep.isAnimating || side < 48) return;
    final y =
        frame.top + 22 + (side - 44) * Curves.easeInOut.transform(sweep.value);
    canvas.drawLine(
      Offset(frame.left + 10, y),
      Offset(frame.right - 10, y),
      Paint()
        ..strokeWidth = 2
        ..shader = LinearGradient(
          colors: [
            color.withValues(alpha: 0),
            Colors.white,
            color.withValues(alpha: 0),
          ],
        ).createShader(frame),
    );
  }

  @override
  bool shouldRepaint(_ScanWindow oldDelegate) =>
      oldDelegate.color != color || oldDelegate.sweep != sweep;
}

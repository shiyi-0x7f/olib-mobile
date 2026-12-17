import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Three leaves of a book turn together, with a static mark for reduced motion.
class LoadingWidget extends StatefulWidget {
  final String? message;

  const LoadingWidget({super.key, this.message});

  @override
  State<LoadingWidget> createState() => _LoadingWidgetState();
}

class _LoadingWidgetState extends State<LoadingWidget>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.stop();
      _turn.value = .36;
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      label:
          widget.message ??
          MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
      excludeSemantics: true,
      child: Center(
        heightFactor: 1,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                child: CustomPaint(
                  size: const Size(46, 32),
                  painter: _TurningPages(_turn, theme.colorScheme.primary),
                ),
              ),
              if (widget.message != null) ...[
                const SizedBox(height: 14),
                Text(
                  widget.message!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TurningPages extends CustomPainter {
  _TurningPages(this.turn, this.color) : super(repaint: turn);
  final Animation<double> turn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(23, 6);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round;
    for (final side in [-1.0, 1.0]) {
      final page = Path()
        ..moveTo(0, 4)
        ..quadraticBezierTo(8 * side, -1, 20 * side, 0)
        ..relativeLineTo(0, 19)
        ..quadraticBezierTo(8 * side, 18, 0, 23)
        ..close();
      canvas.drawPath(page, Paint()..color = color.withValues(alpha: .08));
      canvas.drawPath(page, stroke);
    }
    for (var i = 0; i < 3; i++) {
      final angle =
          math.pi *
          Curves.easeInOut.transform(
            ((turn.value - .12 * i) / .76).clamp(0.0, 1.0),
          );
      final x = math.cos(angle) * 19;
      final h = math.sin(angle) * 8;
      final leaf = Path()
        ..moveTo(0, 4)
        ..quadraticBezierTo(x * .55, -h, x, 1 - h * .6)
        ..relativeLineTo(0, 18)
        ..quadraticBezierTo(x * .55, 18 - h, 0, 23)
        ..close();
      canvas.drawPath(
        leaf,
        Paint()..color = color.withValues(alpha: .24 + .15 * i),
      );
    }
  }

  @override
  bool shouldRepaint(_TurningPages oldDelegate) =>
      oldDelegate.color != color || oldDelegate.turn != turn;
}

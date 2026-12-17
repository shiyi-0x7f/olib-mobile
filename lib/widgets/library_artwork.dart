import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Both the launch screen and the login page crop the same 1:2 painting.
class LibraryLandscape extends StatefulWidget {
  const LibraryLandscape({super.key});

  @override
  State<LibraryLandscape> createState() => _LibraryLandscapeState();
}

class _LibraryLandscapeState extends State<LibraryLandscape>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
    value: .45,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.stop();
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final night = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          night ? 'assets/splash/night.webp' : 'assets/splash/day.webp',
          fit: BoxFit.fill,
          excludeFromSemantics: true,
          gaplessPlayback: true,
        ),
        RepaintBoundary(
          child: CustomPaint(painter: _LakePainter(_motion, night)),
        ),
      ],
    );
  }
}

class LibraryWordmark extends StatelessWidget {
  const LibraryWordmark({super.key, required this.ink});
  final Color ink;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Olib',
    child: CustomPaint(size: const Size(128, 54), painter: _Wordmark(ink)),
  );
}

// The dot echoes the rising sun in the illustration.
class _Wordmark extends CustomPainter {
  const _Wordmark(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.5
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(const Offset(26, 28), 21, pen);
    canvas.drawPath(
      Path()
        ..moveTo(62, 5)
        ..lineTo(62, 41)
        ..quadraticBezierTo(62, 49, 68, 49),
      pen,
    );
    canvas.drawLine(const Offset(81, 21), const Offset(81, 49), pen);
    canvas.drawLine(const Offset(97, 5), const Offset(97, 35), pen);
    canvas.drawCircle(const Offset(110.5, 35.5), 13.5, pen);
    canvas.drawCircle(
      const Offset(81, 7),
      5,
      Paint()..color = const Color(0xFFFFAF52),
    );
  }

  @override
  bool shouldRepaint(_Wordmark oldDelegate) => oldDelegate.ink != ink;
}

class _LakePainter extends CustomPainter {
  _LakePainter(this.motion, this.night) : super(repaint: motion);

  final Animation<double> motion;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    // Both paintings share a 1:2 canvas and the same horizon.
    canvas.scale(size.width / 400);
    final t = motion.value;
    final angle = t * 2 * math.pi;
    final pen = Paint()..strokeCap = StrokeCap.round;
    if (night) {
      for (final (x, y, phase) in const [
        (97.0, 261.0, 0),
        (302.0, 205.0, 2),
        (157.0, 303.0, 4),
        (265.0, 340.0, 1),
        (322.0, 287.0, 5),
        (56.0, 164.0, 3),
      ]) {
        final glow = .5 + .5 * math.cos(angle * 3 + phase);
        pen.color = Colors.white.withValues(alpha: glow * .85);
        canvas.drawCircle(Offset(x, y), .5 + glow * .8, pen);
        canvas.drawLine(Offset(x, y - 3 * glow), Offset(x, y + 3 * glow), pen);
        canvas.drawLine(Offset(x - 2 * glow, y), Offset(x + 2 * glow, y), pen);
      }
    } else {
      pen
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(
          0xFF305396,
        ).withValues(alpha: .83 * math.sin(t * math.pi));
      for (final (x, y, scale) in const [
        (0, 0, 1.0),
        (-23, 13, .68),
        (-40, -5, .52),
      ]) {
        final beat = math.sin(angle * 6 + x);
        canvas.save();
        canvas.translate(
          125 + t * 225 + x,
          319 - 39 * t + y + 3 * math.sin(angle * 2 + x),
        );
        canvas.scale(scale);
        final tip = -3 + beat * 4;
        canvas.drawPath(
          Path()
            ..moveTo(-10, tip)
            ..quadraticBezierTo(-4, tip - 1, 0, 2)
            ..quadraticBezierTo(3, tip - 3, 9, tip - 2),
          pen,
        );
        canvas.restore();
      }
    }

    pen
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final light = night ? const Color(0xFFE1F7FF) : const Color(0xFFFFF9DF);
    for (var i = 0; i < 24; i++) {
      final phase = angle * (3 + i % 3) + i * 2.4;
      final pulse = .5 + .5 * math.sin(phase);
      final x =
          200 + (i < 9 ? 19 : 40) * math.sin(i * 47) + 4 * math.cos(phase);
      final y = i < 9 ? 475 + i * 4.0 : 602 + (i - 9) * 4.2;
      pen.color = light.withValues(alpha: pulse * pulse * .8);
      final half = 1 + (i % 6) * pulse;
      canvas.drawLine(Offset(x - half, y), Offset(x + half, y), pen);
    }
  }

  @override
  bool shouldRepaint(_LakePainter oldDelegate) =>
      oldDelegate.motion != motion || oldDelegate.night != night;
}

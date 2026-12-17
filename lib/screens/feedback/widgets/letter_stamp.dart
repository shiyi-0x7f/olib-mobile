import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A small perforated stamp and cancellation mark shared by the letter and inbox.
class LetterStamp extends StatelessWidget {
  const LetterStamp({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: 102,
          height: 77,
          child: CustomPaint(painter: _StampPainter(dark)),
        ),
      ),
    );
  }
}

class _StampPainter extends CustomPainter {
  const _StampPainter(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(65, 38);
    canvas.rotate(.12);
    final paper = dark ? const Color(0xffd5e4fc) : const Color(0xfffffdf6);
    final frame = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(const Rect.fromLTWH(-28, -33, 56, 66));
    for (final sign in [-1.0, 1.0]) {
      for (double y = -30; y <= 30; y += 5) {
        frame.addOval(
          Rect.fromCircle(center: Offset(28 * sign, y), radius: 1.6),
        );
      }
      for (double x = -25; x <= 25; x += 5) {
        frame.addOval(
          Rect.fromCircle(center: Offset(x, 33 * sign), radius: 1.6),
        );
      }
    }
    canvas.save();
    canvas.drawShadow(
      Path()..addRect(const Rect.fromLTWH(-27, -32, 54, 64)),
      const Color(0xff24446c),
      3,
      false,
    );
    canvas.clipRect(const Rect.fromLTWH(-28, -33, 56, 66));
    canvas.clipPath(frame, doAntiAlias: true);
    canvas.drawPaint(Paint()..color = paper);
    const face = Rect.fromLTWH(-24, -29, 48, 58);
    canvas.clipRect(face);
    canvas.drawPaint(
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xff11265a), Color(0xff608ccc), Color(0xff1b416b)]
              : const [Color(0xff87c3ed), Color(0xfff0f9ff), Color(0xff85bbd6)],
        ).createShader(face),
    );
    canvas.drawCircle(
      const Offset(10, -14),
      6.2,
      Paint()..color = dark ? const Color(0xffffedc6) : const Color(0xfff8985a),
    );
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      final range = Path()
        ..moveTo(-25, -12)
        ..lineTo(-18, -7)
        ..lineTo(-15, -9)
        ..lineTo(-8, -2)
        ..lineTo(-4, -3)
        ..lineTo(8, 5)
        ..lineTo(-25, 5)
        ..close();
      canvas.translate(0, side > 0 ? -3 : 1);
      canvas.drawPath(
        range,
        Paint()
          ..color = dark ? const Color(0xff254c86) : const Color(0xff568ec2),
      );
      final hill = Path()
        ..moveTo(-25, -6)
        ..lineTo(-19, -3)
        ..lineTo(-14, -4)
        ..lineTo(-3, 4)
        ..lineTo(-1, 5)
        ..lineTo(-25, 5)
        ..close();
      canvas.drawPath(
        hill,
        Paint()
          ..color = dark ? const Color(0xff0b2752) : const Color(0xff21527e),
      );
      canvas.restore();
    }
    final white = Paint()..color = paper;
    for (var i = 0; i < 6; i++) {
      final x = math.sin(i * 5) * 13;
      canvas.drawLine(
        Offset(x - 6, 10 + i * 3),
        Offset(x + 7, 10 + i * 3),
        Paint()
          ..color = paper.withValues(alpha: .52)
          ..strokeWidth = .7,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(1, 1)
        ..lineTo(1, 16)
        ..lineTo(-7, 16)
        ..close(),
      white,
    );
    canvas.drawPath(
      Path()
        ..moveTo(2, 5)
        ..lineTo(2, 16)
        ..lineTo(7, 16)
        ..close(),
      white,
    );
    canvas.drawPath(
      Path()
        ..moveTo(-10, 17)
        ..lineTo(10, 17)
        ..lineTo(5, 20)
        ..lineTo(-5, 20)
        ..close(),
      Paint()..color = const Color(0xff112d55),
    );
    canvas.restore();
    canvas.drawRect(
      const Rect.fromLTWH(-27, -32, 54, 64),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .65
        ..color = const Color(0x4039699b),
    );
    canvas.restore();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..color = (dark ? const Color(0xff9ebdda) : const Color(0xff345f96))
          .withValues(alpha: .52);
    for (double y = 43; y <= 55; y += 4) {
      canvas.drawPath(
        Path()
          ..moveTo(1, y)
          ..cubicTo(18, y - 9, 27, y + 8, 47, y - 2),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_StampPainter oldDelegate) => oldDelegate.dark != dark;
}

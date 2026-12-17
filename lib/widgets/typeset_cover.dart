import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 纯本地排版封面。用书名生成稳定的色板和构图，不依赖网络或随机数。
class TypesetCover extends StatelessWidget {
  const TypesetCover({super.key, required this.title, this.author});
  final String title;
  final String? author;

  static const _palettes = [
    (Color(0xffe1ecfc), Color(0xff7198d6)),
    (Color(0xfff6ead4), Color(0xffc57955)),
    (Color(0xffe8e8fa), Color(0xff8b89be)),
    (Color(0xffdfefea), Color(0xff478584)),
    (Color(0xfff8ecd9), Color(0xffdb9164)),
    (Color(0xffd8e8ef), Color(0xff49789b)),
  ];

  static int _seed(String title) =>
      title.runes.fold(17, (v, c) => (v * 31 + c) & 0x7fffffff);

  @override
  Widget build(BuildContext context) {
    final seed = _seed(title);
    const ink = Color(0xff162f48);
    final (paper, _) = _palettes[seed % _palettes.length];
    final name = author?.trim() ?? '';
    return ColoredBox(
      color: paper,
      child: FittedBox(
        fit: BoxFit.fill,
        child: SizedBox(
          width: 200,
          height: 296,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _CoverPrint(seed, paper)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.trim().isEmpty ? 'Olib' : title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontFamily: 'serif',
                        fontSize: title.runes.length > 6 ? 21 : 26,
                        height: 1.18,
                        fontWeight: FontWeight.bold,
                        color: ink,
                      ),
                    ),
                    if (name.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: ink,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 无封面或图片加载失败时使用本地印刷风插画。
class _CoverPrint extends CustomPainter {
  const _CoverPrint(this.seed, this.paper);
  final Color paper;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 296);
    canvas.clipRect(const Rect.fromLTWH(0, 0, 200, 296));
    final paint = Paint();
    void circle(double x, double y, double r, int color) =>
        canvas.drawCircle(Offset(x, y), r, paint..color = Color(color));
    void fill(Path path, int color) =>
        canvas.drawPath(path, paint..color = Color(color));

    switch (seed % 7) {
      case 0:
      case 4:
        circle(55, 143, 32, 0xffef955d);
        fill(
          Path()
            ..moveTo(0, 146)
            ..lineTo(44, 175)
            ..lineTo(152, 173)
            ..lineTo(200, 144)
            ..lineTo(200, 296)
            ..lineTo(0, 296),
          0xff284959,
        );
        canvas.drawRect(
          const Rect.fromLTWH(0, 174, 200, 122),
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xff649298), Color(0xff1d3b52), Color(0xff142530)],
            ).createShader(const Rect.fromLTWH(0, 174, 200, 122)),
        );
        final random = math.Random(seed);
        for (var i = 0; i < 280; i++) {
          final y = random.nextDouble();
          final pt = Offset(random.nextDouble() * 200, 174 + y * 110);
          canvas.drawLine(
            pt,
            pt + Offset(2 + random.nextDouble() * 13, -.5),
            paint
              ..color = const Color(0xffffedd0).withValues(alpha: .45 * (1 - y))
              ..strokeWidth = .8,
          );
        }
        for (final point in const [
          Offset(103, 117),
          Offset(138, 99),
          Offset(119, 130),
        ]) {
          fill(
            Path()
              ..moveTo(point.dx - 9, point.dy - 6)
              ..relativeLineTo(9, 4)
              ..relativeLineTo(10, -6)
              ..relativeLineTo(-10, 10),
            0xff253842,
          );
        }
      case 5:
      case 3:
        circle(148, 129, 29, 0xffdeac68);
        for (var i = 0; i < 3; i++) {
          final y = 130.0 + 17 * i;
          fill(
            Path()
              ..moveTo(0, y)
              ..lineTo(54, y - 27 + i * 19)
              ..lineTo(115, y + 7 - i * 16)
              ..lineTo(170, y - 18)
              ..lineTo(200, y - 12)
              ..lineTo(200, 210)
              ..lineTo(0, 210),
            const [0xffb6c1ab, 0xff84a28e, 0xff497567][i],
          );
        }
        canvas.drawRect(
          const Rect.fromLTWH(0, 178, 200, 118),
          paint..color = const Color(0xff7ea5a1),
        );
        for (var i = 0; i < 77; i++) {
          final pt = Offset((i * 43 % 192).toDouble(), 179.0 + i * 17 % 96);
          canvas.drawLine(
            pt,
            pt + Offset(4.0 + i % 22, 0),
            paint..color = const Color(0x99fff5c7),
          );
        }
        for (var i = 0; i < 34; i++) {
          final x = i * 6.0;
          final h = (x - 100).abs() * 1.5 + 12 + math.cos(i * 39) * 16;
          for (var j = 1; j < 7; j++) {
            final w = j * h * .019;
            final y = 296 - h + h * .12 * j;
            fill(
              Path()
                ..moveTo(x, y - h * .18)
                ..lineTo(x + w, y + h * .18)
                ..lineTo(x - w, y + h * .18),
              x < 100 ? 0xff254c43 : 0xff183736,
            );
          }
        }
      case 1:
      case 2:
        circle(115, 211, 82, 0xffce704c);
        fill(
          Path()
            ..moveTo(143, 127)
            ..quadraticBezierTo(126, 160, 149, 177)
            ..lineTo(132, 181)
            ..lineTo(133, 195)
            ..lineTo(125, 196)
            ..quadraticBezierTo(138, 222, 93, 217)
            ..lineTo(95, 235)
            ..lineTo(163, 255)
            ..lineTo(200, 296)
            ..lineTo(0, 296)
            ..lineTo(0, 270)
            ..lineTo(61, 231)
            ..lineTo(63, 204)
            ..lineTo(37, 147),
          paper.toARGB32(),
        );
        fill(
          Path()
            ..moveTo(62, 214)
            ..quadraticBezierTo(37, 190, 31, 162)
            ..cubicTo(13, 149, 26, 113, 51, 116)
            ..quadraticBezierTo(73, 85, 123, 107)
            ..quadraticBezierTo(167, 94, 142, 137)
            ..lineTo(102, 148)
            ..lineTo(83, 180),
          0xff1a2943,
        );
        fill(
          Path()
            ..moveTo(103, 154)
            ..lineTo(133, 151)
            ..lineTo(118, 162)
            ..moveTo(61, 230)
            ..lineTo(15, 291)
            ..lineTo(86, 246)
            ..lineTo(93, 296)
            ..lineTo(0, 296)
            ..lineTo(0, 263),
          0xff253961,
        );
      default:
        canvas.drawRect(
          const Rect.fromLTWH(0, 108, 200, 188),
          paint..color = const Color(0xff243a54),
        );
        canvas.translate(100, 210);
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..color = const Color(0xff9ab4c3);
        for (var i = 0; i < 24; i++) {
          canvas.rotate(math.pi / 24);
          canvas.drawOval(
            Rect.fromCenter(center: Offset.zero, width: 175, height: 76),
            paint,
          );
        }
        paint.style = PaintingStyle.fill;
        circle(0, 0, 31, 0xffebb86a);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CoverPrint oldDelegate) => seed != oldDelegate.seed;
}

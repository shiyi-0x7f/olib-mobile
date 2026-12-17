import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_colors.dart';
import '../../../widgets/library_artwork.dart';

/// The lake runs behind the curved edge of the first page.
class LoginPage extends StatelessWidget {
  const LoginPage({super.key, required this.network, required this.form});

  final Widget network;
  final Widget form;

  @override
  Widget build(BuildContext context) {
    final night = Theme.of(context).brightness == Brightness.dark;
    final paper = night ? const Color(0xFF0D1830) : Colors.white;
    final ink = night ? Colors.white : const Color(0xFF143DAA);
    final screen = MediaQuery.sizeOf(context);
    final split = screen.width >= 600 && screen.width > screen.height;
    final top = MediaQuery.paddingOf(context).top;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final bars = night ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

    Widget header(double height) => _Cover(
      height: height,
      paper: paper,
      ink: ink,
      split: split,
      network: network,
    );

    final fields = SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              screen.width < 360 ? 24 : 34,
              8,
              screen.width < 360 ? 24 : 34,
              18,
            ),
            child: form,
          ),
        ),
      ),
    );
    final coverHeight = math
        .max(top + 154, screen.height * (screen.height < 640 ? .34 : .43))
        .clamp(182.0, 470.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: bars.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: paper,
        body: split
            ? Row(
                children: [
                  Expanded(
                    flex: 9,
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        minHeight: screen.height,
                        maxHeight: screen.height,
                        child: header(screen.height),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 11,
                    child: SafeArea(
                      bottom: false,
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: fields,
                      ),
                    ),
                  ),
                ],
              )
            : SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: keyboard ? top + 118 : coverHeight),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      builder: (_, height, _) => header(height),
                    ),
                    fields,
                  ],
                ),
              ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({
    required this.height,
    required this.paper,
    required this.ink,
    required this.split,
    required this.network,
  });

  final double height;
  final Color paper;
  final Color ink;
  final bool split;
  final Widget network;

  @override
  Widget build(BuildContext context) {
    final night = Theme.of(context).brightness == Brightness.dark;
    final back = ModalRoute.canPopOf(context) ?? false;
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          // Keep the painting at its original proportions. Portrait ends
          // just before the open book, landscape includes the book itself.
          final artWidth = math.max(w, height / (split ? 2 : 1.24));
          final edge = math.min(86.0, height * .26);
          final sky = night ? const Color(0xFF041541) : const Color(0xFFE1EDFF);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ClipRect(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ColoredBox(
                          color: night
                              ? const Color(0xFF011344)
                              : const Color(0xFFE3EEFE),
                        ),
                      ),
                      Positioned(
                        left: (w - artWidth) / 2,
                        width: artWidth,
                        height: artWidth * 2,
                        bottom: split
                            ? (height - artWidth * 2) * .39
                            : -artWidth * .71 + edge * .46,
                        child: const LibraryLandscape(),
                      ),
                      if (height < 230 || split || w > height * 1.4)
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [sky, sky.withValues(alpha: 0)],
                                stops: height < 190
                                    ? const [.42, .78]
                                    : const [.06, .46],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(back ? 8 : 24, 10, 16, 0),
                    child: Row(
                      children: [
                        if (back) BackButton(color: ink),
                        Flexible(
                          child: SizedBox(
                            width: 75,
                            child: FittedBox(child: LibraryWordmark(ink: ink)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 3,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: network,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!split)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: -40,
                  height: edge + 40,
                  child: IgnorePointer(
                    child: CustomPaint(painter: _PageEdge(paper, night)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PageEdge extends CustomPainter {
  const _PageEdge(this.paper, this.night);

  final Color paper;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height - 40;
    final brush = Paint();
    Path page(double lift) => Path()
      ..moveTo(0, h * .28 - lift)
      ..cubicTo(
        w * .32,
        -lift,
        w * .40,
        h * .93 - lift,
        w * .74,
        h * .56 - lift,
      )
      ..quadraticBezierTo(w * .89, h * .39 - lift, w, h * .18 - lift)
      ..lineTo(w, h + 3)
      ..lineTo(0, h + 3)
      ..close();

    canvas.drawPath(
      page(15),
      brush
        ..color = (night ? const Color(0xFF5E86DE) : const Color(0xFFB2D7FF))
            .withValues(alpha: .65),
    );
    canvas.drawPath(
      page(8),
      brush..color = night ? const Color(0xFF233F76) : const Color(0xFFE2F0FF),
    );
    canvas.drawPath(page(0), brush..color = paper);

    // A fabric marker tucked under the top edge of the paper.
    canvas.save();
    canvas.translate(w * .82, h * .452);
    canvas.rotate(-.105);
    final length = h * .5 + 34;
    final ribbon = Path()
      ..moveTo(-16, 0)
      ..lineTo(-16, length)
      ..lineTo(0, length - 11)
      ..lineTo(16, length)
      ..lineTo(16, -3)
      ..close();
    canvas.drawShadow(ribbon, const Color(0x4421458F), 4, false);
    brush.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF1B43C4), Color(0xFF416DFF), AppColors.primary],
    ).createShader(ribbon.getBounds());
    canvas.drawPath(ribbon, brush);
    brush.shader = null;
    canvas.translate(0, length * .42);
    final star = Path()
      ..moveTo(0, -10)
      ..quadraticBezierTo(1, -1, 8, 0)
      ..quadraticBezierTo(1, 1, 0, 10)
      ..quadraticBezierTo(-1, 1, -8, 0)
      ..quadraticBezierTo(-1, -1, 0, -10);
    canvas.drawPath(star, brush..color = Colors.white);
    canvas.drawCircle(
      const Offset(7, -9),
      1.8,
      brush..color = const Color(0xFFFFCD79),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PageEdge oldDelegate) =>
      oldDelegate.paper != paper || oldDelegate.night != night;
}

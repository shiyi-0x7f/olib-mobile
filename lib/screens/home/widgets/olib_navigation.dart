import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

enum HomeTab {
  discover,
  search,
  weread,
  shelf,
  profile;

  AlignmentDirectional get alignment =>
      AlignmentDirectional(2 * index / (values.length - 1) - 1, 1);
}

class OlibNavigation extends StatelessWidget {
  const OlibNavigation({
    super.key,
    required this.current,
    required this.onSelect,
  });
  final HomeTab current;
  final ValueChanged<HomeTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final t = AppLocalizations.of(context);
    final zh = t.locale.languageCode == 'zh';
    final labels = [
      zh ? '发现' : 'Discover',
      t.search,
      t.get('weread'),
      t.get('bookshelf'),
      zh ? '我的' : 'Me',
    ];
    return Material(
      color: cs.surface,
      child: SafeArea(
        top: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: cs.outlineVariant)),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedAlign(
                  alignment: current.alignment,
                  duration: reduced
                      ? Duration.zero
                      : const Duration(milliseconds: 320),
                  curve: Curves.easeOutQuart,
                  child: FractionallySizedBox(
                    widthFactor: 1 / HomeTab.values.length,
                    heightFactor: 1,
                    child: Center(
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 96),
                        margin: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 4,
                        ),
                        decoration: ShapeDecoration(
                          color: cs.primary.withValues(alpha: .10),
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final tab in HomeTab.values)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: tab == current,
                        child: InkWell(
                          onTap: () => onSelect(tab),
                          customBorder: const StadiumBorder(),
                          splashFactory: NoSplash.splashFactory,
                          highlightColor: cs.primary.withValues(alpha: .06),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedScale(
                                  scale: tab == current && !reduced ? 1.09 : 1,
                                  duration: reduced
                                      ? Duration.zero
                                      : const Duration(milliseconds: 210),
                                  curve: Curves.easeOutCubic,
                                  child: CustomPaint(
                                    size: const Size.square(25),
                                    painter: _NavIcon(
                                      tab,
                                      tab == current,
                                      tab == current
                                          ? cs.primary
                                          : cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  labels[tab.index],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: tab == current
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: tab == current
                                        ? cs.primary
                                        : cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// 五枚图标共用 24 × 24 画布，实心态使用镂空路径，适配深浅底色。
class _NavIcon extends CustomPainter {
  const _NavIcon(this.tab, this.active, this.color);
  final HomeTab tab;
  final bool active;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final ink = Paint()
      ..color = color
      ..style = active ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    switch (tab) {
      case HomeTab.discover:
        final dial = Path()
          ..fillType = PathFillType.evenOdd
          ..addOval(
            Rect.fromCircle(
              center: const Offset(12, 12),
              radius: active ? 10.4 : 9.5,
            ),
          )
          ..moveTo(17, 7)
          ..lineTo(14, 14)
          ..lineTo(7, 17)
          ..lineTo(10, 10)
          ..close();
        canvas.drawPath(dial, ink);
      case HomeTab.search:
        ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = active ? 3 : 1.8;
        canvas.drawCircle(const Offset(10.6, 10.6), active ? 7.55 : 8, ink);
        canvas.drawLine(const Offset(16.4, 16.4), const Offset(21, 21), ink);
      case HomeTab.weread:
        canvas.drawCircle(const Offset(12, 5.1), active ? 3.7 : 3.05, ink);
        final fold = active ? 11.3 : 12.0;
        final page = Path()
          ..moveTo(fold, active ? 12.2 : 13)
          ..cubicTo(9.5, 10, 6.3, 8.9, 2.5, 9.25)
          ..quadraticBezierTo(1.25, 9.4, 1.55, 10.7)
          ..lineTo(3, 19)
          ..quadraticBezierTo(3.15, 20.1, 4.35, 19.8)
          ..quadraticBezierTo(8, 19, fold, 21.8)
          ..close();
        canvas.drawPath(page, ink);
        canvas.translate(24, 0);
        canvas.scale(-1, 1);
        canvas.drawPath(page, ink);
      case HomeTab.shelf:
        void spine(double x) {
          final rect = Rect.fromLTWH(x, 3.6, 4.2, 16.8);
          final path = Path()
            ..fillType = PathFillType.evenOdd
            ..addRRect(
              RRect.fromRectAndRadius(
                active ? rect.inflate(.55) : rect,
                const Radius.circular(1.2),
              ),
            );
          if (active) path.addRect(Rect.fromLTWH(x + .65, 6, 2.9, 1.4));
          canvas.drawPath(path, ink);
        }
        spine(2.1);
        spine(8.3);
        canvas.translate(14.4, 4.2);
        canvas.rotate(-.218);
        canvas.translate(0, -3.6);
        spine(0);
      case HomeTab.profile:
        canvas.drawCircle(const Offset(12, 6.7), active ? 4.9 : 4.2, ink);
        final shoulders = Path()
          ..moveTo(3, 21)
          ..cubicTo(3.2, 11.2, 20.8, 11.2, 21, 21);
        if (active) shoulders.close();
        canvas.drawPath(shoulders, ink);
    }
  }

  @override
  bool shouldRepaint(_NavIcon old) =>
      old.tab != tab || old.active != active || old.color != color;
}

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../reading_series.dart';

/// The foreground ridge is the graph. Its sample positions are shared with
/// the day labels, pointer hit testing and the accessible slider.
class ReadingRidge extends StatefulWidget {
  const ReadingRidge({
    super.key,
    required this.series,
    required this.night,
    required this.exporting,
  });
  final ReadingSeries series;
  final bool night;
  final bool exporting;

  @override
  State<ReadingRidge> createState() => _ReadingRidgeState();
}

const _inset = 27.0;
const _base = 144.0;
const _rise = 83.0;

class _ReadingRidgeState extends State<ReadingRidge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;
  List<double> _from = const [];
  int? _focus;
  ReadingSeries get series => widget.series;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
  }

  @override
  void didUpdateWidget(ReadingRidge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.series != series) {
      _focus = null;
      _from = _interpolate(oldWidget.series);
      if (!MediaQuery.disableAnimationsOf(context) &&
          _from.isNotEmpty &&
          series.peak > 0) {
        _motion.forward(from: 0);
      } else {
        _motion.value = 1;
      }
    }
    if (widget.exporting) {
      _focus = null;
      _motion.value = 1;
    }
  }

  List<double> _interpolate(ReadingSeries next) {
    if (_from.isEmpty || !_motion.isAnimating) return next.heights;
    final t = Curves.easeOutCubic.transform(_motion.value);
    return List.generate(next.values.length, (i) {
      final x = i * (_from.length - 1) / (next.values.length - 1);
      final previous = lerpDouble(
        _from[x.floor()],
        _from[x.ceil()],
        x - x.floor(),
      );
      return lerpDouble(previous, next.heights[i], t)!;
    });
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final night = widget.night;
    final muted = night ? const Color(0xffb4cbe8) : const Color(0xff3f5e7c);
    if (series.peak == 0) return const SizedBox.shrink();
    final maxIndex = series.values.length - 1;
    final active = _focus ?? series.values.indexOf(series.peak);
    void select(int index) {
      if (_focus != index) setState(() => _focus = index);
    }

    return LayoutBuilder(
      builder: (context, box) {
        final step = (box.maxWidth - 2 * _inset) / maxIndex;
        double x(int i) => _inset + step * i;
        void inspect(Offset p) =>
            select(((p.dx - _inset) / step).round().clamp(0, maxIndex));
        return Semantics(
          label: t.get('weread_report_trend'),
          value: series.detail(active, t),
          increasedValue: active < maxIndex
              ? series.detail(active + 1, t)
              : null,
          decreasedValue: active > 0 ? series.detail(active - 1, t) : null,
          onIncrease: active < maxIndex ? () => select(active + 1) : null,
          onDecrease: active > 0 ? () => select(active - 1) : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (event) => inspect(event.localPosition),
            onHorizontalDragStart: (event) => inspect(event.localPosition),
            onHorizontalDragUpdate: (event) => inspect(event.localPosition),
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: _motion,
                builder: (context, _) {
                  final heights = _interpolate(series);
                  final position = x(active);
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(
                        painter: _RidgePainter(series, heights, night, active),
                      ),
                      for (var i = 0; i <= maxIndex; i++)
                        if (series.weekly ||
                            series.annual ||
                            i == 0 ||
                            i == maxIndex ||
                            (i % 5 == 0 && i < maxIndex - 2))
                          Positioned(
                            left: x(i) - 12,
                            width: 24,
                            bottom: 3,
                            child: Text(
                              series.label(i, t),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: i == active
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: series.values[i] == null
                                    ? muted.withValues(alpha: .52)
                                    : muted,
                              ),
                            ),
                          ),
                      if (_focus != null)
                        Positioned(
                          left: (position - 74).clamp(6.0, box.maxWidth - 154),
                          width: 148,
                          top: _base - heights[active] * _rise - 42,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: night
                                    ? const Color(0xffecf5ff)
                                    : const Color(0xff103451),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  series.detail(active, t),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: night
                                        ? const Color(0xff12294c)
                                        : Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RidgePainter extends CustomPainter {
  const _RidgePainter(this.series, this.heights, this.night, this.active);
  final ReadingSeries series;
  final List<double> heights;
  final bool night;
  final int active;

  @override
  void paint(Canvas canvas, Size size) {
    final step = (size.width - 2 * _inset) / (heights.length - 1);
    final points = [
      for (var i = 0; i < heights.length; i++)
        Offset(_inset + i * step, _base - _rise * heights[i]),
    ];
    final ink = night ? const Color(0xffa8e4ef) : const Color(0xff185b7b);
    final mist = night ? const Color(0xff0a1c36) : const Color(0xfff7fbff);
    final ridge = Path()..moveTo(0, points.first.dy + 11);
    ridge.quadraticBezierTo(
      _inset * .58,
      points.first.dy,
      points.first.dx,
      points.first.dy,
    );
    for (var i = 1; i < points.length; i++) {
      final p = points[i - 1], q = points[i];
      ridge.cubicTo(
        p.dx + step * .36,
        p.dy,
        q.dx - step * .36,
        q.dy,
        q.dx,
        q.dy,
      );
    }
    ridge.quadraticBezierTo(
      size.width - 10,
      points.last.dy,
      size.width,
      points.last.dy + 10,
    );
    final fill = Path.from(ridge)
      ..lineTo(size.width, _base + 16)
      ..lineTo(0, _base + 16)
      ..close();
    final wash = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: night
            ? [
                const Color(0xff4287a5),
                const Color(0xff194971),
                mist.withValues(alpha: 0),
              ]
            : [
                const Color(0xff397f98),
                const Color(0xff8cc3c8),
                mist.withValues(alpha: 0),
              ],
        stops: const [0, .57, 1],
      ).createShader(Rect.fromLTRB(0, _base - _rise, size.width, _base + 16));
    canvas.drawPath(fill, wash);
    canvas.save();
    canvas.clipPath(fill);
    // Fine broken ink washes inside the silhouette leave the data edge exact.
    for (var layer = 0; layer < 4; layer++) {
      final path = Path();
      for (var x = 0.0; x <= size.width; x++) {
        final u = (x - _inset) / step;
        final a = u.floor().clamp(0, points.length - 1),
            b = u.ceil().clamp(0, points.length - 1);
        final k = u - u.floor();
        final edge = lerpDouble(
          points[a].dy,
          points[b].dy,
          k * k * (3 - 2 * k),
        )!;
        final y =
            edge +
            6 +
            layer * 10 +
            math.sin(x * .08 + layer * 9) * 5 +
            math.sin(x * .36) * 1.5 +
            math.sin(x * 3.7 + layer) * 1.1;
        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.lineTo(size.width, _base + 16);
      path.lineTo(0, _base + 16);
      path.close();
      canvas.drawPath(path, Paint()..color = mist.withValues(alpha: .17));
    }
    canvas.restore();
    canvas.drawPath(
      ridge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..shader = LinearGradient(
          colors: [
            for (final value in series.values)
              value == null ? ink.withValues(alpha: .15) : ink,
          ],
        ).createShader(Rect.fromLTRB(_inset, 0, size.width - _inset, _base)),
    );
    for (final (i, p) in points.indexed) {
      if (series.values[i] == null && i != active) continue;
      final focus = i == active;
      if (focus || series.weekly) {
        canvas.drawLine(
          p,
          Offset(p.dx, _base + 5),
          Paint()
            ..color = ink.withValues(alpha: focus ? .55 : .19)
            ..strokeWidth = .8,
        );
      }
      if (!focus && points.length > 12) continue;
      if (focus) {
        canvas.drawCircle(p, 10, Paint()..color = mist.withValues(alpha: .42));
      }
      canvas.drawCircle(p, focus ? 5.4 : 3.0, Paint()..color = mist);
      canvas.drawCircle(
        p,
        focus ? 3.7 : 1.8,
        Paint()
          ..color = focus
              ? (night ? const Color(0xffffcd80) : const Color(0xffc35336))
              : ink,
      );
    }
  }

  @override
  bool shouldRepaint(_RidgePainter old) =>
      old.heights != heights ||
      old.series != series ||
      old.active != active ||
      old.night != night;
}

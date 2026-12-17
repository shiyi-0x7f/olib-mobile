import 'dart:math' as math;
import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/prescription.dart';
import 'finder_stack.dart';

class OracleCard extends StatefulWidget {
  const OracleCard({
    super.key,
    required this.zh,
    required this.selected,
    required this.count,
    required this.onDraw,
    required this.onDeal,
    required this.saved,
    required this.saving,
    required this.onSave,
    required this.onOpen,
  });
  final bool zh, saved, saving;
  final ReadingTip? selected;
  final int count;
  final ValueChanged<int> onDraw;
  final VoidCallback onDeal, onSave, onOpen;
  @override
  State<OracleCard> createState() => _OracleCardState();
}

class _OracleCardState extends State<OracleCard> with TickerProviderStateMixin {
  late final _ambient = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 6400),
  );
  late final _deal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 780),
  );
  late final _flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final _snap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  double _pos = 0, _start = 0, _delta = 0;
  int? _picked;
  int _before = 0;
  bool _reduce = false;
  bool get zh => widget.zh;
  @override
  void initState() {
    super.initState();
    _deal.forward();
    _snap.addListener(() {
      setState(() => _pos = _start + _delta * rhythm.transform(_snap.value));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) {
      _ambient.stop();
      _deal.value = 1;
      _flip.value = 1;
    } else if (!_ambient.isAnimating) {
      _ambient.repeat();
    }
  }

  @override
  void didUpdateWidget(OracleCard old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected &&
        widget.selected != null &&
        _picked == null) {
      _flip.value = 1;
    }
    if (old.selected != null && widget.selected == null) _reset();
  }

  void _reset() {
    _snap.stop();
    _pos = 0;
    _picked = null;
    if (!_reduce) _deal.forward(from: 0);
  }

  @override
  void dispose() {
    _deal.dispose();
    _flip.dispose();
    _ambient.dispose();
    _snap.dispose();
    super.dispose();
  }

  void _pick(int i) {
    if (widget.selected != null || _picked != null) return;
    _snap.stop();
    _before = widget.count;
    _picked = i;
    if (!_reduce) {
      HapticFeedback.selectionClick();
      _flip.forward(from: 0);
    }
    widget.onDraw(i);
  }

  void _shuffle() {
    _reset();
    widget.onDeal();
  }

  void _settle(double to) {
    _start = _pos;
    _delta = to - _start;
    if (_reduce) {
      setState(() => _pos = to);
    } else {
      _snap.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tip = widget.selected;
    return DefaultTextStyle.merge(
      style: const TextStyle(color: Color(0xfffff4d8)),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            radius: .92,
            colors: [Color(0xff406aeb), Color(0xff173e98), Color(0xff0a1947)],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(child: CustomPaint(painter: _Sky(_ambient))),
            if (tip == null)
              _spread(context, widget.count)
            else ...[
              if (_picked != null)
                AnimatedBuilder(
                  animation: _flip,
                  builder: (_, child) {
                    if (_flip.value >= .38) return const SizedBox.shrink();
                    final t = rhythm.transform(_flip.value / .38);
                    return IgnorePointer(
                      child: Opacity(
                        opacity: 1 - t,
                        child: Transform.translate(
                          offset: Offset(0, 46 * t),
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: _spread(context, _before),
                ),
              _result(tip),
            ],
          ],
        ),
      ),
    );
  }

  Widget _crest() => const CustomPaint(size: Size(140, 34), painter: _Crest());

  Widget _spread(BuildContext context, int count) => LayoutBuilder(
    builder: (context, c) {
      final height = math.max(435.0, c.maxHeight);
      final w = math.min(c.maxWidth * .40, math.min(height * .32, 174.0));
      final tight = height < 530;
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: height * .035),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Column(
                  children: [
                    if (!tight) _crest(),
                    const SizedBox(height: 8),
                    Text(
                      zh ? '命运之书' : 'Book of Fate',
                      style: TextStyle(
                        fontSize: tight ? 26 : 31,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'serif',
                        letterSpacing: zh ? 5 : 1.5,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      zh ? '今天，哪本书在等你？' : 'Which book is waiting for you?',
                      style: const TextStyle(
                        color: Color(0xffd4e1ff),
                        fontSize: 14,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
                SizedBox(
                  height: height * .47,
                  width: double.infinity,
                  child: count == 0
                      ? Center(
                          child: Text(zh ? '暂无新书，稍后再试' : 'No new books yet'),
                        )
                      : GestureDetector(
                          key: const Key('oracleFan'),
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragStart: (_) {
                            _snap.stop();
                            _deal.value = 1;
                          },
                          onHorizontalDragUpdate: (details) {
                            final last = _pos.round();
                            setState(
                              () => _pos -= details.delta.dx / (w * .55),
                            );
                            if (!_reduce && last != _pos.round()) {
                              HapticFeedback.selectionClick();
                            }
                          },
                          onHorizontalDragEnd: (d) => _settle(
                            (_pos -
                                    (d.primaryVelocity ?? 0).clamp(
                                          -1600,
                                          1600,
                                        ) /
                                        1600)
                                .roundToDouble(),
                          ),
                          onHorizontalDragCancel: () =>
                              _settle(_pos.roundToDouble()),
                          child: AnimatedBuilder(
                            animation: _deal,
                            builder: (_, _) => _fan(w, count),
                          ),
                        ),
                ),
                Column(
                  children: [
                    if (count > 0)
                      Text(
                        count == 1
                            ? (zh ? '这一轮的最后一张' : 'One card left')
                            : (zh
                                  ? '左右滑动，轻点翻牌'
                                  : 'Swipe to choose, tap to reveal'),
                        style: const TextStyle(
                          color: Color(0xffdde6ff),
                          letterSpacing: 1,
                          fontSize: 13,
                        ),
                      ),
                    SizedBox(height: tight ? 10 : 20),
                    _ghost(
                      zh ? '重新洗牌' : 'Shuffle',
                      _shuffle,
                      icon: Icons.style_outlined,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _fan(double width, int count) {
    final slots = <({int i, double d})>[];
    final nearest = _pos.round();
    final radius = math.min(4, count ~/ 2);
    for (int k = -radius; k <= radius; k++) {
      if (count.isEven && k == radius && radius * 2 == count) continue;
      final i = (nearest + k) % count;
      if (i != _picked) slots.add((i: i, d: nearest + k - _pos));
    }
    slots.sort((a, b) => b.d.abs().compareTo(a.d.abs()));
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [for (final s in slots) _slot(s.i, s.d, width)],
    );
  }

  Widget _slot(int i, double d, double w) {
    final a = d.abs();
    final t = rhythm.transform(
      ((_deal.value - .045 * a) / .82).clamp(0.0, 1.0),
    );
    final chosen =
        i == _pos.round() % (_picked == null ? widget.count : _before);
    final dy = (.075 * a * a + .105 * math.min(a, 1)) * w;
    return Transform.translate(
      key: ValueKey(i),
      offset: Offset(d * .44 * w * t, lerpDouble(w * .3, dy, t)!),
      child: Transform.rotate(
        angle: d * t * math.pi / 15,
        child: Transform.scale(
          scale: .84 + .16 * t,
          child: Semantics(
            button: true,
            label: zh ? '翻开第 ${i + 1} 张牌' : 'Reveal card ${i + 1}',
            child: GestureDetector(
              key: chosen ? const Key('drawCenter') : null,
              onTap: () => _pick(i),
              child: _Back(width: w, shine: chosen ? _ambient : null),
            ),
          ),
        ),
      ),
    );
  }

  Widget _ghost(
    String label,
    VoidCallback onTap, {
    IconData? icon,
  }) => OutlinedButton(
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      foregroundColor: gold,
      backgroundColor: Colors.white.withValues(alpha: .04),
      minimumSize: const Size(116, 46),
      side: const BorderSide(color: Color(0x90ffdf9d)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 19), const SizedBox(width: 8)],
        Text(label),
      ],
    ),
  );

  Widget _result(ReadingTip tip) => LayoutBuilder(
    builder: (context, c) {
      final w = math.min(
        174.0,
        math.min(c.maxWidth * .41, math.max(100.0, c.maxHeight * .30)),
      );
      final cover = FinderCover(tip: tip, width: w, heroTag: 'fate-cover');
      final text = tip.reason.trim();
      final author = [
        tip.author,
        tip.category,
      ].where((v) => v.isNotEmpty).join(' · ');
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                if (c.maxHeight > 525) _crest(),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: widget.onOpen,
                  child: AnimatedBuilder(
                    animation: _flip,
                    child: cover,
                    builder: (_, child) {
                      final f = _flip.value;
                      final turn = Curves.easeInOutCubic.transform(
                        ((f - .29) / .71).clamp(0.0, 1.0),
                      );
                      final settle =
                          1 - rhythm.transform((f / .42).clamp(0.0, 1.0));
                      final d = _picked == null
                          ? 0.0
                          : (_picked! - _pos + _before / 2) % _before -
                                _before / 2;
                      return Transform.translate(
                        offset: Offset(
                          d * w * .44 * settle,
                          (c.maxHeight * .17 + w * .075 * d * d) * settle,
                        ),
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, .0016)
                            ..rotateZ(d * settle * math.pi / 15)
                            ..rotateY(math.pi * (turn < .5 ? turn : turn - 1)),
                          child: turn < .5 ? _Back(width: w) : child,
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                Arrive(
                  delay: 480,
                  child: Column(
                    children: [
                      Text(
                        tip.bookName,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 24,
                          fontFamily: 'serif',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (author.isNotEmpty)
                        Text(
                          author,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xffc4d3fa),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Arrive(
                    delay: 560,
                    child: Text(
                      text.isNotEmpty
                          ? text
                          : (zh
                                ? '翻开第一页，看看这本书会把你带到哪里。'
                                : 'Open the first page and see where it leads.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xffedf1ff),
                        height: 1.75,
                        fontSize: 15,
                      ),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                Arrive(
                  delay: 630,
                  child: Column(
                    children: [
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          _ghost(zh ? '再抽一本' : 'Draw again', widget.onDeal),
                          FilledButton(
                            onPressed: widget.saving ? null : widget.onSave,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(116, 46),
                              backgroundColor: gold,
                              foregroundColor: night,
                            ),
                            child: Text(
                              widget.saving
                                  ? (zh ? '正在查找…' : 'Working…')
                                  : widget.saved
                                  ? (zh ? '已加入书架' : 'On shelf')
                                  : (zh ? '加入书架' : 'Add to shelf'),
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: widget.onOpen,
                        style: TextButton.styleFrom(foregroundColor: gold),
                        child: Text(zh ? '查看详情' : 'Book details'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _Back extends StatelessWidget {
  const _Back({required this.width, this.shine});
  final double width;
  final Animation<double>? shine;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: width * 1.5,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: gold.withValues(alpha: .75), width: .7),
      boxShadow: const [
        BoxShadow(
          color: Color(0xaa040b36),
          offset: Offset(0, 6),
          blurRadius: 16,
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: CustomPaint(
        foregroundPainter: shine == null ? null : _Foil(shine!),
        child: Image.asset(
          cardArt,
          cacheWidth: 640,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
        ),
      ),
    ),
  );
}

class _Foil extends CustomPainter {
  _Foil(this.phase) : super(repaint: phase);
  final Animation<double> phase;
  @override
  void paint(Canvas canvas, Size size) {
    if (phase.value < .65) return;
    final x = (phase.value - .65) * 5 - 0.35;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(2 * x - 1.6, -.15),
          end: Alignment(2 * x - .4, .15),
          colors: const [
            Colors.transparent,
            Color(0x43ffedc5),
            Colors.transparent,
          ],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_Foil old) => old.phase != phase;
}

class _Sky extends CustomPainter {
  _Sky(this.phase) : super(repaint: phase);
  final Animation<double> phase;
  @override
  bool shouldRepaint(_Sky old) => old.phase != phase;
  @override
  void paint(Canvas canvas, Size s) {
    final rng = math.Random(911);
    final p = Paint()..color = const Color(0x72d7e6ff);
    for (int i = 0; i < 195; i++) {
      canvas.drawCircle(
        Offset(rng.nextDouble() * s.width, rng.nextDouble() * s.height),
        .22 + rng.nextDouble() * .76,
        p,
      );
    }
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65
      ..color = const Color(0x5296bfff);
    canvas.translate(s.width / 2, s.height / 2);
    canvas.drawCircle(Offset.zero, s.height * .345, p);
    for (final angle in [-.51, .51]) {
      canvas.save();
      canvas.rotate(angle);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: s.height * .87,
          height: s.height * .41,
        ),
        p,
      );
      canvas.restore();
    }
    p
      ..style = PaintingStyle.fill
      ..color = gold.withValues(
        alpha: .68 + .27 * math.cos(phase.value * 2 * math.pi),
      );
    for (var i = 0; i < 13; i++) {
      canvas.save();
      canvas.translate(
        (rng.nextDouble() - .5) * s.width,
        (rng.nextDouble() - .5) * s.height,
      );
      canvas.drawPath(
        Path()
          ..moveTo(0, -6)
          ..lineTo(1, -1)
          ..lineTo(5, 0)
          ..lineTo(1, 1)
          ..lineTo(0, 6)
          ..lineTo(-1, 1)
          ..lineTo(-5, 0)
          ..lineTo(-1, -1)
          ..close(),
        p,
      );
      canvas.restore();
    }
  }
}

class _Crest extends CustomPainter {
  const _Crest();
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = gold
      ..strokeWidth = .8;
    canvas.drawLine(const Offset(3, 17), const Offset(49, 17), p);
    canvas.drawLine(const Offset(91, 17), const Offset(137, 17), p);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addOval(const Rect.fromLTWH(56, 3, 28, 28)),
        Path()..addOval(const Rect.fromLTWH(65, -1, 23, 23)),
      ),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(76, 2)
        ..lineTo(77, 8)
        ..lineTo(82, 9)
        ..lineTo(77, 10)
        ..lineTo(76, 16)
        ..lineTo(75, 10)
        ..lineTo(70, 9)
        ..lineTo(75, 8)
        ..close(),
      p,
    );
  }

  @override
  bool shouldRepaint(_Crest old) => false;
}

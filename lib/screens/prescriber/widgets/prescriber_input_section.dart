import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../services/ai/ai_settings.dart';
import 'finder_stack.dart';

class PrescriberInputSection extends StatefulWidget {
  const PrescriberInputSection({
    super.key,
    required this.zh,
    required this.input,
    required this.count,
    required this.format,
    required this.onCount,
    required this.onFormat,
    required this.onSubmit,
    this.error,
  });
  final bool zh;
  final TextEditingController input;
  final int count;
  final String? format, error;
  final ValueChanged<int> onCount;
  final ValueChanged<String?> onFormat;
  final VoidCallback onSubmit;
  @override
  State<PrescriberInputSection> createState() => _InputState();
}

class _InputState extends State<PrescriberInputSection> {
  final _focus = FocusNode();
  int batch = 0;
  bool get zh => widget.zh;
  static const examples = [
    (Icons.air_rounded, '工作太累了，想去书里透透气', 'Help me unwind after work'),
    (Icons.bedtime_outlined, '睡前十分钟，想读个小故事', 'A short story before bed'),
    (Icons.explore_outlined, '走到人生岔路口，想找点方向', 'Looking for direction in life'),
    (Icons.image_outlined, '零基础，想看懂一幅画', 'An introduction to art'),
    (Icons.favorite_border, '心情有点低落，想读些温柔的文字', 'Something comforting to read'),
    (Icons.public, '想跳出惯性思维，换个角度看世界', 'See the world from another angle'),
  ];
  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
  }

  void _changed() => setState(() {});
  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Widget _picker(
    String label,
    List<String> labels,
    int current,
    ValueChanged<int> changed,
  ) {
    final cs = Theme.of(context).colorScheme;
    return PopupMenuButton<int>(
      tooltip: label,
      initialValue: current,
      position: PopupMenuPosition.under,
      onSelected: changed,
      itemBuilder: (_) => [
        for (final (i, s) in labels.indexed)
          PopupMenuItem(value: i, child: Text(s)),
      ],
      child: SizedBox(
        height: 44,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              labels[current],
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            Icon(Icons.expand_more, size: 16, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final focused = _focus.hasFocus;
    final hasDraft = widget.input.text.isNotEmpty;
    const formats = ['', 'epub', 'pdf', 'mobi'];
    final counts = {...tipCountOptions, widget.count}.toList();
    return LayoutBuilder(
      builder: (context, c) {
        final narrow = c.maxWidth < 342;
        final pad = narrow ? 14.0 : 20.0;
        final height = c.maxHeight;
        final idleArtWidth = hasDraft
            ? math.min(138.0, height * .21)
            : math.min(c.maxWidth * .70, height * .36);
        final artWidth = focused ? (narrow ? 0.0 : 72.0) : idleArtWidth;
        return ListView(
          padding: EdgeInsets.fromLTRB(pad, 12, pad, 16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            // 页头始终占一个列表项，避免键盘改变高度时重建下方的输入连接。
            Column(
              children: [
                AnimatedContainer(
                  duration: motion(context, 240),
                  curve: rhythm,
                  width: artWidth,
                  height: artWidth * .5,
                  child: const SeaBook(),
                ),
                if (!focused && height > 360)
                  Padding(
                    padding: EdgeInsets.only(
                      top: 8,
                      bottom: hasDraft ? 12 : 20,
                    ),
                    child: Text(
                      zh ? '今天想读点什么？' : 'What would you like to read?',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: hasDraft ? 21 : 24,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                if (widget.error case final error?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SelectableText(
                      error,
                      style: TextStyle(color: cs.error),
                    ),
                  ),
              ],
            ),
            AnimatedContainer(
              duration: motion(context, 240),
              padding: EdgeInsets.fromLTRB(
                narrow ? 10 : 14,
                14,
                narrow ? 10 : 14,
                9,
              ),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: cs.primary.withValues(alpha: focused ? 1 : .34),
                ),
                boxShadow: [
                  BoxShadow(
                    color: cs.primary.withValues(alpha: .09),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                children: [
                  TextField(
                    key: const Key('finderInput'),
                    controller: widget.input,
                    focusNode: _focus,
                    minLines: 3,
                    maxLines: 5,
                    onTapOutside: (_) => _focus.unfocus(),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => widget.onSubmit(),
                    style: TextStyle(
                      color: cs.onSurface,
                      height: 1.55,
                      fontSize: 16,
                    ),
                    decoration: InputDecoration.collapsed(
                      hintText: zh
                          ? '说说你的心情、想了解的话题，\n或是一本你喜欢的书…'
                          : 'A mood, a topic, or a book you love…',
                      hintStyle: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 15,
                        height: 1.55,
                      ),
                    ),
                  ),
                  Divider(
                    height: 18,
                    color: cs.outlineVariant.withValues(alpha: .6),
                  ),
                  LayoutBuilder(
                    builder: (_, bounds) => SizedBox(
                      width: bounds.maxWidth,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          _picker(
                            zh ? '推荐数量' : 'Count',
                            [for (final n in counts) zh ? '$n 本' : '$n books'],
                            counts.indexOf(widget.count),
                            (i) => widget.onCount(counts[i]),
                          ),
                          _picker(
                            zh ? '偏好格式' : 'Format',
                            [zh ? '格式不限' : 'Any', 'EPUB', 'PDF', 'MOBI'],
                            formats.indexOf(widget.format ?? ''),
                            (i) => widget.onFormat(i == 0 ? null : formats[i]),
                          ),
                          FilledButton(
                            key: const Key('submitFinder'),
                            onPressed: widget.onSubmit,
                            style: FilledButton.styleFrom(
                              minimumSize: Size(
                                bounds.maxWidth < 260 ? 88 : 104,
                                44,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              widget.error != null
                                  ? (zh ? '重试' : 'Retry')
                                  : (zh ? '开始寻书' : 'Find books'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: height * .028),
            Row(
              children: [
                Expanded(
                  child: Text(
                    zh ? '试试这样问' : 'Try asking',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 19,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => batch = 1 - batch),
                  child: Text(zh ? '换一组' : 'More'),
                ),
              ],
            ),
            for (int i = 0; i < 3; i++) ...[
              if (i != 0)
                Divider(
                  height: 1,
                  color: cs.outlineVariant.withValues(alpha: .5),
                ),
              Arrive(
                key: ValueKey(batch * 3 + i),
                delay: i * 55,
                child: _example(batch * 3 + i, cs),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _example(int index, ColorScheme cs) {
    final item = examples[index];
    final text = zh ? item.$2 : item.$3;
    return InkWell(
      onTap: () {
        widget.input.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        _focus.requestFocus();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(item.$1, size: 22, color: cs.primary),
            ),
            const SizedBox(width: 13),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
          ],
        ),
      ),
    );
  }
}

class SeaBook extends StatefulWidget {
  const SeaBook({super.key, this.loading = false});
  final bool loading;
  @override
  State<SeaBook> createState() => _SeaBookState();
}

class _SeaBookState extends State<SeaBook> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.loading ? 1600 : 4800),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
      _pulse.value = 0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Hero(
    tag: 'finder-landscape',
    child: RepaintBoundary(
      child: CustomPaint(
        foregroundPainter: _SeaLight(_pulse, widget.loading),
        child: Image.asset(
          coastArt,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
      ),
    ),
  );
}

class _SeaLight extends CustomPainter {
  _SeaLight(this.time, this.scan) : super(repaint: time);
  final Animation<double> time;
  final bool scan;
  @override
  bool shouldRepaint(_SeaLight old) => old.time != time || old.scan != scan;
  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    canvas.scale(size.width / 1774, size.height / 887);
    const light = Offset(1374, 201);
    final intensity = math.sin(math.pi * t);
    if (scan) {
      canvas.save();
      canvas.translate(light.dx, light.dy);
      canvas.rotate(t * -.65 + .15);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(-755, 0)
          ..lineTo(-755, 140)
          ..close(),
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.transparent,
              Color(0xffffe4a2).withValues(alpha: intensity),
            ],
          ).createShader(const Rect.fromLTWH(-755, 0, 755, 140)),
      );
      canvas.restore();
    }
    canvas.drawCircle(
      light,
      49,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xfffff0ad).withValues(alpha: intensity),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: light, radius: 49)),
    );
    for (var i = 0; i < 6; i++) {
      final x = (t + i / 6) % 1;
      final p = Offset(690 + i * 70 + x * 42, 526 + (i % 3) * 23.0);
      canvas.drawLine(
        p,
        p + const Offset(42, 0),
        Paint()
          ..strokeWidth = 5
          ..color = Colors.white.withValues(
            alpha: math.pow(math.sin(math.pi * x), 4) * .83,
          ),
      );
    }
  }
}

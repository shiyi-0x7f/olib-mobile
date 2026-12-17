import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../models/unified_shelf_item.dart';
import 'cabinet_cover.dart';

typedef ShelfDrag = ({String origin, UnifiedShelfItem item});

class SpineBook extends StatefulWidget {
  const SpineBook({
    super.key,
    required this.item,
    required this.height,
    required this.open,
    required this.origin,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final UnifiedShelfItem item;
  final double height;
  final bool open;
  final String origin;
  final bool? selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<SpineBook> createState() => _SpineBookState();
}

class _SpineBookState extends State<SpineBook> {
  static const _perspective = .001;
  EdgeDraggingAutoScroller? _scroll;
  bool _moved = false;

  @override
  void dispose() {
    _scroll?.stopAutoScroll();
    super.dispose();
  }

  void _drag(DragUpdateDetails details) {
    _moved = true;
    final vertical = Scrollable.of(context, axis: Axis.vertical);
    _scroll ??= EdgeDraggingAutoScroller(vertical, velocityScalar: 12);
    _scroll!.startAutoScrollIfNecessary(
      Rect.fromCenter(center: details.globalPosition, width: 1, height: 94),
    );
  }

  // 只调整本层横向位置，避免抽书时整个书柜跳到屏幕中央。
  void _reveal() {
    if (!mounted || !widget.open) return;
    final scroll = Scrollable.of(context, axis: Axis.horizontal);
    final box = context.findRenderObject()! as RenderBox;
    final viewport = scroll.context.findRenderObject()! as RenderBox;
    final left = box.localToGlobal(Offset.zero, ancestor: viewport).dx;
    final right = left + box.size.width;
    if (left >= 0 && right <= viewport.size.width) return;
    scroll.position.ensureVisible(
      box,
      alignment: left < 0 ? 0 : 1,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 160),
      curve: Curves.easeOut,
    );
  }

  @override
  void didUpdateWidget(SpineBook oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open &&
        !oldWidget.open &&
        MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  static double _projection(double length, double angle) =>
      length *
      math.cos(angle) /
      (1 + _perspective * length * math.sin(angle).abs());

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final book = item.displayBook;
    final seed = item.categoryKey.hashCode;
    final cloth = cabinetCloth(item);
    final pages = book.asZLibBook?.pages;
    final thickness = pages != null && pages > 0
        ? (24 + pages / 29).clamp(27.0, 47.0)
        : 28.0 + seed % 14;
    final width = widget.height * .676;
    final selected = widget.selected;
    final cs = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final end = widget.open ? 1.0 : 0.0;
    return Semantics(
      button: true,
      selected: selected,
      expanded: selected == null ? widget.open : null,
      label: [
        book.title,
        if (book.author?.isNotEmpty == true) book.author!,
      ].join(', '),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      excludeSemantics: true,
      child: LongPressDraggable<ShelfDrag>(
        data: (origin: widget.origin, item: item),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        onDragStarted: () => _moved = false,
        onDragUpdate: _drag,
        onDragEnd: (details) {
          _scroll?.stopAutoScroll();
          if (!details.wasAccepted && !_moved) widget.onLongPress();
        },
        feedback: FractionalTranslation(
          translation: const Offset(-.5, -.75),
          child: Transform.rotate(
            angle: -.1,
            child: Material(
              elevation: 8,
              child: SizedBox(
                width: 76,
                height: 112,
                child: CabinetCover(item: item),
              ),
            ),
          ),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: end, end: end),
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 420),
            curve: const Cubic(.25, .68, .25, 1),
            onEnd: _reveal,
            // 同一册始终持有同一个封面。只对视口及邻近的书进行解码。
            child: RepaintBoundary(child: CabinetCover(item: item)),
            builder: (context, t, cover) {
              final turn = math.pi * .45 * t;
              final hinge = _projection(thickness, turn);
              final face = _projection(width, math.pi / 2 - turn);
              final height = widget.height - (1 - t) * (7 + seed % 22);
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Transform.translate(
                    offset: Offset(0, -7 * math.sin(math.pi * t)),
                    child: SizedBox(
                      width: hinge + face,
                      height: height,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(2),
                                boxShadow: [
                                  const BoxShadow(
                                    color: Color(0x47132343),
                                    blurRadius: 4,
                                    offset: Offset(1, 2),
                                  ),
                                  BoxShadow(
                                    color: Color.lerp(
                                      const Color(0x12193268),
                                      const Color(0x29193268),
                                      t,
                                    )!,
                                    blurRadius: 10,
                                    offset: const Offset(3, 5),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            left: hinge - thickness,
                            width: thickness,
                            top: 0,
                            bottom: 0,
                            child: Transform(
                              alignment: Alignment.centerRight,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, -_perspective)
                                ..rotateY(-turn),
                              child: RepaintBoundary(
                                child: _Binding(
                                  title: book.title.trim(),
                                  cloth: cloth,
                                  seed: cabinetSeed(item),
                                  showTitle: t < .92,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: hinge - .4,
                            width: width,
                            top: 0,
                            bottom: 0,
                            child: Transform(
                              alignment: Alignment.centerLeft,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, -_perspective)
                                ..rotateY(math.pi / 2 - turn),
                              child: Offstage(offstage: t == 0, child: cover),
                            ),
                          ),
                          if (selected != null)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 6,
                              child: Center(
                                child: CircleAvatar(
                                  radius: 10,
                                  backgroundColor: selected
                                      ? cs.primary
                                      : Colors.white,
                                  child: Icon(
                                    selected
                                        ? Icons.check_rounded
                                        : Icons.circle_outlined,
                                    size: 16,
                                    color: selected
                                        ? cs.onPrimary
                                        : Colors.black45,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Binding extends StatelessWidget {
  const _Binding({
    required this.title,
    required this.cloth,
    required this.seed,
    required this.showTitle,
  });
  final String title;
  final Color cloth;
  final int seed;
  final bool showTitle;
  static final _cjk = RegExp(r'[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]');

  @override
  Widget build(BuildContext context) {
    final ink = cloth.computeLuminance() < .25
        ? const Color(0xfff7fbff)
        : const Color(0xff122541);
    final vertical = _cjk.hasMatch(title);
    final chars = title.characters;
    final label = Text(
      vertical
          ? (chars.length > 9 ? [...chars.take(8), '…'] : chars).join('\n')
          : title,
      maxLines: vertical ? 9 : 1,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontFamily: 'serif',
        fontWeight: FontWeight.w700,
        fontSize: 14,
        height: 1.18,
        color: ink,
      ),
    );
    final banded = seed % 5 == 2;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        gradient: LinearGradient(
          colors: [
            Color.alphaBlend(Colors.black26, cloth),
            Color.alphaBlend(Colors.white12, cloth),
            cloth,
            cloth,
            Color.alphaBlend(Colors.black12, cloth),
            Color.alphaBlend(Colors.white12, cloth),
          ],
          stops: const [0, .1, .32, .77, .94, 1],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (banded)
            for (final d in [5.0, 7.0])
              Positioned(
                top: d,
                bottom: d,
                left: 0,
                right: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.symmetric(
                      horizontal: BorderSide(
                        color: ink.withValues(alpha: .6),
                        width: .65,
                      ),
                    ),
                  ),
                ),
              ),
          if (seed % 5 == 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 28,
              child: ColoredBox(color: ink.withValues(alpha: .13)),
            ),
          if (showTitle)
            Padding(
              padding: EdgeInsets.fromLTRB(
                2,
                banded ? 17 : 12,
                2,
                banded ? 13 : 9,
              ),
              child: Column(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: vertical
                            ? label
                            : RotatedBox(quarterTurns: 1, child: label),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Icon(
                    const [
                      Icons.auto_stories_outlined,
                      Icons.filter_hdr_outlined,
                      Icons.library_books_outlined,
                      Icons.change_history_rounded,
                    ][seed % 4],
                    color: ink,
                    size: 12,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../models/prescription.dart';
import '../../../widgets/book_cover_hero.dart';
import '../../../widgets/typeset_cover.dart';

const cardArt = 'assets/finder/oracle-back.webp';
const coastArt = 'assets/finder/ai-seascape.webp';
const night = Color(0xff0a1947);
const gold = Color(0xffffe5b2);
const rhythm = Cubic(.22, .75, .2, 1);

Duration motion(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

class FinderStack extends StatelessWidget {
  const FinderStack({
    super.key,
    required this.ai,
    required this.onSwap,
    required this.oracle,
    required this.finder,
    required this.title,
    required this.hint,
  });
  final bool ai;
  final VoidCallback onSwap;
  final Widget oracle, finder;
  final String title, hint;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        final peek = math.min(
          c.maxHeight * .28,
          (c.maxHeight * .125).clamp(78.0, 102.0),
        );
        Widget layer(bool isAi, Widget body) {
          final active = ai == isAi;
          final bg = isAi ? cs.surface : night;
          return TweenAnimationBuilder<double>(
            key: ValueKey(isAi),
            duration: motion(context, 490),
            curve: rhythm,
            tween: Tween(end: active ? 0.0 : 1.0),
            builder: (context, t, child) => Positioned.fill(
              bottom: peek * (1 - t),
              top: peek * t,
              left: 10 * t,
              right: 10 * t,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x29173373),
                      offset: Offset(0, 7),
                      blurRadius: 18,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Material(
                    color: bg,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Offstage(
                          offstage: !active,
                          child: TickerMode(
                            enabled: active,
                            child: ExcludeFocus(
                              excluding: !active,
                              child: child!,
                            ),
                          ),
                        ),
                        if (!active)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: SizedBox(
                              height: peek,
                              child: InkWell(
                                key: const Key('switchFinder'),
                                onTap: onSwap,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 19,
                                                fontWeight: FontWeight.w700,
                                                color: isAi
                                                    ? cs.onSurface
                                                    : gold,
                                              ),
                                            ),
                                            if (peek >= 72)
                                              Text(
                                                hint,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: isAi
                                                      ? cs.onSurfaceVariant
                                                      : const Color(0xffc7d5ff),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      SizedBox(
                                        width: math.min(112, c.maxWidth * .29),
                                        child: isAi
                                            ? Image.asset(coastArt)
                                            : const _MiniFan(),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            child: body,
          );
        }

        final a = layer(true, finder), b = layer(false, oracle);
        return Stack(clipBehavior: Clip.none, children: ai ? [b, a] : [a, b]);
      },
    );
  }
}

class _MiniFan extends StatelessWidget {
  const _MiniFan();
  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      alignment: Alignment.bottomCenter,
      children: [
        for (final angle in [-.39, .39, 0.0])
          Transform.translate(
            offset: Offset(0, angle == 0 ? 13 : 21),
            child: Transform.rotate(
              angle: angle,
              alignment: Alignment.bottomCenter,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.asset(cardArt, width: 54, cacheWidth: 320),
              ),
            ),
          ),
      ],
    ),
  );
}

class FinderCover extends StatelessWidget {
  const FinderCover({
    super.key,
    required this.tip,
    required this.width,
    this.heroTag,
  });
  final ReadingTip tip;
  final double width;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final url = tip.matchedBook?.cover;
    final fallback = TypesetCover(title: tip.bookName, author: tip.author);
    return SizedBox(
      width: width,
      height: width * 1.5,
      child: maybeBookCoverHero(
        tag: heroTag,
        coverUrl: url,
        title: tip.bookName,
        author: tip.author,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            boxShadow: const [
              BoxShadow(
                color: Color(0x31020d33),
                blurRadius: 12,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: url == null || url.isEmpty
                ? fallback
                : Image(
                    image: ResizeImage.resizeIfNeeded(
                      512,
                      null,
                      CachedNetworkImageProvider(url),
                    ),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    frameBuilder: (context, child, frame, sync) =>
                        frame != null ? child : fallback,
                    errorBuilder: (_, _, _) => fallback,
                  ),
          ),
        ),
      ),
    );
  }
}

class Arrive extends StatelessWidget {
  const Arrive({
    super.key,
    required this.child,
    this.delay = 0,
    this.tilt = false,
  });
  final Widget child;
  final int delay;
  final bool tilt;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    duration: motion(context, delay + 410),
    tween: Tween(begin: 0, end: 1),
    builder: (context, value, child) {
      final t = rhythm.transform(
        ((value * (delay + 410) - delay) / 410).clamp(0.0, 1.0),
      );
      return Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - t)),
          child: Transform(
            alignment: Alignment.centerLeft,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0015)
              ..rotateY(tilt ? -.32 * (1 - t) : 0),
            child: child,
          ),
        ),
      );
    },
    child: child,
  );
}

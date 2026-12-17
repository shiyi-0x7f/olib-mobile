import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/library_artwork.dart';

/// Presentation only. Network and sign-in determine when this screen exits.
class SplashArtwork extends StatefulWidget {
  const SplashArtwork({super.key, this.retrying = false, this.version});

  final bool retrying;
  final String? version;

  @override
  State<SplashArtwork> createState() => _SplashArtworkState();
}

// Sampled at the edges of the two paintings so the horizon extends across
// wider displays. Also provides a matching background during image decode.
const _skyToLake = [
  0.0,
  .35,
  .44,
  .47,
  .51,
  .54,
  .58,
  .607,
  .62,
  .72,
  .84,
  1.0,
];
const _daylight = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  stops: _skyToLake,
  colors: [
    Color(0xFFE3EEFE),
    Color(0xFFDFEBFD),
    Color(0xFFE0EBFC),
    Color(0xFFC5DCFA),
    Color(0xFF76A7ED),
    Color(0xFF3975CC),
    Color(0xFF467EC9),
    Color(0xFF93ADDB),
    Color(0xFF70A4ED),
    Color(0xFF568BDD),
    Color(0xFF1954B9),
    Color(0xFF0A42AA),
  ],
);
const _moonlight = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  stops: _skyToLake,
  colors: [
    Color(0xFF000B32),
    Color(0xFF011E69),
    Color(0xFF1F4CB0),
    Color(0xFF295AC0),
    Color(0xFF1549A2),
    Color(0xFF03276A),
    Color(0xFF062D70),
    Color(0xFF20499A),
    Color(0xFF03296F),
    Color(0xFF012469),
    Color(0xFF00154C),
    Color(0xFF001143),
  ],
);

class _SplashArtworkState extends State<SplashArtwork> {
  static const _lines = [
    (zh: '说好只读五分钟', en: 'Just five minutes, we said.'),
    (zh: '风把书翻到了这里', en: 'The wind turned to this page.'),
    (zh: '刚才读到哪儿了？', en: 'Where were we?'),
    (zh: '再读一页，就一页', en: 'Just one more page.'),
    (zh: '谁把书签折成了船？', en: 'Who folded the bookmark into a boat?'),
    (zh: '有些句子，值得读两遍', en: 'Some lines are worth reading twice.'),
    (zh: '今天从哪一页开始？', en: 'Which page shall we start on?'),
    (zh: '先偷偷看一眼目录', en: 'A quick peek at the contents.'),
    (zh: '书合上了，故事还在继续', en: 'Book closed, story still unfolding.'),
    (zh: '偶尔也从中间读起', en: 'Sometimes, start in the middle.'),
  ];

  // Keep the same line across theme, version and connection updates.
  final _line = _lines[math.Random().nextInt(_lines.length)];

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final message = widget.retrying
        ? (isZh ? '连接失败，正在重试' : 'Connection failed, retrying')
        : (isZh ? _line.zh : _line.en);
    final night = Theme.of(context).brightness == Brightness.dark;
    final bars = night ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
    final ink = night ? Colors.white : const Color(0xFF143DAA);
    final padding = MediaQuery.paddingOf(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: bars.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, constraints) {
            final height = constraints.maxHeight;
            final width = constraints.maxWidth;
            // Limit the crop so both covers remain visible. On wide screens
            // fade the edges of the portrait illustration into the sky and lake.
            final wide = width > height * .6;
            final artWidth = wide
                ? height * .5
                : math.max(width, math.min(height * .5, width * 1.14));
            final compact = height < 550 || width > height * .54;
            const scene = LibraryLandscape();

            return Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: night ? _moonlight : _daylight,
                  ),
                ),
                Positioned(
                  top: (height - artWidth * 2) * .72,
                  left: (width - artWidth) / 2,
                  width: artWidth,
                  height: artWidth * 2,
                  child: wide
                      ? ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: const LinearGradient(
                            colors: [
                              Colors.transparent,
                              Colors.black,
                              Colors.black,
                              Colors.transparent,
                            ],
                            stops: [0, .1, .9, 1],
                          ).createShader,
                          child: scene,
                        )
                      : scene,
                ),
                Positioned(
                  top: padding.top,
                  bottom: height * (compact ? .68 : .60),
                  left: 24,
                  right: 24,
                  child: Center(
                    child: FractionallySizedBox(
                      heightFactor: compact ? .75 : 1,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            LibraryWordmark(ink: ink),
                            const SizedBox(height: 14),
                            Text(
                              'Your Open Library',
                              style: TextStyle(
                                fontSize: 14,
                                letterSpacing: 1.5,
                                fontWeight: FontWeight.w500,
                                color: ink.withValues(alpha: .8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: height * .845,
                  bottom: padding.bottom,
                  left: 18,
                  right: 18,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              message,
                              key: const ValueKey('splash-message'),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: Colors.white,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            widget.version == null ? '' : 'v${widget.version}',
                            style: const TextStyle(
                              fontSize: 11,
                              letterSpacing: 1,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../services/weread/weread_models.dart';
import '../../../widgets/typeset_cover.dart';
import '../reading_series.dart';
import 'reading_ridge.dart';

class ReadingPoster extends StatelessWidget {
  const ReadingPoster({
    super.key,
    required this.data,
    required this.series,
    required this.night,
    required this.name,
    required this.book,
    required this.exporting,
  });
  final ReadDataResponse data;
  final ReadingSeries series;
  final bool night;
  final String name;
  final String? book;
  final bool exporting;

  static AssetImage landscape(bool night) =>
      AssetImage('assets/landscape/${night ? 'night' : 'day'}.webp');

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final ink = night ? const Color(0xfff1f6ff) : const Color(0xff102e52);
    final muted = night ? const Color(0xffb2c9e6) : const Color(0xff456381);
    final paper = night ? const Color(0xff0a1c36) : const Color(0xfff7fbff);
    final sky = night ? const Color(0xff07152f) : const Color(0xffe9f4ff);
    final duration = MediaQuery.disableAnimationsOf(context) || exporting
        ? Duration.zero
        : const Duration(milliseconds: 380);
    final metrics = [
      if (data.readDays != null)
        ('${data.readDays}', t.get('weread_read_days')),
      if (data.dayAverageReadTime != null)
        (
          reportDuration(data.dayAverageReadTime!, t),
          t.get('weread_daily_avg'),
        ),
      if (series.peak > 0)
        (
          reportDuration(series.peak, t),
          t.get(series.annual ? 'report_peak_month' : 'report_peak_day'),
        ),
    ];
    final seconds = data.totalReadTime;
    final hours = seconds ~/ 3600, minutes = seconds % 3600 ~/ 60;
    Widget numeral(String text) => Text(
      text,
      style: TextStyle(
        fontSize: 49,
        letterSpacing: -1.8,
        height: 1.07,
        color: ink,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    Widget unit(String key) => Padding(
      padding: const EdgeInsets.only(left: 4, right: 10),
      child: Text(
        t.get(key),
        style: TextStyle(fontSize: 14, color: ink, fontWeight: FontWeight.w600),
      ),
    );
    return SizedBox(
      width: 360,
      height: 480,
      child: AnimatedContainer(
        // Remount on export so an in-progress crossfade cannot enter the PNG.
        key: ValueKey(exporting),
        duration: duration,
        color: paper,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 302,
              child: AnimatedSwitcher(
                duration: duration,
                child: Image(
                  key: ValueKey(night),
                  image: landscape(night),
                  fit: BoxFit.cover,
                  width: 360,
                  height: 302,
                  alignment: const Alignment(-.17, .18),
                  excludeFromSemantics: true,
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 313,
              child: AnimatedContainer(
                duration: duration,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      sky,
                      sky.withValues(alpha: .72),
                      sky.withValues(alpha: 0),
                      paper.withValues(alpha: 0),
                      paper,
                    ],
                    stops: const [0, .14, .38, .64, 1],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 22,
              right: 22,
              top: 22,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name.isEmpty ? t.get('weread_report_heading') : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 21,
                        fontFamily: 'serif',
                        letterSpacing: 1.2,
                        color: ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(Icons.menu_book_rounded, color: ink, size: 17),
                  const SizedBox(width: 5),
                  Text(
                    'Olib',
                    style: TextStyle(
                      fontSize: 15,
                      color: ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 23,
              top: 56,
              child: Text(
                series.period(t),
                style: TextStyle(
                  color: muted,
                  fontSize: 11.5,
                  letterSpacing: .45,
                ),
              ),
            ),
            Positioned(
              top: 87,
              left: 22,
              right: 74,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Semantics(
                    label:
                        '${t.get('weread_report_total')} ${reportDuration(seconds, t)}',
                    excludeSemantics: true,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        if (hours > 0) ...[
                          numeral('$hours'),
                          unit('weread_hours'),
                        ],
                        numeral(
                          seconds > 0 && seconds < 60 ? '<1' : '$minutes',
                        ),
                        unit('weread_minutes'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 149,
              height: 178,
              child: ReadingRidge(
                series: series,
                night: night,
                exporting: exporting,
              ),
            ),
            if (seconds == 0 && series.peak == 0)
              Positioned(
                left: 14,
                right: 14,
                top: 295,
                child: Text(
                  t.get('report_empty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted),
                ),
              ),
            Positioned(
              top: book == null ? 353 : 338,
              left: 14,
              right: 14,
              child: Row(
                children: [
                  for (final (i, item) in metrics.indexed) ...[
                    if (i > 0)
                      Container(
                        width: 1,
                        height: 22,
                        color: muted.withValues(alpha: .22),
                      ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Column(
                          children: [
                            SizedBox(
                              height: 27,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  item.$1,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: ink,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.$2,
                              style: TextStyle(color: muted, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (book != null)
              Positioned(
                left: 24,
                right: 24,
                top: 395,
                child: Row(
                  children: [
                    SizedBox(
                      width: 26,
                      height: 38,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: ExcludeSemantics(
                          child: TypesetCover(title: book!, author: null),
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Text(
                      t.get('weread_report_top_book'),
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        book!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Positioned(
              left: 23,
              right: 23,
              bottom: 14,
              child: Column(
                children: [
                  Divider(height: 1, color: muted.withValues(alpha: .2)),
                  const SizedBox(height: 9),
                  Text(
                    t.get('weread_report_credit'),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: muted,
                      letterSpacing: .4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

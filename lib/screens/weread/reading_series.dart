import '../../l10n/app_localizations.dart';
import '../../services/weread/weread_models.dart';

/// The report API returns Unix seconds in local calendar buckets. Keep gaps
/// distinct from explicit zeros, including dates later in the current period.
class ReadingSeries {
  ReadingSeries._(this.start, this.mode, this.values);

  final DateTime? start;
  final String mode;
  final List<int?> values;
  bool get annual => mode == 'annually';
  bool get weekly => mode == 'weekly';

  factory ReadingSeries.fromReport(ReadDataResponse data, String mode) {
    DateTime? date(int? seconds) {
      if (seconds == null || seconds <= 0 || seconds > 253402300799) {
        return null;
      }
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    }

    final base = date(data.baseTime);
    final entries = <({DateTime date, int seconds})>[];
    final times = data.readTimes?.isNotEmpty == true
        ? data.readTimes
        : data.dailyReadTimes;
    for (final entry in (times ?? const <String, int>{}).entries) {
      final day = date(int.tryParse(entry.key));
      if (day != null && entry.value >= 0) {
        entries.add((date: day, seconds: entry.value));
      }
    }
    entries.sort((a, b) => a.date.compareTo(b.date));
    final anchor = base ?? entries.firstOrNull?.date;
    if (anchor == null) return ReadingSeries._(null, mode, const []);
    final start = switch (mode) {
      'weekly' => DateTime(
        anchor.year,
        anchor.month,
        anchor.day - (base == null ? anchor.weekday - 1 : 0),
      ),
      'monthly' => DateTime(anchor.year, anchor.month),
      _ => DateTime(anchor.year),
    };
    final count = switch (mode) {
      'weekly' => 7,
      'monthly' => DateTime(anchor.year, anchor.month + 1, 0).day,
      _ => 12,
    };
    final values = List<int?>.filled(count, null);
    // Calendar arithmetic must not gain or lose a day at a DST boundary.
    DateTime utc(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    for (final entry in entries) {
      final day = entry.date;
      final index = mode == 'annually'
          ? (day.year - start.year) * 12 + day.month - 1
          : utc(day).difference(utc(start)).inDays;
      if (index >= 0 && index < count) {
        values[index] = (values[index] ?? 0) + entry.seconds;
      }
    }
    return ReadingSeries._(start, mode, values);
  }

  late final int peak = values.whereType<int>().fold(
    0,
    (max, v) => v > max ? v : max,
  );
  late final List<double> heights = [
    for (final value in values) peak > 0 ? (value ?? 0) / peak : 0.0,
  ];

  DateTime _at(int index) => annual
      ? DateTime(start!.year, index + 1)
      : DateTime(start!.year, start!.month, start!.day + index);

  String label(int index, AppLocalizations t) {
    if (weekly) {
      return t.get('weread_weekdays').split(',')[_at(index).weekday - 1];
    }
    return '${index + 1}';
  }

  String detail(int index, AppLocalizations t) {
    final day = _at(index);
    final when = annual
        ? '${day.year}.${_pad(day.month)}'
        : '${_pad(day.month)}.${_pad(day.day)}';
    final value = values[index];
    return '$when  ·  ${value == null ? '—' : reportDuration(value, t)}';
  }

  String period(AppLocalizations t) {
    final first = start;
    if (first == null) return t.get('weread_report_period_current');
    String date(DateTime d) => '${d.year}.${_pad(d.month)}.${_pad(d.day)}';
    if (weekly) return '${date(first)}  —  ${date(_at(6))}';
    if (annual) return '${first.year}';
    return '${first.year}.${_pad(first.month)}';
  }

  static String _pad(int n) => n.toString().padLeft(2, '0');
}

String reportDuration(int seconds, AppLocalizations t) {
  final hours = seconds ~/ 3600;
  final minutes = seconds % 3600 ~/ 60;
  final parts = [
    if (hours > 0) '$hours ${t.get('weread_hours')}',
    if (minutes > 0 || hours == 0)
      '${seconds > 0 && seconds < 60 ? '<1' : minutes} ${t.get('weread_minutes')}',
  ];
  return parts.join(' ');
}

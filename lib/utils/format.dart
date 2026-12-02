import 'dart:math' as math;

int clampInt(int value, int min, int max) =>
    value < min ? min : (value > max ? max : value);

/// "About 9–15 min". Shown as a range because exact numbers break trust when missed.
String waitRangeLabel(int? estimateMinutes) {
  if (estimateMinutes == null) return 'Calculating…';
  if (estimateMinutes <= 0) return 'Any moment now';
  final spread = math.max(3, (estimateMinutes * 0.25).round());
  final low = math.max(1, estimateMinutes - spread);
  final high = estimateMinutes + spread;
  return 'About $low–$high min';
}

String peopleAheadLabel(int? peopleAhead) {
  if (peopleAhead == null) return 'Working out your place…';
  if (peopleAhead <= 0) return "You're next!";
  if (peopleAhead == 1) return '1 person ahead of you';
  return '$peopleAhead people ahead of you';
}

/// Elapsed time since [since], e.g. "<1 min", "12 min", "1 h 5 min".
String durationLabel(DateTime? since, DateTime now) {
  if (since == null) return '—';
  final minutes = now.difference(since).inMinutes;
  if (minutes < 1) return '<1 min';
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours h' : '$hours h $rest min';
}

/// "just now", "40 s ago", "3 min ago".
String agoLabel(DateTime? time, DateTime now) {
  if (time == null) return '';
  final seconds = now.difference(time).inSeconds;
  if (seconds < 10) return 'just now';
  if (seconds < 60) return '$seconds s ago';
  final minutes = seconds ~/ 60;
  if (minutes < 60) return '$minutes min ago';
  return '${minutes ~/ 60} h ago';
}

String formatMinutes(double minutes) {
  if (minutes == minutes.roundToDouble()) return '${minutes.round()} min';
  return '${minutes.toStringAsFixed(1)} min';
}

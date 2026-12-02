import 'dart:math' as math;

import '../models/models.dart';

/// Pure queue rules (no Firebase), shared by the patient app and the staff
/// dashboard. Unit-tested in test/logic_test.dart.
class QueueLogic {
  QueueLogic._();

  /// No 0/O, 1/I/L, so check-in codes are easy to read aloud and type.
  static const String codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  /// Minutes until a patient with [peopleAhead] ahead of them is likely seen.
  static int estimateWait(int peopleAhead, double avgMinutes, int doctors) {
    if (peopleAhead <= 0) return 0;
    return (peopleAhead * avgMinutes / math.max(1, doctors)).ceil();
  }

  /// The fields that must change on each waiting entry so its stored
  /// position, people ahead and estimate match the current queue order.
  /// Entries already up to date are left out.
  static Map<String, Map<String, Object?>> queueUpdates(
    List<QueueEntry> waiting,
    Clinic clinic,
  ) {
    final sorted = <QueueEntry>[...waiting]..sort(QueueEntry.compareQueueOrder);
    final out = <String, Map<String, Object?>>{};
    for (var i = 0; i < sorted.length; i++) {
      final e = sorted[i];
      final position = i + 1;
      final estimate = estimateWait(i, clinic.avgConsultMinutes, clinic.doctorsOnDuty);
      final update = <String, Object?>{};
      if (e.position != position) update['position'] = position;
      if (e.peopleAhead != i) update['peopleAhead'] = i;
      if (e.estimatedWaitMin != estimate) update['estimatedWaitMin'] = estimate;
      if (update.isNotEmpty) out[e.id] = update;
    }
    return out;
  }

  /// Ticket numbers restart at 1 every day: A01, A02… for app check-ins,
  /// W01, W02… for walk-ins added at the front desk.
  static TicketNumber nextTicket(
    String? ticketDate,
    int? ticketCounter,
    String prefix,
    DateTime now,
  ) {
    final today = ymd(now);
    final counter = ticketDate == today ? (ticketCounter ?? 0) + 1 : 1;
    return TicketNumber(
      date: today,
      counter: counter,
      label: '$prefix${counter.toString().padLeft(2, '0')}',
    );
  }

  /// Keeps the last [keep] visit lengths and returns them with the new
  /// average (one decimal).
  static ({List<double> recent, double average}) rollingAverage(
    List<double> recent,
    double newValue, {
    int keep = 10,
  }) {
    final list = <double>[...recent.where((x) => x > 0), newValue];
    final kept = list.length > keep ? list.sublist(list.length - keep) : list;
    final sum = kept.fold<double>(0, (a, b) => a + b);
    return (
      recent: kept,
      average: (sum / kept.length * 10).roundToDouble() / 10,
    );
  }

  static String generateCode([int length = 6]) {
    final random = math.Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(codeAlphabet[random.nextInt(codeAlphabet.length)]);
    }
    return buffer.toString();
  }

  static String? cleanName(String? value) {
    if (value == null) return null;
    final trimmed = value.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.isEmpty || trimmed.length > 80) return null;
    return trimmed;
  }

  /// Which statuses each staff action is allowed from, and where it goes.
  static const Map<String, ({List<String> from, String to})> transitions =
      <String, ({List<String> from, String to})>{
    EntryAction.call: (from: <String>[QueueStatus.waiting], to: QueueStatus.called),
    EntryAction.start: (
      from: <String>[QueueStatus.waiting, QueueStatus.called],
      to: QueueStatus.inConsultation,
    ),
    EntryAction.complete: (from: <String>[QueueStatus.inConsultation], to: QueueStatus.done),
    EntryAction.noShow: (
      from: <String>[QueueStatus.waiting, QueueStatus.called],
      to: QueueStatus.noShow,
    ),
    EntryAction.requeue: (from: <String>[QueueStatus.called], to: QueueStatus.waiting),
    EntryAction.remove: (
      from: <String>[QueueStatus.waiting, QueueStatus.called],
      to: QueueStatus.cancelled,
    ),
  };
}

class TicketNumber {
  const TicketNumber({required this.date, required this.counter, required this.label});

  final String date;
  final int counter;
  final String label;
}

// ------------------------------------------------------------------ dates

String _two(int n) => n.toString().padLeft(2, '0');

/// "2026-11-30"
String ymd(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

DateTime parseYmd(String s) {
  final parts = s.split('-');
  return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
}

DateTime addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

const List<String> _dows = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const List<String> _months = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String shortDow(DateTime d) => _dows[d.weekday - 1];

String monthDay(DateTime d) => '${_months[d.month - 1]} ${d.day}';

/// "Today", "Tomorrow" or "Tue, Dec 1".
String fmtDay(String date, DateTime now) {
  if (date == ymd(now)) return 'Today';
  if (date == ymd(addDays(now, 1))) return 'Tomorrow';
  final d = parseYmd(date);
  return '${shortDow(d)}, ${monthDay(d)}';
}

/// "09:30" -> "9:30 AM"
String fmtTime(String time) {
  final parts = time.split(':');
  final h = int.parse(parts[0]);
  final hour12 = h % 12 == 0 ? 12 : h % 12;
  return '$hour12:${parts[1]} ${h < 12 ? 'AM' : 'PM'}';
}

/// 18 -> "6 PM"
String fmtHour(int h) => '${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'AM' : 'PM'}';

/// 30-minute appointment times from opening until 30 minutes before closing.
List<String> slotTimes(List<int> hours) {
  final out = <String>[];
  for (var m = hours[0] * 60; m <= hours[1] * 60 - 30; m += 30) {
    out.add('${_two(m ~/ 60)}:${_two(m % 60)}');
  }
  return out;
}

DateTime slotStart(String date, String time) {
  final d = parseYmd(date);
  final parts = time.split(':');
  return DateTime(d.year, d.month, d.day, int.parse(parts[0]), int.parse(parts[1]));
}

/// Times still bookable on [date]: inside opening hours and at least
/// 30 minutes from now.
List<String> bookableTimes(DirectoryClinic clinic, String date, DateTime now) {
  final hours = clinic.hoursOn(parseYmd(date));
  if (hours == null) return const <String>[];
  final cutoff = now.add(const Duration(minutes: 30));
  return slotTimes(hours).where((t) => slotStart(date, t).isAfter(cutoff)).toList();
}

/// Open now / when it opens next, from the clinic's weekly hours.
({bool open, String text}) openInfo(DirectoryClinic clinic, DateTime now) {
  final h = clinic.hoursOn(now);
  final hour = now.hour + now.minute / 60;
  if (h != null && hour >= h[0] && hour < h[1]) {
    return (open: true, text: 'Open until ${fmtHour(h[1])}');
  }
  for (var i = 0; i < 8; i++) {
    final d = addDays(now, i);
    final dh = clinic.hoursOn(d);
    if (dh != null && (i > 0 || hour < dh[0])) {
      final when = i == 0 ? 'today' : i == 1 ? 'tomorrow' : shortDow(d);
      return (open: false, text: 'Closed, opens $when ${fmtHour(dh[0])}');
    }
  }
  return (open: false, text: 'Closed');
}

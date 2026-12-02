import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? _date(Object? value) => value is Timestamp ? value.toDate() : null;

int? _int(Object? value) => value is num ? value.toInt() : null;

String? _str(Object? value) =>
    (value is String && value.trim().isNotEmpty) ? value : null;

int _clamp(int value, int min, int max) =>
    value < min ? min : (value > max ? max : value);

/// Queue entry statuses (same strings as the Cloud Functions).
class QueueStatus {
  QueueStatus._();

  static const String waiting = 'waiting';
  static const String called = 'called';
  static const String inConsultation = 'in_consultation';
  static const String done = 'done';
  static const String noShow = 'no_show';
  static const String cancelled = 'cancelled';

  static const List<String> active = <String>[waiting, called, inConsultation];

  static String label(String status) {
    switch (status) {
      case waiting:
        return 'Waiting';
      case called:
        return 'Called';
      case inConsultation:
        return 'With doctor';
      case done:
        return 'Visit complete';
      case noShow:
        return 'Missed';
      case cancelled:
        return 'Left queue';
      default:
        return status;
    }
  }
}

/// Staff actions accepted by the `updateEntry` Cloud Function.
class EntryAction {
  EntryAction._();

  static const String call = 'call';
  static const String start = 'start';
  static const String complete = 'complete';
  static const String noShow = 'noShow';
  static const String requeue = 'requeue';
  static const String remove = 'remove';
  static const String prioritize = 'prioritize';
  static const String unprioritize = 'unprioritize';
}

class QueueEntry {
  const QueueEntry({
    required this.id,
    required this.patientName,
    required this.status,
    required this.priority,
    required this.source,
    required this.ticket,
    this.patientId,
    this.reason,
    this.checkedInAt,
    this.calledAt,
    this.startedAt,
    this.acknowledgedAt,
    this.updatedAt,
    this.position,
    this.peopleAhead,
    this.estimatedWaitMin,
    this.appt,
  });

  factory QueueEntry.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return QueueEntry(
      id: doc.id,
      patientId: _str(d['patientId']),
      patientName: _str(d['patientName']) ?? 'Patient',
      reason: _str(d['reason']),
      status: _str(d['status']) ?? QueueStatus.waiting,
      priority: d['priority'] == true,
      source: _str(d['source']) ?? 'app',
      ticket: _str(d['ticket']) ?? '—',
      checkedInAt: _date(d['checkedInAt']),
      calledAt: _date(d['calledAt']),
      startedAt: _date(d['startedAt']),
      acknowledgedAt: _date(d['acknowledgedAt']),
      updatedAt: _date(d['updatedAt']),
      position: _int(d['position']),
      peopleAhead: _int(d['peopleAhead']),
      estimatedWaitMin: _int(d['estimatedWaitMin']),
      appt: _str(d['appt']),
    );
  }

  final String id;
  final String? patientId;
  final String patientName;
  final String? reason;
  final String status;
  final bool priority;
  final String source;
  final String ticket;
  final DateTime? checkedInAt;
  final DateTime? calledAt;
  final DateTime? startedAt;
  final DateTime? acknowledgedAt;
  final DateTime? updatedAt;
  final int? position;
  final int? peopleAhead;
  final int? estimatedWaitMin;

  /// Appointment time ("09:30") when the patient checked in for a booking.
  final String? appt;

  bool get isWalkIn => source == 'front_desk';
  bool get isAcknowledged => acknowledgedAt != null;
  bool get isActive => QueueStatus.active.contains(status);

  /// Same order as the server: priority first, then earliest check-in.
  static int compareQueueOrder(QueueEntry a, QueueEntry b) {
    if (a.priority != b.priority) return a.priority ? -1 : 1;
    final ta = a.checkedInAt;
    final tb = b.checkedInAt;
    if (ta != null && tb != null) {
      final byTime = ta.compareTo(tb);
      if (byTime != 0) return byTime;
    } else if (ta != null) {
      return -1;
    } else if (tb != null) {
      return 1;
    }
    return a.id.compareTo(b.id);
  }
}

class Clinic {
  const Clinic({
    required this.id,
    required this.name,
    required this.isOpen,
    required this.doctorsOnDuty,
    required this.alertThreshold,
    required this.avgConsultMinutes,
    this.recentDurations = const <double>[],
    this.waitingCount,
    this.newArrivalWait,
    this.ticketDate,
    this.ticketCounter,
  });

  factory Clinic.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final avg = d['avgConsultMinutes'];
    return Clinic(
      id: doc.id,
      name: _str(d['name']) ?? 'Clinic',
      isOpen: d['isOpen'] != false,
      doctorsOnDuty: _clamp(_int(d['doctorsOnDuty']) ?? 1, 1, 50),
      alertThreshold: _clamp(_int(d['alertThreshold']) ?? 2, 1, 20),
      avgConsultMinutes: (avg is num && avg > 0) ? avg.toDouble() : 12.0,
      recentDurations: d['recentDurations'] is List
          ? (d['recentDurations'] as List).whereType<num>().map((x) => x.toDouble()).toList()
          : const <double>[],
      waitingCount: _int(d['waitingCount']),
      newArrivalWait: _int(d['newArrivalWait']),
      ticketDate: _str(d['ticketDate']),
      ticketCounter: _int(d['ticketCounter']),
    );
  }

  final String id;
  final String name;
  final bool isOpen;
  final int doctorsOnDuty;
  final int alertThreshold;
  final double avgConsultMinutes;
  final List<double> recentDurations;

  /// Written by the staff dashboard so patients can see the live wait.
  final int? waitingCount;
  final int? newArrivalWait;
  final String? ticketDate;
  final int? ticketCounter;
}

class QueueOutcome {
  const QueueOutcome({required this.status, this.ticket, this.at});

  final String status;
  final String? ticket;
  final DateTime? at;
}

class AppUser {
  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    this.clinicId,
    this.activeClinicId,
    this.activeEntryId,
    this.lastOutcome,
  });

  factory AppUser.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};

    String? activeClinicId;
    String? activeEntryId;
    final active = d['activeQueue'];
    if (active is Map) {
      activeClinicId = _str(active['clinicId']);
      activeEntryId = _str(active['entryId']);
    }

    QueueOutcome? outcome;
    final last = d['lastQueueOutcome'];
    if (last is Map) {
      final status = _str(last['status']);
      if (status != null) {
        outcome = QueueOutcome(
          status: status,
          ticket: _str(last['ticket']),
          at: _date(last['at']),
        );
      }
    }

    return AppUser(
      uid: doc.id,
      name: _str(d['name']) ?? 'Clinic Flow user',
      email: _str(d['email']) ?? '',
      role: _str(d['role']) ?? 'patient',
      clinicId: _str(d['clinicId']),
      activeClinicId: activeClinicId,
      activeEntryId: activeEntryId,
      lastOutcome: outcome,
    );
  }

  final String uid;
  final String name;
  final String email;
  final String role;
  final String? clinicId;
  final String? activeClinicId;
  final String? activeEntryId;
  final QueueOutcome? lastOutcome;

  bool get isStaff => role == 'staff';
  bool get isPatient => role == 'patient';

  String get firstName {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts.first.isEmpty ? 'there' : parts.first;
  }

  String get initial => name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
}

/// Weekday keys used in the directory's "hours" map (0 = Sunday).
const List<String> kDayKeys = <String>['sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat'];

/// A clinic on the map. Only clinics with [live] run ClinicFlow's queue.
class DirectoryClinic {
  const DirectoryClinic({
    required this.id,
    required this.name,
    required this.area,
    required this.street,
    required this.phone,
    required this.lat,
    required this.lon,
    required this.hours,
    required this.services,
    required this.live,
  });

  factory DirectoryClinic.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final hours = <int, List<int>>{};
    final raw = d['hours'];
    if (raw is Map) {
      for (var i = 0; i < kDayKeys.length; i++) {
        final v = raw[kDayKeys[i]];
        if (v is List && v.length == 2 && v[0] is num && v[1] is num) {
          hours[i] = <int>[(v[0] as num).toInt(), (v[1] as num).toInt()];
        }
      }
    }
    final lat = d['lat'], lon = d['lon'];
    return DirectoryClinic(
      id: doc.id,
      name: _str(d['name']) ?? 'Clinic',
      area: _str(d['area']) ?? '',
      street: _str(d['street']) ?? '',
      phone: _str(d['phone']) ?? '',
      lat: lat is num ? lat.toDouble() : 45.4215,
      lon: lon is num ? lon.toDouble() : -75.6972,
      hours: hours,
      services: d['services'] is List
          ? (d['services'] as List).whereType<String>().toList()
          : const <String>[],
      live: d['live'] == true,
    );
  }

  final String id;
  final String name;
  final String area;
  final String street;
  final String phone;
  final double lat;
  final double lon;

  /// Opening hours per weekday (0 = Sunday): [open hour, close hour].
  final Map<int, List<int>> hours;
  final List<String> services;
  final bool live;

  /// Dart's weekday is 1 (Mon) to 7 (Sun); % 7 maps Sunday to 0.
  List<int>? hoursOn(DateTime day) => hours[day.weekday % 7];
}

class AppointmentStatus {
  AppointmentStatus._();

  static const String booked = 'booked';
  static const String checkedIn = 'checked_in';
  static const String cancelled = 'cancelled';
}

class Appointment {
  const Appointment({
    required this.id,
    required this.name,
    required this.clinicId,
    required this.clinicName,
    required this.date,
    required this.time,
    required this.reason,
    required this.status,
    this.accountId,
    this.cancelledBy,
  });

  factory Appointment.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Appointment(
      id: doc.id,
      accountId: _str(d['accountId']),
      name: _str(d['name']) ?? 'Patient',
      clinicId: _str(d['clinicId']) ?? '',
      clinicName: _str(d['clinicName']) ?? 'Clinic',
      date: _str(d['date']) ?? '1970-01-01',
      time: _str(d['time']) ?? '00:00',
      reason: _str(d['reason']) ?? 'General visit',
      status: _str(d['status']) ?? AppointmentStatus.booked,
      cancelledBy: _str(d['cancelledBy']),
    );
  }

  final String id;
  final String? accountId;
  final String name;
  final String clinicId;
  final String clinicName;

  /// "2026-12-01" and "09:30", in the clinic's local time.
  final String date;
  final String time;
  final String reason;
  final String status;
  final String? cancelledBy;

  bool get isBooked => status == AppointmentStatus.booked;

  DateTime get startsAt {
    final p = date.split('-');
    final t = time.split(':');
    if (p.length != 3 || t.length != 2) return DateTime(1970);
    return DateTime(
      int.tryParse(p[0]) ?? 1970,
      int.tryParse(p[1]) ?? 1,
      int.tryParse(p[2]) ?? 1,
      int.tryParse(t[0]) ?? 0,
      int.tryParse(t[1]) ?? 0,
    );
  }
}

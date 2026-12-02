import 'package:cloud_firestore/cloud_firestore.dart';

import '../config.dart';
import '../data/sample_clinics.dart';
import '../models/models.dart';
import 'queue_logic.dart';

/// A user-facing error message.
class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class CalledPatient {
  const CalledPatient({required this.ticket, required this.patientName});

  final String ticket;
  final String patientName;
}

/// Every read and write ClinicFlow makes, straight to Firestore.
/// firestore.rules decides who may do what, so a patient can never move
/// themselves up the queue or read another patient's details.
class Api {
  Api._();

  static FirebaseFirestore get _db => FirebaseFirestore.instance;

  // ---------------------------------------------------------------- references

  static DocumentReference<Map<String, dynamic>> userDoc(String uid) =>
      _db.collection('users').doc(uid);

  static DocumentReference<Map<String, dynamic>> clinicDoc(String clinicId) =>
      _db.collection('clinics').doc(clinicId);

  static CollectionReference<Map<String, dynamic>> queueCol(String clinicId) =>
      clinicDoc(clinicId).collection('queue');

  static DocumentReference<Map<String, dynamic>> entryDoc(String clinicId, String entryId) =>
      queueCol(clinicId).doc(entryId);

  static DocumentReference<Map<String, dynamic>> _privateDoc(String clinicId) =>
      clinicDoc(clinicId).collection('private').doc('settings');

  static DocumentReference<Map<String, dynamic>> _codeDoc(String code) =>
      _db.collection('checkinCodes').doc(code);

  static CollectionReference<Map<String, dynamic>> get _directory =>
      _db.collection('directory');

  static CollectionReference<Map<String, dynamic>> get _appointments =>
      _db.collection('appointments');

  static DocumentReference<Map<String, dynamic>> _slotDoc(String clinicId, String date, String time) =>
      _db.collection('bookedSlots').doc('${clinicId}_${date}_${time.replaceAll(':', '')}');

  // ------------------------------------------------------------------- streams

  static Stream<AppUser?> watchUser(String uid) => userDoc(uid)
      .snapshots()
      .map((snap) => snap.exists ? AppUser.fromSnapshot(snap) : null);

  static Stream<Clinic?> watchClinic(String clinicId) => clinicDoc(clinicId)
      .snapshots()
      .map((snap) => snap.exists ? Clinic.fromSnapshot(snap) : null);

  static Stream<String?> watchCheckInCode(String clinicId) =>
      _privateDoc(clinicId).snapshots().map((snap) {
        final code = snap.data()?['checkinCode'];
        return code is String && code.isNotEmpty ? code : null;
      });

  /// Everyone waiting, called or with a doctor (staff only).
  static Stream<List<QueueEntry>> watchActiveQueue(String clinicId) => queueCol(clinicId)
      .where('status', whereIn: QueueStatus.active)
      .snapshots()
      .map((snap) => snap.docs.map(QueueEntry.fromSnapshot).toList());

  static Stream<List<DirectoryClinic>> watchDirectory() => _directory
      .snapshots()
      .map((snap) => snap.docs.map(DirectoryClinic.fromSnapshot).toList());

  static Stream<List<Appointment>> watchMyAppointments(String uid) => _appointments
      .where('accountId', isEqualTo: uid)
      .snapshots()
      .map((snap) => snap.docs.map(Appointment.fromSnapshot).toList());

  static Stream<List<Appointment>> watchClinicAppointments(String clinicId) => _appointments
      .where('clinicId', isEqualTo: clinicId)
      .snapshots()
      .map((snap) => snap.docs.map(Appointment.fromSnapshot).toList());

  /// Times already booked at a clinic on a day, e.g. {"09:00", "10:30"}.
  static Stream<Set<String>> watchBookedTimes(String clinicId, String date) => _db
      .collection('bookedSlots')
      .where('clinicDate', isEqualTo: '${clinicId}_$date')
      .snapshots()
      .map((snap) => snap.docs.map((d) => d.data()['time']).whereType<String>().toSet());

  // ------------------------------------------------------------------ errors

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException {
      rethrow;
    } on FirebaseException catch (e) {
      switch (e.code) {
        case 'permission-denied':
          throw const ApiException("That isn't allowed for this account.");
        case 'unavailable':
        case 'deadline-exceeded':
          throw const ApiException('No connection. Check your internet and try again.');
        case 'aborted':
          throw const ApiException('Something changed at the same time. Please try again.');
        default:
          throw const ApiException('Something went wrong. Please try again.');
      }
    } catch (_) {
      throw const ApiException('Something went wrong. Please try again.');
    }
  }

  static Map<String, Object?> _newEntry({
    required String name,
    required String source,
    required String ticket,
    String? patientId,
    String? reason,
    String? code,
    String? appt,
  }) =>
      <String, Object?>{
        'patientId': patientId,
        'patientName': name,
        'reason': reason,
        'status': QueueStatus.waiting,
        'priority': false,
        'source': source,
        'ticket': ticket,
        'code': code,
        'appt': appt,
        'checkedInAt': FieldValue.serverTimestamp(),
        'calledAt': null,
        'startedAt': null,
        'completedAt': null,
        'acknowledgedAt': null,
        'position': null,
        'peopleAhead': null,
        'estimatedWaitMin': null,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  // ------------------------------------------------------------------ profiles

  static Future<void> createPatientProfile({
    required String uid,
    required String name,
    required String email,
  }) {
    var clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) clean = 'Patient';
    if (clean.length > 80) clean = clean.substring(0, 80);
    return userDoc(uid).set(<String, dynamic>{
      'name': clean,
      'email': email.trim(),
      'role': 'patient',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // ------------------------------------------------------- patient: check in

  /// Returns true if the patient was already checked in.
  static Future<bool> checkIn({
    required AppUser user,
    required String code,
    String? reason,
  }) =>
      _guard(() async {
        final codeSnap = await _codeDoc(code).get();
        final rawClinicId = codeSnap.data()?['clinicId'];
        if (!codeSnap.exists || rawClinicId is! String) {
          throw const ApiException(
              "That check-in code isn't valid. Scan the QR code at the front desk.");
        }
        final String clinicId = rawClinicId;

        // A booking for today at this clinic is marked as checked in.
        final today = ymd(DateTime.now());
        final mine = await _appointments.where('accountId', isEqualTo: user.uid).get();
        QueryDocumentSnapshot<Map<String, dynamic>>? appt;
        for (final d in mine.docs) {
          final a = d.data();
          if (a['clinicId'] == clinicId && a['date'] == today && a['status'] == AppointmentStatus.booked) {
            appt = d;
            break;
          }
        }

        return _db.runTransaction<bool>((t) async {
          final userSnap = await t.get(userDoc(user.uid));
          final clinicSnap = await t.get(clinicDoc(clinicId));
          if (!clinicSnap.exists) throw const ApiException('This clinic could not be found.');

          final active = userSnap.data()?['activeQueue'];
          if (active is Map && active['clinicId'] is String && active['entryId'] is String) {
            final existing = await t.get(entryDoc(active['clinicId'] as String, active['entryId'] as String));
            if (existing.exists && QueueStatus.active.contains(existing.data()?['status'])) {
              return true;
            }
          }

          final clinic = Clinic.fromSnapshot(clinicSnap);
          if (!clinic.isOpen) {
            throw const ApiException(
                "This clinic isn't accepting check-ins right now. Please see the front desk.");
          }

          final ticket = QueueLogic.nextTicket(clinic.ticketDate, clinic.ticketCounter, 'A', DateTime.now());
          final eRef = queueCol(clinicId).doc();
          t.update(clinicDoc(clinicId), <String, dynamic>{
            'ticketDate': ticket.date,
            'ticketCounter': ticket.counter,
          });
          t.set(
            eRef,
            _newEntry(
              patientId: user.uid,
              name: QueueLogic.cleanName(user.name) ?? 'Patient',
              reason: reason ?? appt?.data()['reason'] as String?,
              source: 'app',
              ticket: ticket.label,
              code: code,
              appt: appt?.data()['time'] as String?,
            ),
          );
          t.update(userDoc(user.uid), <String, dynamic>{
            'activeQueue': <String, String>{'clinicId': clinicId, 'entryId': eRef.id},
          });
          final apptRef = appt?.reference;
          if (apptRef != null) {
            t.update(apptRef, <String, dynamic>{
              'status': AppointmentStatus.checkedIn,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
          return false;
        });
      });

  /// "I'm on my way".
  static Future<void> acknowledge(String clinicId, String entryId) => _guard(() async {
        await entryDoc(clinicId, entryId).update(<String, dynamic>{
          'acknowledgedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

  static Future<void> leaveQueue(String uid, String clinicId, String entryId) => _guard(() async {
        await _db.runTransaction<void>((t) async {
          final snap = await t.get(entryDoc(clinicId, entryId));
          final data = snap.data();
          final status = data?['status'];
          if (snap.exists && data?['patientId'] == uid && (status == QueueStatus.waiting || status == QueueStatus.called)) {
            t.update(snap.reference, <String, dynamic>{
              'status': QueueStatus.cancelled,
              'completedAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            });
            t.update(userDoc(uid), <String, dynamic>{
              'activeQueue': FieldValue.delete(),
              'lastQueueOutcome': <String, Object?>{
                'status': QueueStatus.cancelled,
                'ticket': data?['ticket'],
                'clinicId': clinicId,
                'entryId': entryId,
                'at': FieldValue.serverTimestamp(),
              },
            });
          } else if (status == QueueStatus.inConsultation) {
            throw const ApiException("You're already with the care team.");
          } else {
            t.update(userDoc(uid), <String, dynamic>{'activeQueue': FieldValue.delete()});
          }
        });
      });

  /// Called by the patient's app when their visit ends (done, missed or
  /// removed): clears the active check-in and remembers how it ended.
  static Future<void> finishVisit(String uid, QueueEntry entry, String clinicId) => _guard(() async {
        await userDoc(uid).update(<String, dynamic>{
          'activeQueue': FieldValue.delete(),
          'lastQueueOutcome': <String, Object?>{
            'status': entry.status,
            'ticket': entry.ticket,
            'clinicId': clinicId,
            'entryId': entry.id,
            'at': FieldValue.serverTimestamp(),
          },
        });
      });

  /// For a check-in that no longer exists.
  static Future<void> clearActiveQueue(String uid) => _guard(() async {
        await userDoc(uid).update(<String, dynamic>{'activeQueue': FieldValue.delete()});
      });

  // ----------------------------------------------------------- staff: queue

  /// Calls the first patient in [waiting], which must be in queue order.
  static Future<CalledPatient?> callNext(String clinicId, List<QueueEntry> waiting) =>
      _guard(() async {
        if (waiting.isEmpty) return null;
        final next = waiting.first;
        await _db.runTransaction<void>((t) async {
          final snap = await t.get(entryDoc(clinicId, next.id));
          if (!snap.exists || snap.data()?['status'] != QueueStatus.waiting) {
            throw const ApiException('The queue just changed. Press "Call next patient" again.');
          }
          t.update(snap.reference, <String, dynamic>{
            'status': QueueStatus.called,
            'calledAt': FieldValue.serverTimestamp(),
            'position': 0,
            'peopleAhead': 0,
            'estimatedWaitMin': 0,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        });
        return CalledPatient(ticket: next.ticket, patientName: next.patientName);
      });

  static Future<void> updateEntry({
    required String clinicId,
    required String entryId,
    required String action,
  }) =>
      _guard(() async {
        await _db.runTransaction<void>((t) async {
          final ref = entryDoc(clinicId, entryId);
          final snap = await t.get(ref);
          if (!snap.exists) throw const ApiException('That patient is no longer in the queue.');
          final entry = QueueEntry.fromSnapshot(snap);
          final clinicSnap = await t.get(clinicDoc(clinicId));

          if (action == EntryAction.prioritize || action == EntryAction.unprioritize) {
            if (entry.status != QueueStatus.waiting) {
              throw const ApiException('Only waiting patients can be prioritized.');
            }
            t.update(ref, <String, dynamic>{
              'priority': action == EntryAction.prioritize,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            return;
          }

          final move = QueueLogic.transitions[action];
          if (move == null) throw const ApiException('Unknown action.');
          if (!move.from.contains(entry.status)) {
            throw ApiException(
                "That action isn't available: the patient is now ${QueueStatus.label(entry.status).toLowerCase()}.");
          }

          final update = <String, dynamic>{
            'status': move.to,
            'updatedAt': FieldValue.serverTimestamp(),
          };
          switch (move.to) {
            case QueueStatus.called:
              update.addAll(<String, dynamic>{
                'calledAt': FieldValue.serverTimestamp(),
                'position': 0,
                'peopleAhead': 0,
                'estimatedWaitMin': 0,
              });
            case QueueStatus.inConsultation:
              update.addAll(<String, dynamic>{
                'startedAt': FieldValue.serverTimestamp(),
                'position': 0,
                'peopleAhead': 0,
                'estimatedWaitMin': 0,
              });
              if (entry.calledAt == null) update['calledAt'] = FieldValue.serverTimestamp();
            case QueueStatus.waiting:
              update['calledAt'] = null;
              update['acknowledgedAt'] = null;
            default:
              update['completedAt'] = FieldValue.serverTimestamp();
          }
          t.update(ref, update);

          // Real visit lengths feed the clinic's average (ignore taps under
          // a minute and visits left open for hours).
          final started = entry.startedAt;
          if (move.to == QueueStatus.done && started != null && clinicSnap.exists) {
            final minutes = DateTime.now().difference(started).inSeconds / 60;
            if (minutes >= 1 && minutes <= 180) {
              final clinic = Clinic.fromSnapshot(clinicSnap);
              final r = QueueLogic.rollingAverage(clinic.recentDurations, (minutes * 10).round() / 10);
              t.update(clinicDoc(clinicId), <String, dynamic>{
                'recentDurations': r.recent,
                'avgConsultMinutes': r.average,
              });
            }
          }
        });
      });

  /// Returns the new ticket, e.g. "W04".
  static Future<String> addWalkIn(String clinicId, {required String name, String? reason}) =>
      _guard(() async {
        final clean = QueueLogic.cleanName(name);
        if (clean == null) throw const ApiException("Enter the patient's name (up to 80 characters).");
        return _db.runTransaction<String>((t) async {
          final clinicSnap = await t.get(clinicDoc(clinicId));
          if (!clinicSnap.exists) throw const ApiException('Clinic not found.');
          final clinic = Clinic.fromSnapshot(clinicSnap);
          final ticket = QueueLogic.nextTicket(clinic.ticketDate, clinic.ticketCounter, 'W', DateTime.now());
          t.update(clinicDoc(clinicId), <String, dynamic>{
            'ticketDate': ticket.date,
            'ticketCounter': ticket.counter,
          });
          t.set(queueCol(clinicId).doc(), _newEntry(name: clean, reason: reason, source: 'front_desk', ticket: ticket.label));
          return ticket.label;
        });
      });

  /// Keeps every waiting patient's position and estimate up to date, plus the
  /// clinic's public wait summary. Run by the staff dashboard whenever the
  /// queue or the clinic settings change; writes nothing when all is current.
  static Future<void> syncQueue(String clinicId, Clinic clinic, List<QueueEntry> active) =>
      _guard(() async {
        final waiting = active.where((e) => e.status == QueueStatus.waiting).toList();
        final updates = QueueLogic.queueUpdates(waiting, clinic);
        final newWait = QueueLogic.estimateWait(waiting.length, clinic.avgConsultMinutes, clinic.doctorsOnDuty);
        final summaryChanged = clinic.waitingCount != waiting.length || clinic.newArrivalWait != newWait;
        if (updates.isEmpty && !summaryChanged) return;
        final batch = _db.batch();
        updates.forEach((id, fields) {
          batch.update(entryDoc(clinicId, id), <String, dynamic>{...fields, 'updatedAt': FieldValue.serverTimestamp()});
        });
        if (summaryChanged) {
          batch.update(clinicDoc(clinicId), <String, dynamic>{
            'waitingCount': waiting.length,
            'newArrivalWait': newWait,
          });
        }
        await batch.commit();
      });

  static Future<void> updateClinicSettings(
    String clinicId, {
    int? doctorsOnDuty,
    int? alertThreshold,
    int? avgConsultMinutes,
    bool? isOpen,
  }) =>
      _guard(() async {
        final update = <String, dynamic>{};
        if (doctorsOnDuty != null) update['doctorsOnDuty'] = doctorsOnDuty.clamp(1, 20);
        if (alertThreshold != null) update['alertThreshold'] = alertThreshold.clamp(1, 10);
        if (avgConsultMinutes != null) {
          final avg = avgConsultMinutes.clamp(1, 120);
          update['avgConsultMinutes'] = avg;
          update['recentDurations'] = <int>[avg];
        }
        if (isOpen != null) update['isOpen'] = isOpen;
        if (update.isEmpty) return;
        await clinicDoc(clinicId).update(update);
      });

  static Future<void> regenerateCheckInCode(String clinicId) => _guard(() async {
        await _db.runTransaction<void>((t) async {
          final privateSnap = await t.get(_privateDoc(clinicId));
          String? candidate;
          for (var i = 0; i < 6 && candidate == null; i++) {
            final c = QueueLogic.generateCode();
            final existing = await t.get(_codeDoc(c));
            if (!existing.exists) candidate = c;
          }
          if (candidate == null) throw const ApiException("Couldn't create a new code. Please try again.");
          final old = privateSnap.data()?['checkinCode'];
          if (old is String && old.isNotEmpty) t.delete(_codeDoc(old));
          t.set(_codeDoc(candidate), <String, dynamic>{
            'clinicId': clinicId,
            'createdAt': FieldValue.serverTimestamp(),
          });
          t.set(
            _privateDoc(clinicId),
            <String, dynamic>{'checkinCode': candidate, 'updatedAt': FieldValue.serverTimestamp()},
            SetOptions(merge: true),
          );
        });
      });

  /// First run for a staff account: creates its clinic, the check-in code,
  /// the sample Ottawa clinic directory and three sample bookings.
  static Future<void> setUpClinic(String clinicId, {required String checkInCode}) => _guard(() async {
        final code = checkInCode.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
        if (!RegExp(r'^[A-Z0-9]{4,12}$').hasMatch(code)) {
          throw const ApiException('Use 4 to 12 letters or numbers for the check-in code.');
        }
        final existingCode = await _codeDoc(code).get();
        if (existingCode.exists && existingCode.data()?['clinicId'] != clinicId) {
          throw const ApiException('That check-in code is already used by another clinic.');
        }
        final directory = await _directory.get();
        final have = directory.docs.map((d) => d.id).toSet();

        Map<String, Object?>? mine;
        for (final c in kSampleClinics) {
          if (c['id'] == clinicId) mine = c;
        }
        final clinicName = (mine?['name'] as String?) ?? 'My clinic';

        final batch = _db.batch();
        for (final c in kSampleClinics) {
          final id = c['id']! as String;
          if (have.contains(id)) continue;
          final data = Map<String, Object?>.from(c)..remove('id');
          batch.set(_directory.doc(id), data);
        }
        batch.set(clinicDoc(clinicId), <String, dynamic>{
          'name': clinicName,
          'isOpen': true,
          'doctorsOnDuty': 1,
          'alertThreshold': 2,
          'avgConsultMinutes': 12,
          'recentDurations': <int>[12],
          'ticketDate': null,
          'ticketCounter': 0,
          'waitingCount': 0,
          'newArrivalWait': 0,
        });
        batch.set(_privateDoc(clinicId), <String, dynamic>{
          'checkinCode': code,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (!existingCode.exists) {
          batch.set(_codeDoc(code), <String, dynamic>{
            'clinicId': clinicId,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }

        // Sample bookings on the next two days the clinic is open.
        final hours = <int, List<int>>{};
        final rawHours = mine?['hours'];
        if (rawHours is Map) {
          for (var i = 0; i < kDayKeys.length; i++) {
            final v = rawHours[kDayKeys[i]];
            if (v is List<int> && v.length == 2) hours[i] = v;
          }
        }
        final days = <String>[];
        for (var i = 1; i < 10 && days.length < 2; i++) {
          final d = addDays(DateTime.now(), i);
          if (hours[d.weekday % 7] != null) days.add(ymd(d));
        }
        if (days.length == 2) {
          final samples = <({String name, String date, String time, String reason})>[
            (name: 'Grace Kim', date: days[0], time: '09:00', reason: 'Follow-up'),
            (name: 'Omar Haddad', date: days[0], time: '10:30', reason: 'Prescription renewal'),
            (name: 'Emma Roy', date: days[1], time: '14:00', reason: 'New symptoms'),
          ];
          for (final s in samples) {
            final aRef = _appointments.doc();
            batch.set(aRef, <String, dynamic>{
              'accountId': null,
              'name': s.name,
              'clinicId': clinicId,
              'clinicName': clinicName,
              'date': s.date,
              'time': s.time,
              'reason': s.reason,
              'status': AppointmentStatus.booked,
              'cancelledBy': null,
              'createdAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            });
            batch.set(_slotDoc(clinicId, s.date, s.time), <String, dynamic>{
              'clinicId': clinicId,
              'date': s.date,
              'time': s.time,
              'clinicDate': '${clinicId}_${s.date}',
              'appointmentId': aRef.id,
            });
          }
        }
        await batch.commit();
      });

  // ------------------------------------------------------------ appointments

  static Future<void> bookAppointment({
    required AppUser user,
    required DirectoryClinic clinic,
    required String date,
    required String time,
    required String reason,
  }) =>
      _guard(() async {
        if (!kVisitReasons.contains(reason)) throw const ApiException('Choose a reason for your visit.');
        if (!bookableTimes(clinic, date, DateTime.now()).contains(time)) {
          throw const ApiException('That time is no longer available. Please choose another.');
        }
        final mine = await _appointments.where('accountId', isEqualTo: user.uid).get();
        final clash = mine.docs.any((d) {
          final a = d.data();
          return a['date'] == date && a['time'] == time && a['status'] != AppointmentStatus.cancelled;
        });
        if (clash) throw const ApiException('You already have an appointment at that time.');

        await _db.runTransaction<void>((t) async {
          final slot = _slotDoc(clinic.id, date, time);
          final taken = await t.get(slot);
          if (taken.exists) throw const ApiException('That time was just taken. Please choose another.');
          final aRef = _appointments.doc();
          t.set(aRef, <String, dynamic>{
            'accountId': user.uid,
            'name': QueueLogic.cleanName(user.name) ?? 'Patient',
            'clinicId': clinic.id,
            'clinicName': clinic.name,
            'date': date,
            'time': time,
            'reason': reason,
            'status': AppointmentStatus.booked,
            'cancelledBy': null,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
          t.set(slot, <String, dynamic>{
            'clinicId': clinic.id,
            'date': date,
            'time': time,
            'clinicDate': '${clinic.id}_$date',
            'appointmentId': aRef.id,
          });
        });
      });

  /// [byClinic] = cancelled from the staff dashboard.
  static Future<void> cancelAppointment(Appointment appt, {required bool byClinic}) => _guard(() async {
        if (!appt.isBooked) throw const ApiException('This appointment can no longer be cancelled.');
        final batch = _db.batch();
        batch.update(_appointments.doc(appt.id), <String, dynamic>{
          'status': AppointmentStatus.cancelled,
          'cancelledBy': byClinic ? 'clinic' : 'patient',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        batch.delete(_slotDoc(appt.clinicId, appt.date, appt.time));
        await batch.commit();
      });
}

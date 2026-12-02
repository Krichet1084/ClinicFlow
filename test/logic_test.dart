import 'package:clinic_flow/models/models.dart';
import 'package:clinic_flow/services/queue_logic.dart';
import 'package:clinic_flow/utils/check_in_code.dart';
import 'package:clinic_flow/utils/format.dart';
import 'package:flutter_test/flutter_test.dart';

QueueEntry _entry(String id, {bool priority = false, DateTime? at}) => QueueEntry(
      id: id,
      patientName: id,
      status: QueueStatus.waiting,
      priority: priority,
      source: 'app',
      ticket: id,
      checkedInAt: at,
    );

void main() {
  group('CheckInCode', () {
    test('scans only accept Clinic Flow QR codes', () {
      expect(CheckInCode.parseScan('clinicflow:checkin:QUEUE7'), 'QUEUE7');
      expect(CheckInCode.parseScan('ClinicFlow:CheckIn:queue7'), 'QUEUE7');
      expect(CheckInCode.parseScan('https://example.com'), isNull);
      expect(CheckInCode.parseScan(null), isNull);
    });

    test('manual entry is forgiving', () {
      expect(CheckInCode.parseManual(' que-ue 7 '), 'QUEUE7');
      expect(CheckInCode.parseManual('clinicflow:checkin:ABC234'), 'ABC234');
      expect(CheckInCode.parseManual('ab'), isNull);
    });

    test('payload round-trips', () {
      expect(CheckInCode.parseScan(CheckInCode.qrPayload('RVR234')), 'RVR234');
    });
  });

  group('format', () {
    test('wait range', () {
      expect(waitRangeLabel(null), 'Calculating…');
      expect(waitRangeLabel(0), 'Any moment now');
      expect(waitRangeLabel(4), 'About 1–7 min');
      expect(waitRangeLabel(24), 'About 18–30 min');
    });

    test('people ahead', () {
      expect(peopleAheadLabel(0), "You're next!");
      expect(peopleAheadLabel(1), '1 person ahead of you');
      expect(peopleAheadLabel(3), '3 people ahead of you');
    });

    test('durations', () {
      final now = DateTime(2026, 11, 14, 12);
      expect(durationLabel(now.subtract(const Duration(seconds: 20)), now), '<1 min');
      expect(durationLabel(now.subtract(const Duration(minutes: 12)), now), '12 min');
      expect(durationLabel(now.subtract(const Duration(minutes: 65)), now), '1 h 5 min');
      expect(agoLabel(now.subtract(const Duration(seconds: 3)), now), 'just now');
      expect(agoLabel(now.subtract(const Duration(minutes: 2)), now), '2 min ago');
    });

    test('average minutes', () {
      expect(formatMinutes(12), '12 min');
      expect(formatMinutes(11.5), '11.5 min');
    });
  });

  test('queue order matches the server: priority, then check-in time', () {
    final t = DateTime(2026, 11, 14, 9);
    final list = <QueueEntry>[
      _entry('late', at: t.add(const Duration(minutes: 5))),
      _entry('early', at: t),
      _entry('urgent', priority: true, at: t.add(const Duration(minutes: 9))),
      _entry('pending'),
    ]..sort(QueueEntry.compareQueueOrder);
    expect(list.map((e) => e.id).toList(), <String>['urgent', 'early', 'late', 'pending']);
  });

  group('QueueLogic', () {
    Clinic clinic({double avg = 10, int doctors = 2}) => Clinic(
          id: 'c',
          name: 'C',
          isOpen: true,
          doctorsOnDuty: doctors,
          alertThreshold: 2,
          avgConsultMinutes: avg,
        );

    test('positions, people ahead and estimates follow queue order', () {
      final t = DateTime(2026, 11, 30, 9);
      final updates = QueueLogic.queueUpdates(<QueueEntry>[
        _entry('b', at: t.add(const Duration(minutes: 2))),
        _entry('a', at: t),
        _entry('p', priority: true, at: t.add(const Duration(minutes: 5))),
      ], clinic());
      expect(updates['p']!['position'], 1);
      expect(updates['a']!['position'], 2);
      expect(updates['a']!['estimatedWaitMin'], 5); // 1 ahead * 10 min / 2 doctors
      expect(updates['b']!['peopleAhead'], 2);
      expect(updates['b']!['estimatedWaitMin'], 10);
    });

    test('entries already up to date are skipped', () {
      const e = QueueEntry(
        id: 'x',
        patientName: 'x',
        status: QueueStatus.waiting,
        priority: false,
        source: 'app',
        ticket: 'A01',
        position: 1,
        peopleAhead: 0,
        estimatedWaitMin: 0,
      );
      expect(QueueLogic.queueUpdates(<QueueEntry>[e], clinic()), isEmpty);
    });

    test('tickets restart each day', () {
      final now = DateTime(2026, 11, 30, 10);
      expect(QueueLogic.nextTicket('2026-11-30', 6, 'A', now).label, 'A07');
      expect(QueueLogic.nextTicket('2026-11-29', 40, 'W', now).label, 'W01');
      expect(QueueLogic.nextTicket(null, null, 'A', now).counter, 1);
    });

    test('rolling average keeps the last 10 visits', () {
      final r = QueueLogic.rollingAverage(List<double>.filled(10, 10), 20);
      expect(r.recent.length, 10);
      expect(r.average, 11);
    });

    test('generated codes use the unambiguous alphabet', () {
      for (var i = 0; i < 100; i++) {
        final code = QueueLogic.generateCode();
        expect(code.length, 6);
        expect(code.split('').every(QueueLogic.codeAlphabet.contains), isTrue);
      }
    });

    test('staff transitions only allow sensible moves', () {
      expect(QueueLogic.transitions[EntryAction.call]!.from, contains(QueueStatus.waiting));
      expect(QueueLogic.transitions[EntryAction.complete]!.from, isNot(contains(QueueStatus.waiting)));
      expect(QueueLogic.transitions[EntryAction.requeue]!.to, QueueStatus.waiting);
    });
  });

  group('dates and slots', () {
    const clinic = DirectoryClinic(
      id: 'c',
      name: 'C',
      area: 'A',
      street: 'S',
      phone: 'P',
      lat: 45.4,
      lon: -75.7,
      hours: <int, List<int>>{1: <int>[9, 11], 6: <int>[10, 11]}, // Mon, Sat
      services: <String>[],
      live: false,
    );

    test('formats days and times', () {
      final now = DateTime(2026, 11, 30, 8); // a Monday
      expect(fmtDay('2026-11-30', now), 'Today');
      expect(fmtDay('2026-12-01', now), 'Tomorrow');
      expect(fmtDay('2026-12-03', now), 'Thu, Dec 3');
      expect(fmtTime('09:30'), '9:30 AM');
      expect(fmtTime('12:00'), '12:00 PM');
      expect(fmtTime('00:30'), '12:30 AM');
      expect(fmtHour(18), '6 PM');
    });

    test('slots run every 30 min until 30 min before closing', () {
      expect(slotTimes(<int>[9, 11]), <String>['09:00', '09:30', '10:00', '10:30']);
    });

    test('bookable times skip closed days and past times', () {
      final monday8 = DateTime(2026, 11, 30, 8);
      expect(bookableTimes(clinic, '2026-11-30', monday8), <String>['09:00', '09:30', '10:00', '10:30']);
      final monday940 = DateTime(2026, 11, 30, 9, 40);
      expect(bookableTimes(clinic, '2026-11-30', monday940), <String>['10:30']);
      expect(bookableTimes(clinic, '2026-12-01', monday8), isEmpty); // Tuesday closed
    });

    test('open now and next opening', () {
      expect(openInfo(clinic, DateTime(2026, 11, 30, 10)).open, isTrue);
      expect(openInfo(clinic, DateTime(2026, 11, 30, 12)).text, 'Closed, opens Sat 10 AM');
      expect(openInfo(clinic, DateTime(2026, 11, 30, 7)).text, 'Closed, opens today 9 AM');
    });

    test('Sunday maps to weekday key 0', () {
      expect(clinic.hoursOn(DateTime(2026, 12, 5)), <int>[10, 11]); // Saturday
      expect(clinic.hoursOn(DateTime(2026, 12, 6)), isNull); // Sunday
    });
  });
}

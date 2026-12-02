import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/api.dart';
import '../../services/queue_logic.dart';
import '../../widgets/common.dart';

/// Upcoming bookings at this clinic, shown on the staff dashboard.
class StaffAppointments extends StatefulWidget {
  const StaffAppointments({super.key, required this.clinicId});

  final String clinicId;

  @override
  State<StaffAppointments> createState() => _StaffAppointmentsState();
}

class _StaffAppointmentsState extends State<StaffAppointments> {
  late final Stream<List<Appointment>> _stream = Api.watchClinicAppointments(widget.clinicId);
  final Set<String> _busy = <String>{};

  Future<void> _cancel(Appointment a) async {
    final ok = await confirmAction(
      context,
      title: 'Cancel ${a.name}\'s appointment?',
      message: '${fmtDay(a.date, DateTime.now())} at ${fmtTime(a.time)}. '
          'The patient will see it as cancelled by the clinic.',
      confirmLabel: 'Cancel appointment',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy.add(a.id));
    try {
      await Api.cancelAppointment(a, byClinic: true);
      if (mounted) showSnack(context, 'Appointment cancelled.');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy.remove(a.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<List<Appointment>>(
      stream: _stream,
      builder: (context, snapshot) {
        final now = DateTime.now();
        final cutoff = now.subtract(const Duration(minutes: 30));
        final list = (snapshot.data ?? const <Appointment>[])
            .where((a) => a.status != AppointmentStatus.cancelled && a.startsAt.isAfter(cutoff))
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Upcoming appointments (${list.length})',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            if (snapshot.hasError)
              const Text('Could not load appointments.')
            else if (snapshot.data == null)
              const LinearProgressIndicator()
            else if (list.isEmpty)
              Text(
                'No upcoming appointments. Bookings from the app appear here.',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              )
            else
              for (final a in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ApptRow(
                    appt: a,
                    now: now,
                    busy: _busy.contains(a.id),
                    onCancel: () => _cancel(a),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _ApptRow extends StatelessWidget {
  const _ApptRow({required this.appt, required this.now, required this.busy, required this.onCancel});

  final Appointment appt;
  final DateTime now;
  final bool busy;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final checkedIn = appt.status == AppointmentStatus.checkedIn;
    final parts = fmtTime(appt.time).split(' ');
    return AppCard(
      padding: const EdgeInsets.all(12),
      color: scheme.surface,
      child: Row(
        children: <Widget>[
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  parts.first,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
                Text(
                  parts.last,
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSecondaryContainer),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(appt.name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                Text(
                  '${fmtDay(appt.date, now)}. ${appt.reason}${appt.accountId != null ? '. Booked in app' : ''}'
                  '${checkedIn ? '. Checked in' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (appt.isBooked)
            OutlinedButton(
              onPressed: busy ? null : onCancel,
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
              child: const Text('Cancel'),
            ),
        ],
      ),
    );
  }
}

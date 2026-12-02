import 'package:flutter/material.dart';

import '../../config.dart';
import '../../models/models.dart';
import '../../services/api.dart';
import '../../services/queue_logic.dart';
import '../../widgets/common.dart';

/// The patient's upcoming appointments, with cancel.
class VisitsScreen extends StatefulWidget {
  const VisitsScreen({
    super.key,
    required this.user,
    required this.onFindClinic,
    required this.onCheckIn,
  });

  final AppUser user;
  final VoidCallback onFindClinic;
  final VoidCallback onCheckIn;

  @override
  State<VisitsScreen> createState() => _VisitsScreenState();
}

class _VisitsScreenState extends State<VisitsScreen> {
  late final Stream<List<Appointment>> _stream = Api.watchMyAppointments(widget.user.uid);
  final Set<String> _busy = <String>{};

  Future<void> _cancel(Appointment a) async {
    final ok = await confirmAction(
      context,
      title: 'Cancel this appointment?',
      message: '${a.clinicName}, ${fmtDay(a.date, DateTime.now())} at ${fmtTime(a.time)}.',
      confirmLabel: 'Cancel appointment',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy.add(a.id));
    try {
      await Api.cancelAppointment(a, byClinic: false);
      if (mounted) showSnack(context, 'Appointment cancelled.');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy.remove(a.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My visits')),
      body: SafeArea(
        child: StreamBuilder<List<Appointment>>(
          stream: _stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const ErrorView(
                icon: Icons.cloud_off,
                message: 'Could not load your appointments. Check your connection and try again.',
              );
            }
            final all = snapshot.data;
            if (all == null) return const Center(child: CircularProgressIndicator());
            final now = DateTime.now();
            final cutoff = now.subtract(const Duration(minutes: 30));
            final list = all
                .where((a) => a.startsAt.isAfter(cutoff))
                .where((a) => a.status != AppointmentStatus.cancelled || a.cancelledBy == 'clinic')
                .toList()
              ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
            if (list.isEmpty) {
              return ErrorView(
                icon: Icons.event_outlined,
                title: 'No appointments yet',
                message: 'Find a clinic near you and book a time that suits you.',
                actions: <Widget>[
                  FilledButton(onPressed: widget.onFindClinic, child: const Text('Find a clinic')),
                ],
              );
            }
            return PageBody(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) => _VisitCard(
                  appt: list[i],
                  now: now,
                  busy: _busy.contains(list[i].id),
                  onCancel: () => _cancel(list[i]),
                  onCheckIn: widget.onCheckIn,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _VisitCard extends StatelessWidget {
  const _VisitCard({
    required this.appt,
    required this.now,
    required this.busy,
    required this.onCancel,
    required this.onCheckIn,
  });

  final Appointment appt;
  final DateTime now;
  final bool busy;
  final VoidCallback onCancel;
  final VoidCallback onCheckIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final String label;
    final bool warn;
    switch (appt.status) {
      case AppointmentStatus.checkedIn:
        label = 'Checked in';
        warn = false;
      case AppointmentStatus.cancelled:
        label = 'Cancelled by the clinic';
        warn = true;
      default:
        label = 'Booked';
        warn = false;
    }
    final canCheckIn = appt.isBooked && appt.clinicId == kQueueClinicId && appt.date == ymd(now);
    return AppCard(
      color: scheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(
                  '${fmtDay(appt.date, now)}, ${fmtTime(appt.time)}',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: warn ? scheme.errorContainer : scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: warn ? scheme.onErrorContainer : scheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(appt.clinicName, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('Reason: ${appt.reason}', style: TextStyle(color: scheme.onSurfaceVariant)),
          if (appt.isBooked) ...<Widget>[
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                if (canCheckIn) FilledButton(onPressed: onCheckIn, child: const Text('Check in')),
                OutlinedButton(
                  onPressed: busy ? null : onCancel,
                  child: Text(busy ? 'Cancelling…' : 'Cancel appointment'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

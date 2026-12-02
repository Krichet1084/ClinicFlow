import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/api.dart';
import '../../utils/format.dart';
import '../../widgets/common.dart';
import 'clinic_qr_screen.dart';
import 'entry_card.dart';
import 'staff_appointments.dart';
import 'staff_dialogs.dart';
import 'staff_setup_screen.dart';

/// Subsystem 3 – Staff management dashboard: live queue, call next patient,
/// patient status and flow at a glance. Works on web and mobile.
class StaffDashboardScreen extends StatefulWidget {
  const StaffDashboardScreen({super.key, required this.user, required this.clinicId});

  final AppUser user;
  final String clinicId;

  @override
  State<StaffDashboardScreen> createState() => _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends State<StaffDashboardScreen> {
  late final Stream<Clinic?> _clinicStream;
  late final Stream<List<QueueEntry>> _queueStream;
  final Set<String> _busyIds = <String>{};
  bool _callingNext = false;
  Timer? _ticker;
  DateTime _now = DateTime.now();

  // Queue engine: this dashboard keeps every patient's place in line and
  // wait estimate up to date (there is no server doing it).
  StreamSubscription<Clinic?>? _engineClinic;
  StreamSubscription<List<QueueEntry>>? _engineQueue;
  Clinic? _latestClinic;
  List<QueueEntry> _latestQueue = const <QueueEntry>[];
  bool _syncing = false;
  bool _syncAgain = false;

  @override
  void initState() {
    super.initState();
    _clinicStream = Api.watchClinic(widget.clinicId);
    _queueStream = Api.watchActiveQueue(widget.clinicId);
    _engineClinic = Api.watchClinic(widget.clinicId).listen(
      (c) {
        _latestClinic = c;
        _sync();
      },
      onError: (Object _) {},
    );
    _engineQueue = Api.watchActiveQueue(widget.clinicId).listen(
      (q) {
        _latestQueue = q;
        _sync();
      },
      onError: (Object _) {},
    );
    // Keeps "waiting 12 min" labels fresh.
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _engineClinic?.cancel();
    _engineQueue?.cancel();
    super.dispose();
  }

  Future<void> _sync() async {
    if (_latestClinic == null) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        final clinic = _latestClinic;
        if (clinic == null) break;
        await Api.syncQueue(widget.clinicId, clinic, _latestQueue);
      } while (_syncAgain && mounted);
    } catch (_) {
      // Positions catch up on the next queue change.
    } finally {
      _syncing = false;
    }
  }

  List<QueueEntry> _waitingSorted() => _latestQueue
      .where((e) => e.status == QueueStatus.waiting)
      .toList()
    ..sort(QueueEntry.compareQueueOrder);

  // ------------------------------------------------------------------ actions

  Future<void> _callNext() async {
    setState(() => _callingNext = true);
    try {
      final called = await Api.callNext(widget.clinicId, _waitingSorted());
      if (!mounted) return;
      showSnack(
        context,
        called == null ? 'No one is waiting.' : 'Called ${called.ticket} · ${called.patientName}',
      );
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _callingNext = false);
    }
  }

  Future<void> _runAction(QueueEntry entry, String action) async {
    if (action == EntryAction.noShow || action == EntryAction.remove) {
      final noShow = action == EntryAction.noShow;
      final ok = await confirmAction(
        context,
        title: noShow
            ? 'Mark ${entry.patientName} as a no-show?'
            : 'Remove ${entry.patientName} from the queue?',
        message: noShow
            ? 'They will be removed from the queue and told their check-in was missed.'
            : 'They will be removed from the queue.',
        confirmLabel: noShow ? 'Mark no-show' : 'Remove',
        destructive: true,
      );
      if (!ok || !mounted) return;
    }

    setState(() => _busyIds.add(entry.id));
    try {
      await Api.updateEntry(clinicId: widget.clinicId, entryId: entry.id, action: action);
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busyIds.remove(entry.id));
    }
  }

  Future<void> _addWalkIn() async {
    final request = await showDialog<WalkInRequest>(
      context: context,
      builder: (_) => const WalkInDialog(),
    );
    if (request == null || !mounted) return;
    try {
      final ticket = await Api.addWalkIn(
        widget.clinicId,
        name: request.name,
        reason: request.reason,
      );
      if (mounted) showSnack(context, 'Added $ticket · ${request.name}');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  Future<void> _openSettings(Clinic clinic) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ClinicSettingsDialog(clinic: clinic),
    );
    if (saved == true && mounted) showSnack(context, 'Settings saved.');
  }

  void _openQr(Clinic? clinic) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ClinicQrScreen(
        clinicId: widget.clinicId,
        clinicName: clinic?.name ?? 'Clinic',
      ),
    ));
  }

  Future<void> _openCheckIn() async {
    try {
      await Api.updateClinicSettings(widget.clinicId, isOpen: true);
      if (mounted) showSnack(context, 'Check-in is open.');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  // --------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Clinic?>(
      stream: _clinicStream,
      builder: (context, clinicSnap) {
        final clinic = clinicSnap.data;
        if (clinicSnap.hasError) {
          return MessageScreen(
            user: widget.user,
            icon: Icons.cloud_off,
            title: 'Could not load the clinic',
            message: 'Check your connection, and that this account has staff access '
                '(role "staff" and a clinicId in its profile).',
          );
        }
        if (clinicSnap.connectionState == ConnectionState.active && clinic == null) {
          return StaffSetupScreen(user: widget.user, clinicId: widget.clinicId);
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(clinic?.name ?? 'Clinic dashboard'),
            actions: <Widget>[
              IconButton(
                tooltip: 'Check-in QR code',
                icon: const Icon(Icons.qr_code_2),
                onPressed: () => _openQr(clinic),
              ),
              IconButton(
                tooltip: 'Clinic settings',
                icon: const Icon(Icons.tune),
                onPressed: clinic == null ? null : () => _openSettings(clinic),
              ),
              AccountMenuButton(user: widget.user),
              const SizedBox(width: 8),
            ],
          ),
          body: StreamBuilder<List<QueueEntry>>(
            stream: _queueStream,
            builder: (context, queueSnap) {
              if (queueSnap.hasError) {
                return const ErrorView(
                  icon: Icons.cloud_off,
                  message: 'Could not load the queue. Check your connection and that '
                      'this account is staff for this clinic.',
                );
              }
              final entries = queueSnap.data;
              if (entries == null) return const Center(child: CircularProgressIndicator());
              return _buildBody(context, clinic, entries);
            },
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, Clinic? clinic, List<QueueEntry> entries) {
    final waiting = entries.where((e) => e.status == QueueStatus.waiting).toList()
      ..sort(QueueEntry.compareQueueOrder);
    final serving = entries.where((e) => e.status != QueueStatus.waiting).toList()
      ..sort(_compareServing);

    final avg = clinic?.avgConsultMinutes ?? 12.0;
    final doctors = clinic?.doctorsOnDuty ?? 1;
    final newArrivalWait = (waiting.length * avg / doctors).ceil();

    final header = _buildHeader(
      context,
      clinic: clinic,
      waitingCount: waiting.length,
      servingCount: serving.length,
      avg: avg,
      newArrivalWait: newArrivalWait,
    );
    final waitingCards = _cards(waiting, numbered: true);
    final servingCards = _cards(serving, numbered: false);
    const waitingEmpty = 'No one is waiting. Patients appear here as soon as they check in.';
    const servingEmpty = 'No one has been called yet. Use "Call next patient".';

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 900) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: <Widget>[
              header,
              const SizedBox(height: 24),
              _SectionTitle(title: 'Now serving', count: serving.length),
              if (serving.isEmpty) const _EmptyNote(servingEmpty) else ...servingCards,
              const SizedBox(height: 24),
              _SectionTitle(title: 'Waiting', count: waiting.length),
              if (waiting.isEmpty) const _EmptyNote(waitingEmpty) else ...waitingCards,
              const SizedBox(height: 24),
              StaffAppointments(clinicId: widget.clinicId),
            ],
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              header,
              const SizedBox(height: 24),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      flex: 3,
                      child: _column('Waiting', waiting.length, waitingCards, waitingEmpty),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 2,
                      child: _servingColumn(serving.length, servingCards, servingEmpty),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  int _compareServing(QueueEntry a, QueueEntry b) {
    final ta = a.calledAt ?? a.startedAt ?? a.checkedInAt;
    final tb = b.calledAt ?? b.startedAt ?? b.checkedInAt;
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

  Widget _servingColumn(int count, List<Widget> cards, String emptyText) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SectionTitle(title: 'Now serving', count: count),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: <Widget>[
              if (cards.isEmpty) _EmptyNote(emptyText) else ...cards,
              const SizedBox(height: 24),
              StaffAppointments(clinicId: widget.clinicId),
            ],
          ),
        ),
      ],
    );
  }

  Widget _column(String title, int count, List<Widget> cards, String emptyText) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SectionTitle(title: title, count: count),
        Expanded(
          child: cards.isEmpty
              ? Align(alignment: Alignment.topLeft, child: _EmptyNote(emptyText))
              : ListView(padding: const EdgeInsets.only(bottom: 32), children: cards),
        ),
      ],
    );
  }

  List<Widget> _cards(List<QueueEntry> list, {required bool numbered}) {
    return <Widget>[
      for (var i = 0; i < list.length; i++)
        Padding(
          key: ValueKey<String>(list[i].id),
          padding: const EdgeInsets.only(bottom: 10),
          child: EntryCard(
            entry: list[i],
            now: _now,
            busy: _busyIds.contains(list[i].id),
            lineNumber: numbered ? i + 1 : null,
            onAction: (action) => _runAction(list[i], action),
          ),
        ),
    ];
  }

  Widget _buildHeader(
    BuildContext context, {
    required Clinic? clinic,
    required int waitingCount,
    required int servingCount,
    required double avg,
    required int newArrivalWait,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (clinic != null && !clinic.isOpen) ...<Widget>[
          AppCard(
            color: scheme.errorContainer,
            borderColor: scheme.errorContainer,
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: <Widget>[
                Icon(Icons.door_front_door_outlined, color: scheme.onErrorContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Check-in is closed — patients can\'t join the queue from the app.',
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
                TextButton(onPressed: _openCheckIn, child: const Text('Open')),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            _StatTile(icon: Icons.groups_outlined, label: 'Waiting', value: '$waitingCount'),
            _StatTile(
              icon: Icons.medical_services_outlined,
              label: 'Called / with doctor',
              value: '$servingCount',
            ),
            _StatTile(icon: Icons.timer_outlined, label: 'Average visit', value: formatMinutes(avg)),
            _StatTile(
              icon: Icons.hourglass_bottom,
              label: 'Wait for a new arrival',
              value: newArrivalWait <= 0 ? 'None' : '~$newArrivalWait min',
            ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            FilledButton.icon(
              onPressed: (waitingCount == 0 || _callingNext) ? null : _callNext,
              icon: _callingNext
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.campaign_outlined),
              label: const Text('Call next patient'),
            ),
            OutlinedButton.icon(
              onPressed: _addWalkIn,
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Add walk-in'),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      width: 168,
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, size: 20, color: scheme.primary),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        '$title ($count)',
        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

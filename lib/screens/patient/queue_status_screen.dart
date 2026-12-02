import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../services/api.dart';
import '../../utils/format.dart';
import '../../widgets/common.dart';
import 'turn_alert_screen.dart';

/// Subsystem 2 – Live queue tracking: place in line, estimated wait,
/// real-time updates and alerts when the patient is nearly next or called.
class QueueStatusScreen extends StatefulWidget {
  const QueueStatusScreen({
    super.key,
    required this.user,
    required this.clinicId,
    required this.entryId,
  });

  final AppUser user;
  final String clinicId;
  final String entryId;

  @override
  State<QueueStatusScreen> createState() => _QueueStatusScreenState();
}

class _QueueStatusScreenState extends State<QueueStatusScreen> {
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _entrySub;
  StreamSubscription<Clinic?>? _clinicSub;

  QueueEntry? _entry;
  Clinic? _clinic;
  bool _loaded = false;
  bool _loadFailed = false;
  bool _offline = false;
  bool _busy = false;
  bool _finishing = false;

  // Alert bookkeeping
  bool _firstEvaluation = true;
  bool _nearlyNextShown = false;
  bool _calledAlertShown = false;
  bool _calledAlertPending = false;
  Route<bool>? _alertRoute;

  @override
  void initState() {
    super.initState();
    _entrySub = Api.entryDoc(widget.clinicId, widget.entryId)
        .snapshots(includeMetadataChanges: true)
        .listen(_onEntry, onError: _onEntryError);
    _clinicSub = Api.watchClinic(widget.clinicId).listen(
      _onClinic,
      onError: (Object _) {},
    );
  }

  @override
  void dispose() {
    _entrySub?.cancel();
    _clinicSub?.cancel();
    // If the visit ended while an alert was open, close it after this frame.
    final route = _alertRoute;
    _alertRoute = null;
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route);
      });
    }
    super.dispose();
  }

  // ------------------------------------------------------------------ streams

  void _onEntry(DocumentSnapshot<Map<String, dynamic>> snap) {
    if (!mounted) return;
    setState(() {
      _loaded = true;
      _loadFailed = false;
      _offline = snap.metadata.isFromCache;
      _entry = snap.exists ? QueueEntry.fromSnapshot(snap) : null;
    });
    _evaluateAlerts();

    // The visit ended (seen, missed or removed): clear the check-in so the
    // app returns to the check-in screen with a short summary.
    final entry = _entry;
    if (entry != null && !entry.isActive && !_finishing && !snap.metadata.hasPendingWrites) {
      _finishing = true;
      Api.finishVisit(widget.user.uid, entry, widget.clinicId).catchError((Object _) {
        _finishing = false;
      });
    }
  }

  void _onEntryError(Object error) {
    if (!mounted) return;
    setState(() {
      _loaded = true;
      _loadFailed = true;
    });
  }

  void _onClinic(Clinic? clinic) {
    if (!mounted) return;
    setState(() => _clinic = clinic);
    _evaluateAlerts();
  }

  // ------------------------------------------------------------------- alerts

  void _evaluateAlerts() {
    final entry = _entry;
    if (entry == null) return;
    final firstLook = _firstEvaluation;
    _firstEvaluation = false;
    final status = entry.status;

    // "It's your turn" – once each time the patient is called.
    if (status == QueueStatus.called) {
      if (!_calledAlertShown) {
        _calledAlertShown = true;
        // Re-opening the app after already answering: don't nag.
        if (!(firstLook && entry.isAcknowledged)) _showAlert(called: true);
      }
    } else {
      _calledAlertShown = false;
      _calledAlertPending = false;
    }

    // "Almost your turn" – once, when the patient reaches the alert threshold.
    final position = entry.position;
    final threshold = _clinic?.alertThreshold;
    if (status == QueueStatus.waiting &&
        !_nearlyNextShown &&
        position != null &&
        threshold != null &&
        position >= 1 &&
        position <= threshold) {
      _nearlyNextShown = true;
      if (!entry.isAcknowledged) _showAlert(called: false);
    }

    // The patient is being seen or the visit ended: alerts no longer apply.
    if (status != QueueStatus.waiting && status != QueueStatus.called) {
      _closeAlert();
    }
  }

  Future<void> _showAlert({required bool called}) async {
    if (!mounted) return;
    if (_alertRoute != null) {
      // One alert at a time; show "your turn" right after the current one.
      if (called) _calledAlertPending = true;
      return;
    }
    HapticFeedback.heavyImpact();
    final route = MaterialPageRoute<bool>(
      fullscreenDialog: true,
      builder: (_) => TurnAlertScreen(
        called: called,
        clinicName: _clinic?.name ?? 'the clinic',
        position: _entry?.position,
      ),
    );
    _alertRoute = route;
    final onTheWay = await Navigator.of(context).push<bool>(route);
    if (identical(_alertRoute, route)) _alertRoute = null;
    if (!mounted) return;

    if (onTheWay == true) await _acknowledge();
    if (!mounted) return;

    if (_calledAlertPending) {
      _calledAlertPending = false;
      if (_entry?.status == QueueStatus.called) _showAlert(called: true);
    }
  }

  void _closeAlert() {
    final route = _alertRoute;
    if (route == null) return;
    _alertRoute = null;
    _calledAlertPending = false;
    if (route.isActive) route.navigator?.removeRoute(route);
  }

  // ------------------------------------------------------------------ actions

  Future<void> _acknowledge() async {
    try {
      await Api.acknowledge(widget.clinicId, widget.entryId);
      if (mounted) showSnack(context, 'Thanks — the clinic knows you\'re on your way.');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  Future<void> _leave({bool askFirst = true}) async {
    if (askFirst) {
      final ok = await confirmAction(
        context,
        title: 'Leave the queue?',
        message: 'You\'ll lose your place and need to check in again.',
        confirmLabel: 'Leave queue',
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await Api.leaveQueue(widget.user.uid, widget.clinicId, widget.entryId);
      // The profile stream returns the patient to the check-in screen.
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearCheckIn() async {
    setState(() => _busy = true);
    try {
      await Api.clearActiveQueue(widget.user.uid);
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // --------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_clinic?.name ?? 'Your visit'),
        actions: <Widget>[AccountMenuButton(user: widget.user), const SizedBox(width: 8)],
      ),
      body: SafeArea(child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());

    final entry = _entry;
    if (entry == null) {
      if (_loadFailed) {
        return ErrorView(
          icon: Icons.cloud_off,
          message: 'We couldn\'t load your place in line. Check your connection, '
              'or go back to check in again.',
          actions: <Widget>[
            FilledButton(
              onPressed: _busy ? null : _clearCheckIn,
              child: const Text('Back to check-in'),
            ),
          ],
        );
      }
      return ErrorView(
        icon: Icons.event_busy,
        message: 'This check-in is no longer active.',
        actions: <Widget>[
          FilledButton(
            onPressed: _busy ? null : _clearCheckIn,
            child: const Text('Back to check-in'),
          ),
        ],
      );
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final threshold = _clinic?.alertThreshold ?? 2;
    final isWaiting = entry.status == QueueStatus.waiting;
    final isCalled = entry.status == QueueStatus.called;
    final position = entry.position;
    final nearlyNext =
        isWaiting && position != null && position >= 1 && position <= threshold;
    final askToAcknowledge = isCalled || nearlyNext;
    final avg = _clinic?.avgConsultMinutes;
    final reason = entry.reason;

    return PageBody(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Ticket ${entry.ticket}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSecondaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  QueueStatus.label(entry.status),
                  style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _StatusHero(entry: entry),
          if (isWaiting) ...<Widget>[
            const SizedBox(height: 12),
            _WaitCard(estimate: entry.estimatedWaitMin, avgMinutes: avg),
          ],
          const SizedBox(height: 12),
          _LiveStatus(offline: _offline, lastChange: entry.updatedAt ?? entry.checkedInAt),
          if (isWaiting) ...<Widget>[
            const SizedBox(height: 12),
            AppCard(
              child: Row(
                children: <Widget>[
                  Icon(Icons.directions_walk, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'You don\'t need to stay in the waiting room. We\'ll alert you '
                      'when you reach number $threshold in line so you have time to come back.',
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (reason != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              'Reason for visit: $reason',
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          if (askToAcknowledge && !entry.isAcknowledged) ...<Widget>[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _acknowledge,
              icon: const Icon(Icons.directions_run),
              label: const Text('I\'m on my way'),
            ),
          ],
          if (askToAcknowledge && entry.isAcknowledged) ...<Widget>[
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Icon(Icons.check_circle, color: scheme.primary),
                const SizedBox(width: 8),
                const Expanded(child: Text('The clinic knows you\'re on your way.')),
              ],
            ),
          ],
          if (isWaiting || isCalled) ...<Widget>[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _busy ? null : () => _leave(),
              child: Text(_busy ? 'Leaving…' : 'Leave queue'),
            ),
          ],
        ],
      ),
    );
  }
}

/// The big card at the top: place in line, "your turn", etc.
class _StatusHero extends StatelessWidget {
  const _StatusHero({required this.entry});

  final QueueEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    switch (entry.status) {
      case QueueStatus.waiting:
        final position = entry.position;
        final aheadText = peopleAheadLabel(entry.peopleAhead);
        final fg = scheme.onPrimaryContainer;
        return AppCard(
          color: scheme.primaryContainer,
          borderColor: scheme.primaryContainer,
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
          child: Semantics(
            liveRegion: true,
            label: position == null
                ? 'Working out your place in line'
                : 'You are number $position in line. $aheadText',
            child: ExcludeSemantics(
              child: Column(
                children: <Widget>[
                  Text('Your place in line', style: theme.textTheme.titleMedium?.copyWith(color: fg)),
                  const SizedBox(height: 4),
                  Text(
                    position == null ? '…' : '$position',
                    style: theme.textTheme.displayLarge?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(aheadText, style: theme.textTheme.titleMedium?.copyWith(color: fg)),
                ],
              ),
            ),
          ),
        );
      case QueueStatus.called:
        return _hero(
          context,
          icon: Icons.campaign,
          title: 'It\'s your turn',
          message: 'Please go to the front desk now.',
          background: scheme.primary,
          foreground: scheme.onPrimary,
        );
      case QueueStatus.inConsultation:
        return _hero(
          context,
          icon: Icons.medical_services_outlined,
          title: 'You\'re with the care team',
          message: 'We hope your visit goes well.',
          background: scheme.secondaryContainer,
          foreground: scheme.onSecondaryContainer,
        );
      default:
        return _hero(
          context,
          icon: Icons.event_available,
          title: 'This visit has ended',
          message: 'Thanks for using Clinic Flow.',
          background: scheme.surfaceContainerHighest,
          foreground: scheme.onSurface,
        );
    }
  }

  Widget _hero(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String message,
    required Color background,
    required Color foreground,
  }) {
    final theme = Theme.of(context);
    return AppCard(
      color: background,
      borderColor: background,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      child: Semantics(
        liveRegion: true,
        child: Column(
          children: <Widget>[
            Icon(icon, size: 48, color: foreground),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(color: foreground),
            ),
          ],
        ),
      ),
    );
  }
}

class _WaitCard extends StatelessWidget {
  const _WaitCard({required this.estimate, required this.avgMinutes});

  final int? estimate;
  final double? avgMinutes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final avg = avgMinutes;
    return AppCard(
      child: Row(
        children: <Widget>[
          Icon(Icons.schedule, color: scheme.primary, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Estimated wait',
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
                Text(
                  waitRangeLabel(estimate),
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (avg != null)
                  Text(
                    'Based on recent visits averaging ${formatMinutes(avg)} each.',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Green "live" dot, or a warning when the phone is offline.
class _LiveStatus extends StatefulWidget {
  const _LiveStatus({required this.offline, required this.lastChange});

  final bool offline;
  final DateTime? lastChange;

  @override
  State<_LiveStatus> createState() => _LiveStatusState();
}

class _LiveStatusState extends State<_LiveStatus> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final offline = widget.offline;
    final lastChange = widget.lastChange;
    final String text;
    if (offline) {
      text = 'Offline — showing your last known place. It updates when you reconnect.';
    } else if (lastChange != null) {
      text = 'Live updates on · last change ${agoLabel(lastChange, DateTime.now())}';
    } else {
      text = 'Live updates on';
    }
    return Row(
      children: <Widget>[
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: offline ? scheme.error : const Color(0xFF16A34A),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

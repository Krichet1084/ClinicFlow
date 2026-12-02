import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/queue_logic.dart';
import '../../utils/format.dart';
import '../../widgets/common.dart';

class _Action {
  const _Action(this.action, this.label);

  final String action;
  final String label;
}

/// One patient in the staff dashboard, with the next sensible action.
class EntryCard extends StatelessWidget {
  const EntryCard({
    super.key,
    required this.entry,
    required this.now,
    required this.busy,
    required this.onAction,
    this.lineNumber,
  });

  final QueueEntry entry;
  final DateTime now;
  final bool busy;
  final ValueChanged<String> onAction;

  /// Place in line, shown for waiting patients.
  final int? lineNumber;

  _Action? get _primaryAction {
    switch (entry.status) {
      case QueueStatus.waiting:
        return const _Action(EntryAction.call, 'Call');
      case QueueStatus.called:
        return const _Action(EntryAction.start, 'Start');
      case QueueStatus.inConsultation:
        return const _Action(EntryAction.complete, 'Complete');
      default:
        return null;
    }
  }

  List<_Action> get _menuActions {
    switch (entry.status) {
      case QueueStatus.waiting:
        return <_Action>[
          entry.priority
              ? const _Action(EntryAction.unprioritize, 'Remove priority')
              : const _Action(EntryAction.prioritize, 'Mark as priority'),
          const _Action(EntryAction.start, 'Start visit now'),
          const _Action(EntryAction.noShow, 'Mark as no-show'),
          const _Action(EntryAction.remove, 'Remove from queue'),
        ];
      case QueueStatus.called:
        return const <_Action>[
          _Action(EntryAction.requeue, 'Return to queue'),
          _Action(EntryAction.noShow, 'Mark as no-show'),
          _Action(EntryAction.remove, 'Remove from queue'),
        ];
      default:
        return const <_Action>[];
    }
  }

  String get _timeLabel {
    switch (entry.status) {
      case QueueStatus.waiting:
        return 'Waiting ${durationLabel(entry.checkedInAt, now)}';
      case QueueStatus.called:
        return 'Called ${durationLabel(entry.calledAt, now)} ago';
      case QueueStatus.inConsultation:
        return 'In visit ${durationLabel(entry.startedAt ?? entry.calledAt, now)}';
      default:
        return QueueStatus.label(entry.status);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final primary = _primaryAction;
    final menu = _menuActions;
    final reason = entry.reason;
    final number = lineNumber;

    final details = <Widget>[
      if (number != null) _Pill(text: '#$number in line'),
      _Pill(text: _timeLabel),
      if (reason != null) _Pill(text: reason),
      if (entry.isWalkIn) const _Pill(text: 'Front desk', icon: Icons.storefront_outlined),
      if (entry.appt != null) _Pill(text: '${fmtTime(entry.appt!)} appointment', highlight: true),
      if (entry.isAcknowledged &&
          (entry.status == QueueStatus.called || entry.status == QueueStatus.waiting))
        const _Pill(text: 'On the way', icon: Icons.check_circle, highlight: true),
    ];

    Color? border;
    if (entry.priority) {
      border = scheme.error;
    } else if (entry.status == QueueStatus.called) {
      border = scheme.primary;
    }

    return AppCard(
      padding: const EdgeInsets.all(12),
      borderColor: border,
      borderWidth: border == null ? 1.0 : 2.0,
      child: Row(
        children: <Widget>[
          _TicketBadge(ticket: entry.ticket, status: entry.status),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        entry.patientName,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (entry.priority) ...<Widget>[
                      const SizedBox(width: 6),
                      Tooltip(
                        message: 'Priority',
                        child: Icon(Icons.priority_high, size: 18, color: scheme.error),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: details),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (busy)
            const SizedBox(
              width: 40,
              height: 40,
              child: Padding(
                padding: EdgeInsets.all(10),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (primary != null)
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: () => onAction(primary.action),
              child: Text(primary.label),
            ),
          if (menu.isNotEmpty)
            PopupMenuButton<String>(
              tooltip: 'More actions',
              enabled: !busy,
              onSelected: onAction,
              itemBuilder: (context) => <PopupMenuEntry<String>>[
                for (final item in menu)
                  PopupMenuItem<String>(value: item.action, child: Text(item.label)),
              ],
            ),
        ],
      ),
    );
  }
}

class _TicketBadge extends StatelessWidget {
  const _TicketBadge({required this.ticket, required this.status});

  final String ticket;
  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final Color background;
    final Color foreground;
    switch (status) {
      case QueueStatus.called:
        background = scheme.primary;
        foreground = scheme.onPrimary;
      case QueueStatus.inConsultation:
        background = scheme.secondaryContainer;
        foreground = scheme.onSecondaryContainer;
      default:
        background = scheme.surfaceContainerHighest;
        foreground = scheme.onSurface;
    }
    return Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        ticket,
        style: theme.textTheme.titleMedium?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, this.icon, this.highlight = false});

  final String text;
  final IconData? icon;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = highlight ? scheme.primaryContainer : scheme.surfaceContainerHighest;
    final foreground = highlight ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    final iconData = icon;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (iconData != null) ...<Widget>[
            Icon(iconData, size: 14, color: foreground),
            const SizedBox(width: 4),
          ],
          Text(text, style: theme.textTheme.labelMedium?.copyWith(color: foreground)),
        ],
      ),
    );
  }
}

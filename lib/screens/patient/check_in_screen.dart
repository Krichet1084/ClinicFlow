import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/api.dart';
import '../../utils/check_in_code.dart';
import '../../widgets/common.dart';
import '../../widgets/reason_picker.dart';
import 'scan_screen.dart';

/// Subsystem 1 – Check-in: scan the clinic QR code (or type the code),
/// optionally pick a reason, and join the virtual waiting room.
class CheckInScreen extends StatefulWidget {
  const CheckInScreen({super.key, required this.user, this.onFindClinic});

  final AppUser user;
  final VoidCallback? onFindClinic;

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  bool _busy = false;

  Future<void> _scan() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const ScanScreen()),
    );
    if (!mounted || code == null) return;
    await _checkIn(code);
  }

  Future<void> _enterCode() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const EnterCodeDialog(),
    );
    if (!mounted || code == null) return;
    await _checkIn(code);
  }

  Future<void> _checkIn(String code) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const ReasonSheet(),
    );
    if (!mounted || reason == null) return; // sheet dismissed

    setState(() => _busy = true);
    try {
      await Api.checkIn(user: widget.user, code: code, reason: reason.isEmpty ? null : reason);
      // The profile stream switches to the live queue screen by itself.
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final outcome = _outcomeCard(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Clinic Flow'),
        actions: <Widget>[AccountMenuButton(user: widget.user), const SizedBox(width: 8)],
      ),
      body: SafeArea(
        child: PageBody(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: <Widget>[
              Text(
                'Hi, ${widget.user.firstName}',
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Check in when you arrive, then wait wherever you like.',
                style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
              ),
              if (outcome != null) ...<Widget>[const SizedBox(height: 16), outcome],
              const SizedBox(height: 24),
              AppCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Icon(Icons.qr_code_scanner, size: 48, color: scheme.primary),
                    const SizedBox(height: 12),
                    Text(
                      'Arrived at the clinic?',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Scan the QR code at the front desk to join the virtual waiting room.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _busy ? null : _scan,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Scan clinic QR code'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy ? null : _enterCode,
                      child: const Text('Enter check-in code instead'),
                    ),
                    if (_busy) ...<Widget>[
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      const Text('Checking you in…', textAlign: TextAlign.center),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 28),
              Text('How it works', style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              const _Step(number: 1, text: 'Scan the clinic\'s QR code when you arrive.'),
              const _Step(number: 2, text: 'See your place in line and estimated wait, live.'),
              const _Step(number: 3, text: 'Wait nearby — we\'ll alert you when it\'s almost your turn.'),
              if (widget.onFindClinic != null) ...<Widget>[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: widget.onFindClinic,
                  icon: const Icon(Icons.place_outlined),
                  label: const Text('Find a clinic or book a visit'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget? _outcomeCard(BuildContext context) {
    final outcome = widget.user.lastOutcome;
    final at = outcome?.at;
    if (outcome == null || at == null) return null;
    if (DateTime.now().difference(at) > const Duration(hours: 3)) return null;

    final ticket = outcome.ticket == null ? '' : ' (ticket ${outcome.ticket})';
    final String message;
    final IconData icon;
    switch (outcome.status) {
      case QueueStatus.done:
        message = 'Your last visit$ticket is complete. Take care!';
        icon = Icons.check_circle_outline;
      case QueueStatus.noShow:
        message = 'You were marked as missed$ticket. If you\'re still at the '
            'clinic, please speak to the front desk.';
        icon = Icons.info_outline;
      case QueueStatus.cancelled:
        message = 'You left the queue$ticket.';
        icon = Icons.info_outline;
      default:
        return null;
    }

    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      color: scheme.secondaryContainer,
      borderColor: scheme.secondaryContainer,
      child: Row(
        children: <Widget>[
          Icon(icon, color: scheme.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(message, style: TextStyle(color: scheme.onSecondaryContainer)),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: <Widget>[
          CircleAvatar(
            radius: 14,
            backgroundColor: scheme.primaryContainer,
            foregroundColor: scheme.onPrimaryContainer,
            child: Text('$number', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

/// Lets patients who can't scan type the code shown at the front desk.
class EnterCodeDialog extends StatefulWidget {
  const EnterCodeDialog({super.key});

  @override
  State<EnterCodeDialog> createState() => _EnterCodeDialogState();
}

class _EnterCodeDialogState extends State<EnterCodeDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final code = CheckInCode.parseManual(_controller.text);
    if (code == null) {
      setState(() => _error = 'Enter the code shown at the front desk.');
      return;
    }
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enter check-in code'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        autocorrect: false,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: 'Check-in code',
          hintText: 'e.g. QUEUE7',
          errorText: _error,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _submit, child: const Text('Continue')),
      ],
    );
  }
}

/// Optional reason for visit; returns '' if skipped, null if dismissed.
class ReasonSheet extends StatefulWidget {
  const ReasonSheet({super.key});

  @override
  State<ReasonSheet> createState() => _ReasonSheetState();
}

class _ReasonSheetState extends State<ReasonSheet> {
  String? _reason;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'What brings you in today?',
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Optional — it helps the care team prepare.',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            ReasonPicker(
              selected: _reason,
              onChanged: (value) => setState(() => _reason = value),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_reason ?? ''),
              child: const Text('Join the queue'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

/// Full-screen alert: "Almost your turn" or "It's your turn".
/// Pops with true when the patient taps "I'm on my way".
class TurnAlertScreen extends StatelessWidget {
  const TurnAlertScreen({
    super.key,
    required this.called,
    required this.clinicName,
    this.position,
  });

  final bool called;
  final String clinicName;
  final int? position;

  String get _title => called ? 'It\'s your turn' : 'Almost your turn';

  String get _message {
    if (called) return 'Please go to the front desk at $clinicName now.';
    final p = position;
    if (p == null || p <= 1) {
      return 'You\'re next in line at $clinicName. Please head back now.';
    }
    return 'You\'re number $p in line at $clinicName. '
        'Please start heading back so you don\'t miss your turn.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = called ? scheme.primary : scheme.surface;
    final foreground = called ? scheme.onPrimary : scheme.onSurface;

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Icon(
                    called ? Icons.campaign : Icons.notifications_active,
                    size: 88,
                    color: called ? foreground : scheme.primary,
                  ),
                  const SizedBox(height: 24),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _message,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(color: foreground),
                  ),
                  const SizedBox(height: 40),
                  FilledButton.icon(
                    style: called
                        ? FilledButton.styleFrom(
                            backgroundColor: scheme.onPrimary,
                            foregroundColor: scheme.primary,
                          )
                        : null,
                    onPressed: () => Navigator.of(context).pop(true),
                    icon: const Icon(Icons.directions_run),
                    label: const Text('I\'m on my way'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: foreground),
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Dismiss'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

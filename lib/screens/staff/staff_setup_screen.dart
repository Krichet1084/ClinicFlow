import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/api.dart';
import '../../widgets/common.dart';

/// Shown to a staff account whose clinic doesn't exist yet. One tap creates
/// the clinic, its check-in code, the Ottawa clinic map and sample bookings.
class StaffSetupScreen extends StatefulWidget {
  const StaffSetupScreen({super.key, required this.user, required this.clinicId});

  final AppUser user;
  final String clinicId;

  @override
  State<StaffSetupScreen> createState() => _StaffSetupScreenState();
}

class _StaffSetupScreenState extends State<StaffSetupScreen> {
  final _code = TextEditingController(text: 'QUEUE7');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _setUp() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.setUpClinic(widget.clinicId, checkInCode: _code.text);
      // The clinic stream picks up the new clinic and shows the dashboard.
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = _error;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set up your clinic'),
        actions: <Widget>[AccountMenuButton(user: widget.user), const SizedBox(width: 8)],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Icon(Icons.storefront_outlined, size: 56, color: theme.colorScheme.primary),
                  const SizedBox(height: 16),
                  Text(
                    'Welcome to ClinicFlow',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'This staff account belongs to clinic "${widget.clinicId}", which isn\'t set up yet. '
                    'Setting it up creates the clinic, its check-in code, the Ottawa clinic map '
                    'and three sample bookings.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Check-in code for the front desk',
                      helperText: '4 to 12 letters or numbers. You can change it later.',
                    ),
                  ),
                  if (error != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(error, style: TextStyle(color: theme.colorScheme.error)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _setUp,
                    child: Text(_busy ? 'Setting up…' : 'Set up clinic'),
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

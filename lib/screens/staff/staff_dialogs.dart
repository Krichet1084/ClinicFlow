import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/api.dart';
import '../../utils/format.dart';
import '../../widgets/reason_picker.dart';

typedef WalkInRequest = ({String name, String? reason});

/// Adds a patient without the app (phone-in, older patient, no smartphone).
class WalkInDialog extends StatefulWidget {
  const WalkInDialog({super.key});

  @override
  State<WalkInDialog> createState() => _WalkInDialogState();
}

class _WalkInDialogState extends State<WalkInDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  String? _reason;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    final WalkInRequest request = (name: _name.text.trim(), reason: _reason);
    Navigator.of(context).pop(request);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add walk-in patient'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextFormField(
                  controller: _name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Patient name'),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return 'Enter the patient\'s name';
                    if (text.length > 80) return 'Name is too long';
                    return null;
                  },
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 16),
                const Text('Reason for visit (optional)'),
                const SizedBox(height: 8),
                ReasonPicker(
                  selected: _reason,
                  onChanged: (value) => setState(() => _reason = value),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _submit, child: const Text('Add to queue')),
      ],
    );
  }
}

/// Doctors on duty, alert threshold, average visit length, open/closed.
class ClinicSettingsDialog extends StatefulWidget {
  const ClinicSettingsDialog({super.key, required this.clinic});

  final Clinic clinic;

  @override
  State<ClinicSettingsDialog> createState() => _ClinicSettingsDialogState();
}

class _ClinicSettingsDialogState extends State<ClinicSettingsDialog> {
  late int _doctors;
  late int _threshold;
  late int _avg;
  late bool _open;
  bool _saving = false;
  String? _error;

  int get _originalAvg => clampInt(widget.clinic.avgConsultMinutes.round(), 1, 120);

  @override
  void initState() {
    super.initState();
    _doctors = clampInt(widget.clinic.doctorsOnDuty, 1, 20);
    _threshold = clampInt(widget.clinic.alertThreshold, 1, 10);
    _avg = _originalAvg;
    _open = widget.clinic.isOpen;
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await Api.updateClinicSettings(
        widget.clinic.id,
        doctorsOnDuty: _doctors,
        alertThreshold: _threshold,
        isOpen: _open,
        // Only send the average if staff changed it, so the automatic
        // rolling average from real visits isn't reset by accident.
        avgConsultMinutes: _avg != _originalAvg ? _avg : null,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return AlertDialog(
      title: const Text('Clinic settings'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Accept check-ins'),
                subtitle: const Text('When off, patients can\'t join the queue from the app.'),
                value: _open,
                onChanged: _saving ? null : (value) => setState(() => _open = value),
              ),
              const Divider(),
              NumberStepper(
                label: 'Doctors on duty',
                helper: 'Wait times are shared between doctors.',
                value: _doctors,
                min: 1,
                max: 20,
                onChanged: (value) => setState(() => _doctors = value),
              ),
              NumberStepper(
                label: 'Alert patients at place',
                helper: 'Patients get an "almost your turn" alert at this place in line.',
                value: _threshold,
                min: 1,
                max: 10,
                onChanged: (value) => setState(() => _threshold = value),
              ),
              NumberStepper(
                label: 'Average visit (min)',
                helper: 'Updates automatically from completed visits.',
                value: _avg,
                min: 1,
                max: 120,
                onChanged: (value) => setState(() => _avg = value),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

class NumberStepper extends StatelessWidget {
  const NumberStepper({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.helper,
  });

  final String label;
  final String? helper;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final helperText = helper;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label, style: theme.textTheme.bodyLarge),
                if (helperText != null)
                  Text(
                    helperText,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Decrease',
            onPressed: value > min ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          SizedBox(
            width: 40,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: 'Increase',
            onPressed: value < max ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}

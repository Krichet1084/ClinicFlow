import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../services/api.dart';
import '../../utils/check_in_code.dart';
import '../../widgets/common.dart';

/// The QR code staff print for the front desk. Patients scan it to check in.
class ClinicQrScreen extends StatefulWidget {
  const ClinicQrScreen({super.key, required this.clinicId, required this.clinicName});

  final String clinicId;
  final String clinicName;

  @override
  State<ClinicQrScreen> createState() => _ClinicQrScreenState();
}

class _ClinicQrScreenState extends State<ClinicQrScreen> {
  late final Stream<String?> _codeStream;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _codeStream = Api.watchCheckInCode(widget.clinicId);
  }

  Future<void> _regenerate({required bool askFirst}) async {
    if (askFirst) {
      final ok = await confirmAction(
        context,
        title: 'Create a new code?',
        message: 'The current QR code and code will stop working. '
            'Print the new one for the front desk.',
        confirmLabel: 'Create new code',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await Api.regenerateCheckInCode(widget.clinicId);
      if (mounted) showSnack(context, 'New check-in code created.');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Check-in QR code')),
      body: SafeArea(
        child: StreamBuilder<String?>(
          stream: _codeStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const ErrorView(message: 'Could not load the check-in code.');
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final code = snapshot.data;
            if (code == null) {
              return ErrorView(
                icon: Icons.qr_code_2,
                title: 'No check-in code yet',
                message: 'Create a code to print at the front desk.',
                actions: <Widget>[
                  FilledButton(
                    onPressed: _busy ? null : () => _regenerate(askFirst: false),
                    child: const Text('Create check-in code'),
                  ),
                ],
              );
            }
            return _buildCode(context, code);
          },
        ),
      ),
    );
  }

  Widget _buildCode(BuildContext context, String code) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: <Widget>[
                Text(
                  widget.clinicName,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'Scan with the Clinic Flow app to join the waiting room',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white, // QR codes need a light background
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: QrImageView(
                    data: CheckInCode.qrPayload(code),
                    version: QrVersions.auto,
                    size: 240,
                    backgroundColor: Colors.white,
                    semanticsLabel: 'Clinic check-in QR code',
                  ),
                ),
                const SizedBox(height: 24),
                Text('Can\'t scan? Enter this code:', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                SelectableText(
                  code,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 6,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Print this page or show it on a screen at reception.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _regenerate(askFirst: true),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Create new code'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/foundation.dart';

import 'firebase_options.dart';

/// App-wide settings. Change them at build time with --dart-define, e.g.
///   flutter run -d chrome --dart-define=USE_EMULATORS=true
class AppConfig {
  AppConfig._();

  static const bool _forceEmulators = bool.fromEnvironment('USE_EMULATORS');

  /// Uses the local Firebase emulators when asked to, or automatically while
  /// lib/firebase_options.dart still holds the placeholder "demo-" project.
  /// After `flutterfire configure` the app talks to your real (free) project.
  static bool get useEmulators =>
      _forceEmulators ||
      DefaultFirebaseOptions.currentPlatform.projectId.startsWith('demo-');

  /// Set this to your computer's LAN IP when testing emulators on a phone,
  /// e.g. --dart-define=EMULATOR_HOST=192.168.1.20
  static const String _emulatorHostOverride =
      String.fromEnvironment('EMULATOR_HOST');

  /// Off by default: patients and staff can both use any browser or phone.
  /// --dart-define=PATIENTS_MOBILE_ONLY=true keeps patients on the mobile app.
  static const bool patientsMobileOnly =
      bool.fromEnvironment('PATIENTS_MOBILE_ONLY');

  static String get emulatorHost {
    if (_emulatorHostOverride.isNotEmpty) return _emulatorHostOverride;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return '10.0.2.2';
    }
    return '127.0.0.1';
  }
}

/// Reasons a patient can pick at check-in or when booking.
const List<String> kVisitReasons = <String>[
  'General visit',
  'Follow-up',
  'Prescription renewal',
  'New symptoms',
  'Other',
];

/// The clinic that runs ClinicFlow's live queue in this project.
const String kQueueClinicId = 'riverside';

// PLACEHOLDER options for the local Firebase emulators.
//
// The "demo-clinicflow" project only exists inside the emulators, so the app
// runs with zero Firebase console setup. When you connect a real Firebase
// project, run `flutterfire configure` – it overwrites this file.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  DefaultFirebaseOptions._();

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return ios;
      default:
        return web;
    }
  }

    static const String _projectId = 'clinicflow-ca145';

    static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyD2-UKYfYJZDQkKp84LcQIcwGnRN5MoN8c',
    appId: '1:687482848274:web:264542074f5c8e26a0c4cb',
    messagingSenderId: '687482848274',
    projectId: _projectId,
    authDomain: 'clinicflow-ca145.firebaseapp.com',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'demo-api-key',
    appId: '1:000000000000:android:0000000000000000000000',
    messagingSenderId: '000000000000',
    projectId: _projectId,
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'demo-api-key',
    appId: '1:000000000000:ios:0000000000000000000000',
    messagingSenderId: '000000000000',
    projectId: _projectId,
    iosBundleId: 'com.example.clinicFlow',
  );
}

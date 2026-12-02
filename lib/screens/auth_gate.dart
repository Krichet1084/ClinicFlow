import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../config.dart';
import '../models/models.dart';
import '../services/api.dart';
import '../services/auth_service.dart';
import '../widgets/common.dart';
import 'patient/patient_home_screen.dart';
import 'sign_in_screen.dart';
import 'staff/staff_dashboard_screen.dart';

/// Signed out -> sign-in screen. Signed in -> route by role (role-based login).
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Stream<User?> _authStream = FirebaseAuth.instance.authStateChanges();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }
        final user = snapshot.data;
        if (user == null) return const SignInScreen();
        return ProfileGate(key: ValueKey<String>(user.uid), firebaseUser: user);
      },
    );
  }
}

class ProfileGate extends StatefulWidget {
  const ProfileGate({super.key, required this.firebaseUser});

  final User firebaseUser;

  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  late final Stream<AppUser?> _profileStream;
  Timer? _graceTimer;
  bool _graceOver = true;

  @override
  void initState() {
    super.initState();
    _profileStream = Api.watchUser(widget.firebaseUser.uid);

    // A brand-new account's profile is written a moment after sign-up.
    // Wait briefly before declaring it missing.
    final created = widget.firebaseUser.metadata.creationTime;
    if (created != null) {
      final age = DateTime.now().difference(created);
      const grace = Duration(seconds: 15);
      if (age < grace) {
        _graceOver = false;
        final remaining = age.isNegative ? grace : grace - age;
        _graceTimer = Timer(remaining, () {
          if (mounted) setState(() => _graceOver = true);
        });
      }
    }
  }

  @override
  void dispose() {
    _graceTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppUser?>(
      stream: _profileStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return MessageScreen(
            icon: Icons.cloud_off,
            title: 'Could not load your account',
            message: 'Check your connection and try again.',
            actions: const <Widget>[_SignOutButton()],
          );
        }
        if (!snapshot.hasData &&
            snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }

        final profile = snapshot.data;
        if (profile == null) {
          if (!_graceOver) {
            return const LoadingScreen(message: 'Setting up your account…');
          }
          return MissingProfileScreen(user: widget.firebaseUser);
        }

        if (profile.isStaff) {
          final clinicId = profile.clinicId;
          if (clinicId == null) {
            return MessageScreen(
              user: profile,
              icon: Icons.domain_disabled,
              title: 'No clinic linked',
              message: 'This staff account isn\'t linked to a clinic yet. '
                  'Ask your clinic administrator to finish setting it up.',
            );
          }
          return StaffDashboardScreen(user: profile, clinicId: clinicId);
        }

        if (profile.isPatient) {
          if (kIsWeb && AppConfig.patientsMobileOnly) {
            return MessageScreen(
              user: profile,
              icon: Icons.phone_iphone,
              title: 'Use the Clinic Flow mobile app',
              message: 'Patient check-in and live queue updates are in the '
                  'Clinic Flow app for iPhone and Android. This website is '
                  'for clinic staff.',
              actions: const <Widget>[_SignOutButton()],
            );
          }
          return PatientHomeScreen(user: profile);
        }

        return MessageScreen(
          user: profile,
          icon: Icons.help_outline,
          title: 'Unknown account type',
          message: 'Please contact the clinic to finish setting up your account.',
        );
      },
    );
  }
}

class _SignOutButton extends StatelessWidget {
  const _SignOutButton();

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: AuthService.signOut,
      icon: const Icon(Icons.logout),
      label: const Text('Sign out'),
    );
  }
}

/// Shown if an account exists in Auth but has no profile document.
class MissingProfileScreen extends StatefulWidget {
  const MissingProfileScreen({super.key, required this.user});

  final User user;

  @override
  State<MissingProfileScreen> createState() => _MissingProfileScreenState();
}

class _MissingProfileScreenState extends State<MissingProfileScreen> {
  bool _busy = false;

  Future<void> _create() async {
    setState(() => _busy = true);
    final email = widget.user.email ?? '';
    final fallbackName = email.contains('@') ? email.split('@').first : 'Patient';
    try {
      await Api.createPatientProfile(
        uid: widget.user.uid,
        name: widget.user.displayName ?? fallbackName,
        email: email,
      );
    } catch (_) {
      if (mounted) {
        showSnack(context, 'Could not create your profile. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MessageScreen(
      icon: Icons.person_outline,
      title: 'Finish setting up',
      message: 'Your account doesn\'t have a profile yet. Clinic staff '
          'accounts are created by the clinic; patients can create one now.',
      actions: <Widget>[
        FilledButton(
          onPressed: _busy ? null : _create,
          child: Text(_busy ? 'Creating…' : 'Create my patient profile'),
        ),
        const _SignOutButton(),
      ],
    );
  }
}

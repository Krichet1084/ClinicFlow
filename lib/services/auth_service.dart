import 'package:firebase_auth/firebase_auth.dart';

import 'api.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthService {
  AuthService._();

  static FirebaseAuth get _auth => FirebaseAuth.instance;

  static Future<void> signIn({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_friendlyMessage(e));
    } catch (_) {
      throw const AuthFailure(
          'Could not sign in. Check your connection and try again.');
    }
  }

  /// Self-registration always creates a patient account.
  static Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    User? user;
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      user = credential.user;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_friendlyMessage(e));
    } catch (_) {
      throw const AuthFailure(
          'Could not create your account. Check your connection and try again.');
    }
    if (user == null) return;

    try {
      await user.updateDisplayName(name.trim());
    } catch (_) {
      // Not important: the name is also stored in the profile below.
    }

    try {
      await Api.createPatientProfile(uid: user.uid, name: name, email: email);
    } catch (_) {
      throw const AuthFailure(
          'Your account was created but your profile could not be saved. '
          'Tap "Create my patient profile" to finish.');
    }
  }

  static Future<void> signOut() => _auth.signOut();

  static String _friendlyMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'That email address doesn\'t look right.';
      case 'user-disabled':
        return 'This account has been disabled. Please contact the clinic.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account already exists for that email. Try signing in.';
      case 'weak-password':
        return 'Choose a password with at least 6 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a minute and try again.';
      case 'network-request-failed':
        return 'No connection. Check your internet and try again.';
      default:
        return e.message ?? 'Something went wrong. Please try again.';
    }
  }
}

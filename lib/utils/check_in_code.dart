/// Check-in codes are printed as a QR code ("clinicflow:checkin:QUEUE7")
/// and as plain text ("QUEUE7") for patients who can't scan.
class CheckInCode {
  CheckInCode._();

  static const String prefix = 'clinicflow:checkin:';
  static final RegExp _valid = RegExp(r'^[A-Z0-9]{4,12}$');

  static String? _normalize(String raw) {
    final cleaned = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return _valid.hasMatch(cleaned) ? cleaned : null;
  }

  /// Only accepts Clinic Flow QR codes, so a random QR (a website, a menu)
  /// is rejected instead of being sent to the server.
  static String? parseScan(String? raw) {
    if (raw == null) return null;
    final text = raw.trim();
    if (!text.toLowerCase().startsWith(prefix)) return null;
    return _normalize(text.substring(prefix.length));
  }

  /// Accepts a typed code ("queue7", "QUE-UE7") or a pasted QR payload.
  static String? parseManual(String raw) {
    final text = raw.trim();
    if (text.toLowerCase().startsWith(prefix)) {
      return _normalize(text.substring(prefix.length));
    }
    return _normalize(text);
  }

  static String qrPayload(String code) => '$prefix$code';
}

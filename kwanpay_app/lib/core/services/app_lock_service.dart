import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fingerprint or face unlock for KwanPay, with the phone's own PIN or
/// pattern as the fallback. It locks an existing session; it never stores
/// the password, so signing out always needs the password again.
class AppLockService {
  static const _enabledKey = 'app_lock_enabled';
  final _auth = LocalAuthentication();

  /// True when this phone has a fingerprint or face enrolled.
  Future<bool> isAvailable() async {
    try {
      return await _auth.isDeviceSupported() && await _auth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_enabledKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Shows the system prompt. False if cancelled or not recognised.
  Future<bool> confirm(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  /// Turns the lock on only after the person proves it works for them.
  Future<bool> enable() async {
    if (!await confirm('Confirm it\'s you to turn on unlock')) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, true);
    return true;
  }

  Future<void> disable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_enabledKey);
  }
}

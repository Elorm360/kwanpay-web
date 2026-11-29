import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Keeps the Supabase sign-in session in the phone's secure storage
/// (Android Keystore, iOS Keychain) instead of plain app preferences, so a
/// copied app folder or backup doesn't carry a working session.
///
/// A session saved by an older build in preferences is moved across once,
/// so updating the app doesn't sign anyone out.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage({required this.persistSessionKey});

  final String persistSessionKey;
  static const _storage = FlutterSecureStorage();

  /// The key supabase_flutter uses by default for this project.
  static String keyFor(String supabaseUrl) =>
      'sb-${Uri.parse(supabaseUrl).host.split('.').first}-auth-token';

  @override
  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final old = prefs.getString(persistSessionKey);
      if (old != null) {
        if (!await _storage.containsKey(key: persistSessionKey)) {
          await _storage.write(key: persistSessionKey, value: old);
        }
        await prefs.remove(persistSessionKey);
      }
    } catch (_) {
      // Worst case the person signs in again.
    }
  }

  @override
  Future<bool> hasAccessToken() => _storage.containsKey(key: persistSessionKey);

  @override
  Future<String?> accessToken() => _storage.read(key: persistSessionKey);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: persistSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: persistSessionKey, value: persistSessionString);
}

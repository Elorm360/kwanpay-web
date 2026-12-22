import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Phone notifications through Firebase. Every call is best effort: if
/// Firebase isn't there (tests, iPhone for now, no Play services), the app
/// works as before and notifications still show under the bell.
class PushService {
  PushService._();
  static final instance = PushService._();

  static const _askedKey = 'notifications_asked';

  /// This phone's Firebase installation ID, as last sent to KwanPay. Kept so
  /// sign-out can take it off the account.
  static const _phoneKey = 'notifications_phone_id';

  StreamSubscription<String>? _registered;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android && Firebase.apps.isNotEmpty;

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  static bool _granted(NotificationSettings settings) =>
      settings.authorizationStatus == AuthorizationStatus.authorized;

  Future<bool> isOn() async {
    if (!isSupported) return false;
    try {
      return _granted(await _messaging.getNotificationSettings());
    } catch (_) {
      return false;
    }
  }

  /// Whether to show our own "turn on notifications?" question: once per
  /// phone, and only if the phone hasn't already allowed them.
  Future<bool> shouldAsk() async {
    if (!isSupported || await isOn()) return false;
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(_askedKey) ?? false);
  }

  Future<void> rememberAsked() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_askedKey, true);
  }

  /// Asks the phone for permission and registers it. Returns false if the
  /// person (or an earlier "Don't allow") said no.
  Future<bool> turnOn() async {
    if (!isSupported) return false;
    try {
      if (!_granted(await _messaging.requestPermission())) return false;
      await registerPhone();
      return true;
    } catch (error) {
      debugPrint('Notifications could not be turned on: $error');
      return false;
    }
  }

  /// Ties this phone to the signed-in person, if notifications are allowed.
  /// Safe to call on every start. Firebase never registers by itself
  /// (auto-init is off in the manifest), so a signed-out phone stays silent.
  Future<void> registerPhone() async {
    if (!await isOn()) return;
    try {
      // Firebase answers register() through onRegistered, not directly.
      _registered ??= _messaging.onRegistered.listen(_save, onError: (_) {});
      await _messaging.register();
    } catch (error) {
      debugPrint('This phone could not be registered for notifications: $error');
    }
  }

  Future<void> _save(String phoneId) async {
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_phoneKey, phoneId);
      await client.rpc('register_device_token', params: {
        'p_token': phoneId,
        'p_platform': 'android',
      });
    } catch (error) {
      debugPrint('This phone could not be registered for notifications: $error');
    }
  }

  /// Call before signing out, so this phone stops getting this account's
  /// alerts. Never holds up sign-out for more than a few seconds.
  Future<void> forgetPhone() async {
    if (!isSupported) return;
    try {
      await _forget().timeout(const Duration(seconds: 4));
    } catch (error) {
      debugPrint('This phone could not be unregistered: $error');
    }
  }

  Future<void> _forget() async {
    final prefs = await SharedPreferences.getInstance();
    final phoneId = prefs.getString(_phoneKey);
    if (phoneId == null) return;
    // Both, side by side: if one can't get through, the other still stops
    // this phone receiving the account's alerts.
    await Future.wait([
      Supabase.instance.client.rpc('unregister_device_token', params: {'p_token': phoneId}),
      _messaging.unregister(),
    ]);
    await prefs.remove(_phoneKey);
  }

  /// The app was opened by tapping a notification while it was closed.
  Future<bool> openedFromNotification() async {
    if (!isSupported) return false;
    try {
      return await _messaging.getInitialMessage() != null;
    } catch (_) {
      return false;
    }
  }

  /// A notification was tapped while the app was in the background.
  Stream<void> get onTapped => isSupported ? FirebaseMessaging.onMessageOpenedApp : const Stream.empty();

  static const _phone = MethodChannel('app.kwanpay/notifications');

  /// One arrived while the app is open. Android shows nothing by itself then.
  Stream<RemoteMessage> get onArrived =>
      isSupported ? FirebaseMessaging.onMessage : const Stream.empty();

  /// Shows [message] as a normal phone notification (MainActivity does it).
  /// Tapping it comes back through [onTapped], like any other.
  Future<bool> show(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return false;
    try {
      await _phone.invokeMethod<void>('show', {
        'messageId': message.messageId,
        'tag': notification.android?.tag,
        'title': notification.title,
        'body': notification.body,
      });
      return true;
    } catch (error) {
      debugPrint('The notification could not be shown: $error');
      return false;
    }
  }
}

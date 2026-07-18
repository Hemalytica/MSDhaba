import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'auth_service.dart';

/// Must be a top-level (or static) function — the OS calls this in its own
/// isolate when a push arrives while the app is fully terminated/backgrounded.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // No work needed here: FCM shows the system notification automatically
  // for background/terminated state as long as the payload has a `notification`
  // block (which every push sent by this app includes). This handler only
  // needs to exist so `onBackgroundMessage` has something to register.
}

/// Wires up Firebase Cloud Messaging: requests permission, fetches the
/// device token and stores it on the signed-in user's Firestore doc (so a
/// server-side Cloud Function — see functions/index.js — can target that
/// device), shows a local notification banner for messages that arrive
/// while the app is in the foreground, and keeps the token fresh if it
/// rotates or the signed-in user changes.
class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _channel = AndroidNotificationChannel(
    'msdhaba_high_importance',
    'MSDhaba Alerts',
    description:
        'New orders, kitchen status, bill requests and low-stock alerts',
    importance: Importance.high,
  );

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    await _local.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
    );
    await _local
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);

    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    FirebaseMessaging.onMessage.listen(_showForegroundNotification);

    await _registerToken();
    messaging.onTokenRefresh.listen(_saveToken);

    // Re-sync the token (and topic subscriptions) any time the signed-in
    // user changes, so the right device gets the right role's alerts.
    AuthService.instance.currentUser.addListener(_onUserChanged);
  }

  String? _subscribedTopic;

  Future<void> _onUserChanged() async {
    final user = AuthService.instance.currentUser.value;
    if (user == null) return;
    await _registerToken();
    final topic = 'role_${user.role.name}';
    if (_subscribedTopic != topic) {
      if (_subscribedTopic != null) {
        await FirebaseMessaging.instance.unsubscribeFromTopic(_subscribedTopic!);
      }
      await FirebaseMessaging.instance.subscribeToTopic(topic);
      // Every staff member also gets the "all_staff" broadcast topic
      // (used for things like low-stock alerts that any role might act on).
      await FirebaseMessaging.instance.subscribeToTopic('all_staff');
      _subscribedTopic = topic;
    }
  }

  Future<void> _registerToken() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _saveToken(token);
    } catch (_) {
      // No network / permission denied — token will be retried on next
      // app open or via onTokenRefresh.
    }
  }

  Future<void> _saveToken(String token) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await FirebaseFirestore.instance.collection('users').doc(uid).set({
      'fcmTokens': FieldValue.arrayUnion([token]),
    }, SetOptions(merge: true)).catchError((_) {});
  }

  /// Remove this device's token on logout so it stops receiving pushes
  /// meant for whoever signs in next.
  Future<void> clearTokenOnLogout() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final token = await FirebaseMessaging.instance.getToken();
      if (uid != null && token != null) {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'fcmTokens': FieldValue.arrayRemove([token]),
        }, SetOptions(merge: true)).catchError((_) {});
      }
      if (_subscribedTopic != null) {
        await FirebaseMessaging.instance
            .unsubscribeFromTopic(_subscribedTopic!)
            .catchError((_) {});
        await FirebaseMessaging.instance
            .unsubscribeFromTopic('all_staff')
            .catchError((_) {});
        _subscribedTopic = null;
      }
    } catch (_) {
      // Best-effort cleanup only — a push-token/network hiccup here must
      // never be able to block the user from actually signing out.
    }
  }

  void _showForegroundNotification(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;
    _local.show(
      message.hashCode,
      notification.title,
      notification.body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(),
      ),
    );
  }
}

import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../models/notification_payload.dart';
import '../models/session.dart';
import 'api_client.dart';

/// Background message handler — must be a top-level function.
///
/// Firebase calls this in a separate isolate when the app is terminated or
/// in the background. We have no UI here, so we only ensure the isolate
/// processes the message without crashing.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Background isolate: no UI available. Firebase has already displayed
  // the system notification if the message contained a notification payload.
  // Nothing more to do for M2.3.
}

/// Encapsulates all Firebase Cloud Messaging interactions for the app.
///
/// Call [requestPermission] → [getToken] → [registerWithWall] immediately
/// after a successful pairing. Re-run on foreground resume if permission was
/// previously denied (handled by [HomeScreen] via WidgetsBindingObserver).
class FcmService {
  FcmService({ApiClientFactory? clientFactory})
    : _clientFactory = clientFactory ?? const ApiClientFactory();

  final ApiClientFactory _clientFactory;

  /// False when the build shipped without a Firebase config (see `main`):
  /// every call below is then a no-op, so the app runs without push.
  bool get _available => Firebase.apps.isNotEmpty;

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  /// Asks the OS for notification permission.
  ///
  /// On iOS this shows the system dialog. On Android 13+ the system dialog
  /// also appears. Returns true only when the user grants authorization.
  Future<bool> requestPermission() async {
    if (!_available) {
      return false;
    }
    final NotificationSettings settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  /// Returns the current permission status without prompting.
  Future<bool> hasPermission() async {
    if (!_available) {
      return false;
    }
    final NotificationSettings settings = await _messaging
        .getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  /// Returns the FCM registration token for this device, or null on failure.
  Future<String?> getToken() async {
    if (!_available) {
      return null;
    }
    try {
      if (Platform.isIOS) {
        // Request APNs token first; FCM token won't be available without it.
        await _messaging.getAPNSToken();
      }
      return await _messaging.getToken();
    } on Exception {
      return null;
    }
  }

  /// POSTs the FCM token to `POST /api/devices/me/fcm-token` on the wall.
  ///
  /// Failures are swallowed — token registration is best-effort. If it fails
  /// the user still uses the app; they just won't receive push until the next
  /// successful registration (which happens on the next foreground resume when
  /// [HomeScreen] re-checks permission).
  Future<void> registerWithWall(Session session, String fcmToken) async {
    final Dio dio = _clientFactory.authenticated(session);
    try {
      await dio.post<Object?>(
        '/api/devices/me/fcm-token',
        data: <String, Object?>{
          if (Platform.isIOS) 'apnsToken': fcmToken,
          if (!Platform.isIOS) 'fcmToken': fcmToken,
        },
      );
    } on DioException {
      // Best-effort — no rethrow.
    }
  }

  /// Wires a listener for messages received while the app is in the
  /// foreground. FCM does not display a system notification in this case;
  /// the caller is responsible for showing in-app feedback.
  void subscribeToForegroundMessages(
    void Function(NotificationPayload payload) onReceive,
  ) {
    if (!_available) {
      return;
    }
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      onReceive(_payloadOf(message));
    });
  }

  /// Returns the [NotificationPayload] that launched the app from a cold
  /// start (app was terminated), or null if the app was opened normally.
  Future<NotificationPayload?> getInitialMessage() async {
    if (!_available) {
      return null;
    }
    final RemoteMessage? message = await _messaging.getInitialMessage();
    if (message == null) {
      return null;
    }
    return _payloadOf(message);
  }

  /// Wires a listener for notification taps when the app is in the background
  /// (not terminated). The system already showed the notification; tapping it
  /// brings the app to the foreground and calls this callback.
  void subscribeToOpenedMessages(
    void Function(NotificationPayload payload) onOpen,
  ) {
    if (!_available) {
      return;
    }
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      onOpen(_payloadOf(message));
    });
  }
}

NotificationPayload _payloadOf(RemoteMessage message) {
  return NotificationPayload.fromData(
    message.data.cast<String, String>(),
    notificationTitle: message.notification?.title,
    notificationBody: message.notification?.body,
  );
}

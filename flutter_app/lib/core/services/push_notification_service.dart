import 'dart:async';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../app/routes/app_router.dart';

/// Top-level background handler required by Firebase Messaging.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint(
    '[PushNotificationService] Background FCM received: id=${message.messageId} data=${message.data}',
  );
}

class PushNotificationService {
  static const MethodChannel _platformChannel =
      MethodChannel('com.bhojanos.customer/platform');

  final Dio? _dio;
  final FirebaseMessaging? _messaging;
  final FirebaseAuth? _auth;
  final Set<String> _seenNotificationKeys = <String>{};
  final List<StreamSubscription> _subscriptions = [];

  String? _currentToken;
  String? _registeredUid;
  bool _initialized = false;

  PushNotificationService({
    Dio? dio,
    FirebaseMessaging? messaging,
    FirebaseAuth? auth,
  })  : _dio = dio,
        _messaging = messaging,
        _auth = auth;

  String? get currentToken => _currentToken;
  String? get registeredUid => _registeredUid;

  /// Pure helper for deduplicating foreground/repeated push deliveries.
  bool shouldDisplayMessage({
    String? messageId,
    required Map<String, dynamic> data,
  }) {
    final orderId = (data['orderId'] ?? '').toString().trim();
    final type = (data['type'] ?? '').toString().trim();
    final status = (data['status'] ?? '').toString().trim().toUpperCase();
    final key = (messageId != null && messageId.trim().isNotEmpty)
        ? 'id:${messageId.trim()}'
        : (orderId.isNotEmpty ? 'ord:$orderId:$type:$status' : '');

    if (key.isEmpty) return true;
    if (_seenNotificationKeys.contains(key)) return false;
    _seenNotificationKeys.add(key);
    if (_seenNotificationKeys.length > 100) {
      _seenNotificationKeys.remove(_seenNotificationKeys.first);
    }
    return true;
  }

  /// Resolves the target GoRouter route when a user taps a push notification.
  static String resolveTapRoute(Map<String, dynamic> data) {
    final orderId = (data['orderId'] ?? '').toString().trim();
    final type = (data['type'] ?? '').toString().trim();
    final openFeedback =
        data['openFeedback'] == true || data['openFeedback']?.toString() == 'true';

    if (orderId.isNotEmpty) {
      final encoded = Uri.encodeComponent(orderId);
      if (type == 'post_delivery_feedback' || openFeedback) {
        return '/tracking/$encoded?openFeedback=true';
      }
      return '/tracking/$encoded';
    }
    final rawPath = (data['path'] ?? '').toString().trim();
    if (rawPath.startsWith('/tracking/') || rawPath == '/orders') {
      return rawPath;
    }
    return AppRoutes.orders;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final messaging = _messaging ?? FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      debugPrint(
        '[PushNotificationService] Permission status: ${settings.authorizationStatus}',
      );

      final token = await messaging.getToken();
      if (token != null && token.trim().isNotEmpty) {
        _currentToken = token.trim();
        await syncTokenWithAuthenticatedUser();
      }

      _subscriptions.add(
        messaging.onTokenRefresh.listen((newToken) async {
          final clean = newToken.trim();
          if (clean.isEmpty) return;
          _currentToken = clean;
          await syncTokenWithAuthenticatedUser();
        }),
      );

      final auth = _auth ?? FirebaseAuth.instance;
      _subscriptions.add(
        auth.authStateChanges().listen((user) async {
          if (user != null) {
            await syncTokenWithAuthenticatedUser(user.uid);
          } else {
            await unregisterCurrentToken();
          }
        }),
      );

      _subscriptions.add(
        FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
          await _handleForegroundMessage(message);
        }),
      );

      _subscriptions.add(
        FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
          handleNotificationTapData(message.data);
        }),
      );

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        handleNotificationTapData(initialMessage.data);
      }
    } catch (e) {
      debugPrint('[PushNotificationService] Initialization skipped: $e');
    }
  }

  Future<bool> syncTokenWithAuthenticatedUser([String? explicitUid]) async {
    final token = _currentToken;
    final dio = _dio;
    if (token == null || token.isEmpty || dio == null) return false;

    String? uid = explicitUid;
    try {
      uid ??= (_auth ?? FirebaseAuth.instance).currentUser?.uid;
    } catch (_) {}
    if (uid == null || uid.isEmpty) return false;

    try {
      if (_registeredUid != null && _registeredUid != uid) {
        await unregisterTokenForPreviousSession(token);
      }
      final resp = await dio.post(
        '/api/marketplace/notifications/register',
        data: {
          'token': token,
          'platform': 'android',
        },
      );
      if (resp.statusCode == 200) {
        _registeredUid = uid;
        return true;
      }
    } catch (e) {
      debugPrint('[PushNotificationService] Token registration note: $e');
    }
    return false;
  }

  Future<void> unregisterTokenForPreviousSession(String token) async {
    final dio = _dio;
    if (dio == null || token.isEmpty) return;
    try {
      await dio.delete(
        '/api/marketplace/notifications/unregister',
        data: {'token': token},
      );
    } catch (_) {}
  }

  Future<void> unregisterCurrentToken() async {
    final token = _currentToken;
    _registeredUid = null;
    if (token != null && token.isNotEmpty) {
      await unregisterTokenForPreviousSession(token);
    }
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    if (!shouldDisplayMessage(
      messageId: message.messageId,
      data: message.data,
    )) {
      return;
    }

    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'OrderBhojan Update';
    final body = message.notification?.body ??
        message.data['body']?.toString() ??
        'Tap to view your order details.';

    try {
      await _platformChannel.invokeMethod('showLocalNotification', {
        'title': title,
        'body': body,
        'orderId': message.data['orderId']?.toString() ?? '',
        'type': message.data['type']?.toString() ?? '',
        'openFeedback': message.data['type']?.toString() == 'post_delivery_feedback',
      });
    } catch (e) {
      debugPrint('[PushNotificationService] Local notification display note: $e');
    }
  }

  void handleNotificationTapData(Map<String, dynamic> data) {
    final route = resolveTapRoute(data);
    try {
      if (BhojanRouter.rootNavigatorKey.currentState != null) {
        unawaited(BhojanRouter.router.push(route));
      }
    } catch (e) {
      debugPrint('[PushNotificationService] Tap navigation note: $e');
    }
  }

  Future<void> dispose() async {
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();
  }
}

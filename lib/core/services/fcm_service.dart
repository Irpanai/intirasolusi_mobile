import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../data/datasources/local/auth_local_datasource.dart';
import '../../data/repositories/notification_repository.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Ignore when google-services.json is not yet configured.
  }
  debugPrint('FCM background message received: ${message.messageId}');
}

class FcmService {
  FcmService._();

  static final FcmService instance = FcmService._();
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const String androidChannelId = 'gaspol_notifications';
  static const String androidChannelName = 'Notifikasi GASPOL';
  static const String androidChannelDescription =
      'Pemberitahuan registrasi, akad aktif, pelunasan, dan pengingat jatuh tempo';

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;
  bool _isFirebaseAvailable = false;
  String? _pendingRoute;

  bool get isAvailable => _isFirebaseAvailable;

  Future<void> initialize() async {
    if (_isInitialized || kIsWeb || !Platform.isAndroid) {
      return;
    }
    _isInitialized = true;

    try {
      await Firebase.initializeApp();
      _isFirebaseAvailable = true;
    } catch (e) {
      // Safe fallback while android/app/google-services.json has not been added yet.
      debugPrint('FCM skipped: Firebase not configured ($e)');
      return;
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    await _initLocalNotifications();
    await _requestPermission();

    final messaging = FirebaseMessaging.instance;
    await messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    // Handle token refresh automatically when user is authenticated.
    messaging.onTokenRefresh.listen((newToken) {
      debugPrint('FCM token refreshed');
      syncTokenToServer(tokenOverride: newToken);
    });

    // Show local banner when notification arrives in foreground.
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Handle tap when app is opened from background.
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      _handleNotificationTap(message.data);
    });

    // Handle tap when app was terminated.
    final initialMessage = await messaging.getInitialMessage();
    if (initialMessage != null) {
      _handleNotificationTap(initialMessage.data, delayForLaunch: true);
    }
  }

  Future<void> _initLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload == null || payload.isEmpty) return;
        try {
          final decoded = jsonDecode(payload);
          if (decoded is Map) {
            _handleNotificationTap(Map<String, dynamic>.from(decoded));
          }
        } catch (e) {
          debugPrint('FCM local notif payload parse error: $e');
        }
      },
    );

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          androidChannelId,
          androidChannelName,
          description: androidChannelDescription,
          importance: Importance.high,
        ),
      );
      await androidPlugin.requestNotificationsPermission();
    }
  }

  Future<void> _requestPermission() async {
    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      debugPrint('FCM permission request error: $e');
    }
  }

  Future<String?> getToken() async {
    if (!_isFirebaseAvailable) return null;
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (e) {
      debugPrint('FCM getToken error: $e');
      return null;
    }
  }

  Future<void> syncTokenToServer({String? tokenOverride}) async {
    if (!_isFirebaseAvailable) return;
    try {
      final hasAuth = await AuthLocalDataSourceImpl().hasToken();
      if (!hasAuth) return;

      final token = tokenOverride ?? await getToken();
      if (token == null || token.isEmpty) return;

      await NotificationRepository().saveFcmToken(token);
      debugPrint('FCM token synced to server');
    } catch (e) {
      debugPrint('FCM syncTokenToServer error: $e');
    }
  }

  Future<void> deleteTokenFromServer() async {
    if (!_isFirebaseAvailable) return;
    try {
      final token = await getToken();
      await NotificationRepository().deleteFcmToken(token);
    } catch (e) {
      debugPrint('FCM deleteTokenFromServer error: $e');
    }
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    final notification = message.notification;
    final title = notification?.title ?? message.data['title']?.toString();
    final body = notification?.body ?? message.data['body']?.toString();

    if (title == null && body == null) return;

    const androidDetails = AndroidNotificationDetails(
      androidChannelId,
      androidChannelName,
      channelDescription: androidChannelDescription,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title ?? 'GASPOL',
      body ?? '',
      const NotificationDetails(android: androidDetails),
      payload: jsonEncode(message.data),
    );
  }

  void _handleNotificationTap(
    Map<String, dynamic> data, {
    bool delayForLaunch = false,
  }) {
    final notificationIdRaw = data['notification_id'];
    final notificationId = notificationIdRaw is int
        ? notificationIdRaw
        : int.tryParse(notificationIdRaw?.toString() ?? '');
    if (notificationId != null) {
      NotificationRepository().markAsRead(notificationId).catchError((_) {});
    }

    final route = data['route']?.toString();
    if (route == null || route.isEmpty) return;

    if (delayForLaunch) {
      _pendingRoute = route;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 800), () {
          consumePendingRoute();
        });
      });
      return;
    }

    _navigateToRoute(route);
  }

  void consumePendingRoute() {
    final route = _pendingRoute;
    if (route == null || route.isEmpty) return;
    _pendingRoute = null;
    _navigateToRoute(route);
  }

  Future<void> _navigateToRoute(String route) async {
    final hasAuth = await AuthLocalDataSourceImpl().hasToken();
    if (!hasAuth) return;

    final nav = navigatorKey.currentState;
    if (nav == null) {
      _pendingRoute = route;
      return;
    }

    nav.pushNamed(route);
  }
}

import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:scolapay/features/notifications/domain/notification_repository.dart';

/// Service de gestion Firebase Cloud Messaging + notifications locales foreground.
/// Actif sur Android et iOS ; ignoré sans erreur sur les plateformes non supportées.
class FcmService {
  FcmService({
    required NotificationRepository notificationRepository,
  }) : this._(notificationRepository);

  FcmService._(this._notificationRepository);

  final NotificationRepository _notificationRepository;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const String _androidChannelId = 'scolapay_payments';
  static const String _androidChannelName = 'Suivi des paiements ScolaPay';

  bool _initialized = false;
  String? _boundUid;
  String? _lastRegisteredToken;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;

  bool get _isMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> bindUser(String uid) async {
    if (!_isMobilePlatform || _boundUid == uid) {
      return;
    }
    _boundUid = uid;

    try {
      await _ensureInitialized();
      final FirebaseMessaging messaging = FirebaseMessaging.instance;
      final NotificationSettings settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }

      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = messaging.onRegistered.listen((String newToken) {
        final String? currentUid = _boundUid;
        if (currentUid != null && newToken.isNotEmpty) {
          _lastRegisteredToken = newToken;
          _notificationRepository.registerDeviceFcmToken(
            uid: currentUid,
            token: newToken,
          );
        }
      });
      await messaging.register();
    } catch (_) {
      // Sur émulateur ou sans Google Play Services, on dégrade silencieusement.
    }
  }

  void unbindUser() {
    unawaited(unbindUserAsync());
  }

  /// Désenregistre le jeton FCM côté Firestore AVANT `FirebaseAuth.signOut()`,
  /// tant que `request.auth` est encore valide dans les règles de sécurité.
  Future<void> unbindUserAsync() async {
    final String? previousUid = _boundUid;
    final String? previousToken = _lastRegisteredToken;
    _boundUid = null;
    _lastRegisteredToken = null;
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
    if (previousUid != null &&
        previousToken != null &&
        previousToken.isNotEmpty) {
      try {
        await _notificationRepository.unregisterDeviceFcmToken(
          uid: previousUid,
          token: previousToken,
        );
      } catch (_) {
        // Ne jamais bloquer la déconnexion si la suppression réseau échoue.
      }
    }
  }

  Future<void> _ensureInitialized() async {
    if (_initialized || !_isMobilePlatform) {
      return;
    }
    _initialized = true;

    const InitializationSettings initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    );
    await _localNotifications.initialize(settings: initSettings);

    if (defaultTargetPlatform == TargetPlatform.android) {
      const AndroidNotificationChannel channel = AndroidNotificationChannel(
        _androidChannelId,
        _androidChannelName,
        description:
            'Notifications de validation de paiements, reçus PDF et rappels.',
        importance: Importance.high,
      );
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(channel);
    }

    _foregroundSub = FirebaseMessaging.onMessage.listen(_showForegroundMessage);
  }

  Future<void> _showForegroundMessage(RemoteMessage message) async {
    final RemoteNotification? notification = message.notification;
    if (notification == null) {
      return;
    }
    const NotificationDetails details = NotificationDetails(
      android: AndroidNotificationDetails(
        _androidChannelId,
        _androidChannelName,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    await _localNotifications.show(
      id: notification.hashCode,
      title: notification.title,
      body: notification.body,
      notificationDetails: details,
    );
  }

  void dispose() {
    _tokenRefreshSub?.cancel();
    _foregroundSub?.cancel();
  }
}

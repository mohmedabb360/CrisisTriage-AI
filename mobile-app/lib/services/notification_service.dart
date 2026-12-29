import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'api_service.dart';
import 'local_storage_service.dart';

/// Sistem bildirimleri, periyodik senkronizasyon ve isteğe bağlı Firebase FCM yöneticisi.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const String _channelId = 'crisistriage_alerts';
  static const String _channelName = 'CrisisTriage Uyarıları';
  static const String _channelDesc =
      'Hasar ihbarı, mühendis onayı ve AFAD saha güncellemeleri';

  final ApiService _apiService = ApiService();
  final FlutterLocalNotificationsPlugin _localPlugin =
      FlutterLocalNotificationsPlugin();

  final ValueNotifier<List<AppNotification>> notifications =
      ValueNotifier<List<AppNotification>>(const []);

  Timer? _pollTimer;
  StreamSubscription<RemoteMessage>? _fcmMessageSub;
  StreamSubscription<String>? _fcmTokenSub;

  String? _activeToken;
  String? _activeUserEmail;
  final Set<int> _seenIds = <int>{};
  bool _localInitialized = false;
  bool _fcmAttempted = false;
  bool _initialLoadCompleted = false;
  bool _isRefreshing = false;

  int get unreadCount => notifications.value.where((n) => !n.isRead).length;

  /// Kullanıcı oturum açtığında bildirim servisini başlatır.
  Future<void> startForSession(UserSession session) async {
    final token = session.accessToken;
    if (token == null || token.isEmpty) {
      stop();
      return;
    }

    final isSameSession =
        _activeToken == token && _activeUserEmail == session.email;
    if (isSameSession && _pollTimer != null) {
      return;
    }

    _pollTimer?.cancel();
    _seenIds.clear();
    _initialLoadCompleted = false;
    _activeToken = token;
    _activeUserEmail = session.email;

    await _initLocalNotifications();
    await _initOptionalFcm();
    await refreshNow(showAlertsForNew: false);

    _pollTimer = Timer.periodic(
      const Duration(seconds: 25),
      (_) => refreshNow(showAlertsForNew: true),
    );
  }

  Future<void> _initLocalNotifications() async {
    if (_localInitialized || kIsWeb) return;
    try {
      const initSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _localPlugin.initialize(settings: initSettings);

      final androidPlugin = _localPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDesc,
            importance: Importance.high,
          ),
        );
        await androidPlugin.requestNotificationsPermission();
      }
      _localInitialized = true;
    } catch (_) {
      // Platform bildirim izni/eklentisi hazır değilse sessizce devam et.
    }
  }

  /// `google-services.json` mevcutsa Firebase FCM push bildirimlerini otomatik başlatır.
  Future<void> _initOptionalFcm() async {
    if (kIsWeb) return;
    try {
      if (!_fcmAttempted) {
        _fcmAttempted = true;
        await Firebase.initializeApp();
        await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );

        _fcmMessageSub ??=
            FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          final title = message.notification?.title ?? 'CrisisTriage-AI';
          final body = message.notification?.body ?? '';
          if (body.isNotEmpty) {
            _showLocalNotification(
              id: message.hashCode & 0x7fffffff,
              title: title,
              body: body,
              payload: message.data['report_id']?.toString(),
            );
          }
          refreshNow(showAlertsForNew: false);
        });

        _fcmTokenSub ??= FirebaseMessaging.instance.onRegistered.listen(
          (newToken) async {
            final accessToken = _activeToken;
            if (accessToken != null &&
                accessToken.isNotEmpty &&
                newToken.isNotEmpty) {
              try {
                await _apiService.registerFcmToken(newToken, accessToken);
              } catch (_) {}
            }
          },
        );
      }

      if (Firebase.apps.isNotEmpty) {
        await FirebaseMessaging.instance.register();
      }
    } catch (_) {
      // google-services.json henüz eklenmediyse yerel polling kesintisiz çalışır.
    }
  }

  Future<void> _showLocalNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_localInitialized || kIsWeb) return;
    try {
      await _localPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDesc,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
        ),
        payload: payload,
      );
    } catch (_) {}
  }

  /// Sunucudan bildirimleri yeniler ve yeni okunmamış uyarılar için sistem bildirimi gösterir.
  Future<void> refreshNow({bool showAlertsForNew = true}) async {
    final token = _activeToken;
    if (token == null || token.isEmpty || _isRefreshing) return;

    _isRefreshing = true;
    try {
      final fetched = await _apiService.fetchNotifications(token);
      if (_activeToken != token) return;

      if (_initialLoadCompleted && showAlertsForNew) {
        for (final item in fetched) {
          if (!item.isRead && !_seenIds.contains(item.id)) {
            await _showLocalNotification(
              id: item.id,
              title: item.title,
              body: item.body,
              payload: item.reportId,
            );
          }
        }
      }

      for (final item in fetched) {
        _seenIds.add(item.id);
      }
      _initialLoadCompleted = true;
      notifications.value = fetched;
    } catch (_) {
      // Çevrimdışıysa mevcut liste korunur.
    } finally {
      _isRefreshing = false;
    }
  }

  /// Tek bir bildirimi okundu olarak işaretler (optimistik güncelleme).
  Future<void> markRead(int id) async {
    final token = _activeToken;
    final current = notifications.value;
    notifications.value = current
        .map((n) => n.id == id ? n.copyWith(isRead: true) : n)
        .toList();

    if (token == null || token.isEmpty) return;
    try {
      await _apiService.markNotificationRead(id, token);
    } catch (_) {}
  }

  /// Tüm bildirimleri okundu olarak işaretler (optimistik güncelleme).
  Future<void> markAllRead() async {
    final token = _activeToken;
    final current = notifications.value;
    notifications.value =
        current.map((n) => n.copyWith(isRead: true)).toList();

    if (token == null || token.isEmpty) return;
    try {
      await _apiService.markAllNotificationsRead(token);
    } catch (_) {}
  }

  /// Oturum kapandığında polling ve aktif bildirim durumunu temizler.
  void stop() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _activeToken = null;
    _activeUserEmail = null;
    _seenIds.clear();
    _initialLoadCompleted = false;
    notifications.value = const [];
  }

  void disposeStreams() {
    stop();
    _fcmMessageSub?.cancel();
    _fcmMessageSub = null;
    _fcmTokenSub?.cancel();
    _fcmTokenSub = null;
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalNotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const String prefKeyBookNotif = 'notif_buku_baru';
  static const String prefKeyFeedNotif = 'notif_postingan_baru';

  static const String channelId = 'stielm_channel_high_priority';
  static const String channelName = 'Pemberitahuan STIELM';
  static const String channelDesc = 'Notifikasi instan untuk komentar, mention, dan buku';

  static Future<void> initialize() async {
    // Gunakan @mipmap/ic_launcher yang dijamin 100% ada di seluruh project Flutter
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initSettings =
        InitializationSettings(android: androidSettings);

    await _notificationsPlugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse details) {
        debugPrint('🔔 Notifikasi diklik: ${details.payload}');
      },
    );

    final androidImplementation = _notificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidImplementation != null) {
      const AndroidNotificationChannel highPriorityChannel =
          AndroidNotificationChannel(
        channelId,
        channelName,
        description: channelDesc,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        showBadge: true,
      );

      await androidImplementation.createNotificationChannel(highPriorityChannel);
      
      // Minta izin pop-up Android 13+ secara eksplisit
      final granted = await androidImplementation.requestNotificationsPermission();
      debugPrint('🔔 [IZIN NOTIFIKASI ANDROID] Disetujui: $granted');
    }
  }

  static Future<void> showFloatingNotification({
    required int id,
    required String title,
    required String body,
    required String type,
    String? payload,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final bool isAllowed = type == 'buku'
          ? (prefs.getBool(prefKeyBookNotif) ?? true)
          : (prefs.getBool(prefKeyFeedNotif) ?? true);

      if (!isAllowed) {
        debugPrint('⚠️ Notifikasi $type dimatikan di setelan aplikasi.');
        return;
      }

      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDesc,
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        color: Color(0xFF1769FF),
        showWhen: true,
        enableVibration: true,
        playSound: true,
        ticker: 'STIELM Notifikasi',
      );

      const NotificationDetails platformDetails =
          NotificationDetails(android: androidDetails);

      await _notificationsPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: platformDetails,
        payload: payload,
      );
      debugPrint('🎉 [BERHASIL] Notifikasi melayang berhasil ditampilkan ke layar HP!');
    } catch (e, stack) {
      debugPrint('❌ Gagal menampilkan notifikasi ke layar HP: $e');
      debugPrint('$stack');
    }
  }

  /// Pemicu tes instan untuk memastikan sistem notifikasi HP kamu aktif
  static Future<void> triggerTestNotification() async {
    await showFloatingNotification(
      id: 9999,
      title: '💬 Tes Notifikasi Masuk',
      body: 'Jika pesan ini muncul, setelan notifikasi HP kamu sudah 100% normal.',
      type: 'feed',
    );
  }
}
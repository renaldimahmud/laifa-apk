import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalNotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const String prefKeyBookNotif = 'notif_buku_baru';
  static const String prefKeyFeedNotif = 'notif_postingan_baru';

  static const String channelId = 'stielm_channel_v4';
  static const String channelName = 'Pemberitahuan STIELM';
  static const String channelDesc = 'Notifikasi instan untuk buku dan kiriman baru';

  static Future<void> initialize() async {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@drawable/ic_stat_stielm');

    const InitializationSettings initSettings =
        InitializationSettings(android: androidSettings);

    // Menggunakan named parameter settings
    await _notificationsPlugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse details) {
        debugPrint('Notifikasi diklik: ${details.payload}');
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
      );

      await androidImplementation.createNotificationChannel(highPriorityChannel);
      await androidImplementation.requestNotificationsPermission();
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
        debugPrint('Notifikasi $type dimatikan oleh pengguna.');
        return;
      }

      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDesc,
        importance: Importance.max,
        priority: Priority.high,
        icon: '@drawable/ic_stat_stielm',
        largeIcon: DrawableResourceAndroidBitmap('nopi'),
        color: Color(0xFFFBC02D),
        showWhen: true,
        enableVibration: true,
        playSound: true,
      );

      const NotificationDetails platformDetails =
          NotificationDetails(android: androidDetails);

      // Menggunakan named arguments penuh untuk show()
      await _notificationsPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: platformDetails,
        payload: payload,
      );
    } catch (e) {
      debugPrint('Gagal menampilkan notifikasi: $e');
    }
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalNotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const String prefKeyBookNotif = 'notif_buku_baru';
  static const String prefKeyFeedNotif = 'notif_postingan_baru';

  static const String channelId = 'stielm_official_yellow_v1';
  static const String channelName = 'Pemberitahuan STIELM';
  static const String channelDesc = 'Notifikasi resmi linimasa, komentar, dan mention';

  static Future<void> initialize() async {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@drawable/ic_stat_stielm');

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
        debugPrint('⚠️ Notifikasi $type dinonaktifkan.');
        return;
      }

      final AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDesc,
        importance: Importance.max,
        priority: Priority.high,
        icon: '@drawable/ic_stat_stielm',
        largeIcon: const DrawableResourceAndroidBitmap('nopi'),
        // Warna aksen kuning STIELM (menghasilkan lingkaran kuning berlogo hitam tebal)
        color: const Color(0xFFFBC02D),
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: title,
          summaryText: 'Perpustakaan STIELM',
        ),
        showWhen: true,
        enableVibration: true,
        playSound: true,
        ticker: 'Pemberitahuan STIELM',
      );

      final NotificationDetails platformDetails =
          NotificationDetails(android: androidDetails);

      await _notificationsPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: platformDetails,
      );
      debugPrint('🎉 [BERHASIL] Notifikasi beraksen kuning dan logo tebal ditampilkan.');
    } catch (e, stack) {
      debugPrint('❌ Gagal memunculkan notifikasi: $e');
      debugPrint('$stack');
    }
  }
}
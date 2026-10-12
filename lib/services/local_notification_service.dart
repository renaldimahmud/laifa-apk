import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notification_router.dart';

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
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initSettings =
        InitializationSettings(android: androidSettings);

    await _notificationsPlugin.initialize(
      settings: initSettings,
      // Ketukan notifikasi membawa pemakainya LANGSUNG ke ruang obrolan atau
      // kolom komentar yang dimaksud — lihat NotificationRouter. Payload-nya
      // diurai di sana; payload yang tidak dikenali diabaikan diam-diam.
      onDidReceiveNotificationResponse: (NotificationResponse details) {
        debugPrint('🔔 Notifikasi diklik: ${details.payload}');
        NotificationRouter.buka(details.payload);
      },
    );

    // Aplikasi dibuka DARI keadaan mati oleh sebuah ketukan notifikasi: balasan
    // ketukan itu tidak lewat callback di atas, melainkan tersimpan sebagai
    // maksud peluncuran. Diperiksa di sini supaya ketukan itu tidak hilang.
    try {
      final peluncuran =
          await _notificationsPlugin.getNotificationAppLaunchDetails();
      final payloadPeluncuran = peluncuran?.didNotificationLaunchApp == true
          ? peluncuran?.notificationResponse?.payload
          : null;
      if (payloadPeluncuran != null && payloadPeluncuran.isNotEmpty) {
        debugPrint('🔔 Aplikasi dibuka dari notifikasi: $payloadPeluncuran');
        NotificationRouter.buka(payloadPeluncuran);
      }
    } catch (e) {
      debugPrint('Maksud peluncuran notifikasi tidak terbaca: $e');
    }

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
    // Blokir notifikasi buku baru
    if (type == 'buku') return;

    try {
      final prefs = await SharedPreferences.getInstance();

      final bool isAllowed = type == 'buku'
          ? (prefs.getBool(prefKeyBookNotif) ?? false)
          : (prefs.getBool(prefKeyFeedNotif) ?? true);

      if (!isAllowed) {
        debugPrint('⚠️ Notifikasi $type dinonaktifkan di pengaturan.');
        return;
      }

      // Desain notifikasi prioritas tinggi
      final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDesc,
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        color: const Color(0xFF0D47A1),
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: title,
          summaryText: 'Perpustakaan STIELM',
        ),
        showWhen: true,
        enableVibration: true,
        playSound: true,
      );

      final NotificationDetails platformDetails =
          NotificationDetails(android: androidDetails);

      await _notificationsPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: platformDetails,
        // WAJIB diteruskan: inilah satu-satunya hal yang dibaca saat
        // notifikasinya diketuk untuk tahu layar mana yang harus dibuka.
        // Sebelumnya parameter ini diterima tetapi tidak pernah dikirim, jadi
        // ketukan notifikasi tidak membawa keterangan apa pun.
        payload: payload,
      );
      debugPrint('🎉 [BERHASIL] Notifikasi melayang ditampilkan di layar!');
    } catch (e, stack) {
      debugPrint('❌ Gagal memunculkan notifikasi: $e');
      debugPrint('$stack');
    }
  }
}

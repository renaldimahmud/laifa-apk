import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'notification_router.dart';

class LocalNotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const String prefKeyBookNotif = 'notif_buku_baru';
  static const String prefKeyFeedNotif = 'notif_postingan_baru';

  static const String channelId = 'laifa_official_yellow_v1';
  static const String channelName = 'Pemberitahuan LAIFA';
  static const String channelDesc = 'Notifikasi resmi linimasa, komentar, dan mention';

  /// Kanal terpisah untuk pemberitahuan versi baru. Dipisah supaya pengguna
  /// bisa mematikan notifikasi linimasa tanpa kehilangan info pembaruan.
  static const String updateChannelId = 'laifa_update_v1';
  static const String updateChannelName = 'Pembaruan Aplikasi LAIFA';

  /// Payload notifikasi pembaruan berupa URL. Ketukannya membuka tautan itu
  /// langsung (halaman rilis/unduhan), bukan lewat NotificationRouter.
  static Future<void> _tanganiPayload(String? payload) async {
    if (payload == null || payload.trim().isEmpty) return;
    if (payload.startsWith('http://') || payload.startsWith('https://')) {
      final uri = Uri.tryParse(payload);
      if (uri != null) {
        try {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (e) {
          debugPrint('Tautan notifikasi gagal dibuka: $e');
        }
      }
      return;
    }
    NotificationRouter.buka(payload);
  }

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
        _tanganiPayload(details.payload);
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
        _tanganiPayload(payloadPeluncuran);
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

      const AndroidNotificationChannel updateChannel =
          AndroidNotificationChannel(
        updateChannelId,
        updateChannelName,
        description: 'Info versi LAIFA terbaru dari GitHub Releases',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        showBadge: true,
      );
      await androidImplementation.createNotificationChannel(updateChannel);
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
          summaryText: 'Perpustakaan LAIFA',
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

  /// Pemberitahuan "versi baru tersedia". [tautan] dibawa sebagai payload
  /// supaya mengetuk notifikasi langsung membuka halaman unduhan.
  static Future<void> showUpdateNotification({
    required String versiBaru,
    required String ringkasan,
    required String tautan,
  }) async {
    try {
      final body = ringkasan.trim().isEmpty
          ? 'Versi $versiBaru sudah tersedia. Ketuk untuk mengunduh.'
          : ringkasan.trim();

      final AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        updateChannelId,
        updateChannelName,
        channelDescription: 'Info versi LAIFA terbaru dari GitHub Releases',
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        color: const Color(0xFF0D47A1),
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: 'LAIFA $versiBaru tersedia',
          summaryText: 'Pembaruan aplikasi',
        ),
        showWhen: true,
        enableVibration: true,
        playSound: true,
      );

      await _notificationsPlugin.show(
        id: 9101,
        title: 'LAIFA $versiBaru tersedia',
        body: body,
        notificationDetails: NotificationDetails(android: androidDetails),
        payload: tautan,
      );
    } catch (e, stack) {
      debugPrint('❌ Gagal menampilkan notifikasi pembaruan: $e');
      debugPrint('$stack');
    }
  }
}

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'local_notification_service.dart';

class NotificationListenerService {
  static final SupabaseClient _client = Supabase.instance.client;
  static bool _isListening = false;
  static Timer? _pollingTimer;

  static String? activeUserId;
  static String? activeUserName;

  // Cache ID notifikasi yang sudah dibunyikan agar tidak berulang
  static final Set<dynamic> _notifiedNotifIds = {};
  static final Set<dynamic> _notifiedChatIds = {};

  /// Memperbarui identitas pengguna aktif secara instan
  static Future<void> updateActiveUser({String? userId, String? userName}) async {
    final prefs = await SharedPreferences.getInstance();
    if (userId != null && userId.trim().isNotEmpty) {
      activeUserId = userId.trim();
      await prefs.setString('active_user_id', activeUserId!);
      await prefs.setString('user_npm', activeUserId!);
    }
    if (userName != null && userName.trim().isNotEmpty) {
      activeUserName = userName.trim();
      await prefs.setString('active_user_name', activeUserName!);
    }
    debugPrint('🔔 [NOTIF LISTENER] Identitas tersinkron: ID="$activeUserId", Nama="$activeUserName"');
    _checkNotifications();
  }

  /// Memulai pemantauan notifikasi
  static Future<void> startListening({String? explicitUserId, String? explicitUserName}) async {
    final prefs = await SharedPreferences.getInstance();

    if (explicitUserId != null && explicitUserId.trim().isNotEmpty) {
      activeUserId = explicitUserId.trim();
      await prefs.setString('active_user_id', activeUserId!);
      await prefs.setString('user_npm', activeUserId!);
    } else {
      activeUserId = prefs.getString('active_user_id') ??
          prefs.getString('user_npm') ??
          prefs.getString('user_id') ??
          prefs.getString('npm');
    }

    if (explicitUserName != null && explicitUserName.trim().isNotEmpty) {
      activeUserName = explicitUserName.trim();
      await prefs.setString('active_user_name', activeUserName!);
    } else {
      activeUserName = prefs.getString('active_user_name') ??
          prefs.getString('user_nama') ??
          prefs.getString('nama');
    }

    debugPrint('🔔 [NOTIF LISTENER] Aktif memantau untuk ID: "$activeUserId" (${activeUserName ?? "Civitas"})');

    // Selalu jalankan pemeriksaan seketika
    _checkNotifications();

    if (_isListening) return;
    _isListening = true;

    // Loop berkala setiap 4 detik
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _checkNotifications();
    });
  }

  static Future<void> _checkNotifications() async {
    final myId = (activeUserId ?? '').trim();
    if (myId.isEmpty) {
      debugPrint('🔔 [NOTIF LISTENER] Menunggu sesi login civitas...');
      return;
    }

    try {
      // 1. CEK NOTIFIKASI DI TABEL NOTIFICATIONS
      final notifRes = await _client
          .from('notifications')
          .select()
          .eq('recipient_id', myId)
          .eq('is_read', false)
          .order('id', ascending: false)
          .limit(10);

      final notifs = List<Map<String, dynamic>>.from(notifRes);

      for (final data in notifs) {
        final id = data['id'];
        if (_notifiedNotifIds.contains(id)) continue;
        _notifiedNotifIds.add(id);

        final notifType = (data['type'] ?? '').toString().trim().toLowerCase();
        final senderName = (data['sender_name'] ?? 'Seseorang').toString().trim();
        final commentText = (data['comment'] ?? data['content'] ?? data['title'] ?? '').toString().trim();

        final String title = notifType == 'mention'
            ? '💬 $senderName menandai Anda!'
            : '💬 $senderName berinteraksi dengan Anda';

        debugPrint('🚀 [NOTIF LISTENER] Memunculkan banner notifikasi: $title');

        LocalNotificationService.showFloatingNotification(
          id: (id ?? DateTime.now().millisecondsSinceEpoch).hashCode,
          title: title,
          body: commentText.length > 80 ? '${commentText.substring(0, 80)}...' : commentText,
          type: 'feed',
        );
      }

      // 2. CEK PESAN CHAT MASUK BELUM DIBACA
      final chatRes = await _client
          .from('chat_messages')
          .select()
          .eq('receiver_npm', myId)
          .eq('is_read', false)
          .order('id', ascending: false)
          .limit(5);

      final chats = List<Map<String, dynamic>>.from(chatRes);

      for (final msg in chats) {
        final id = msg['id'];
        if (_notifiedChatIds.contains(id)) continue;
        _notifiedChatIds.add(id);

        final sender = msg['sender_name'] ?? 'Pesan Baru';
        final content = msg['content'] ?? (msg['attachment_url'] != null ? '[Mengirim Lampiran]' : 'Mengirim pesan');

        debugPrint('🚀 [NOTIF LISTENER] Memunculkan banner chat dari: $sender');

        LocalNotificationService.showFloatingNotification(
          id: (id ?? DateTime.now().millisecondsSinceEpoch).hashCode,
          title: '💬 Pesan dari $sender',
          body: content.toString(),
          type: 'feed',
        );
      }
    } catch (e) {
      debugPrint('⚠️ Error polling notifikasi: $e');
    }
  }

  static void stopListening() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _isListening = false;
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'local_notification_service.dart';

class NotificationListenerService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static bool _isListening = false;
  static DateTime _startTime = DateTime.now().subtract(const Duration(seconds: 30));

  static String? activeUserId;
  static String? activeUserName;

  /// Memperbarui identitas pengguna aktif
  static Future<void> updateActiveUser({String? userId, String? userName}) async {
    final prefs = await SharedPreferences.getInstance();
    if (userId != null && userId.trim().isNotEmpty) {
      activeUserId = userId.trim();
      await prefs.setString('active_user_id', activeUserId!);
    }
    if (userName != null && userName.trim().isNotEmpty) {
      activeUserName = userName.trim();
      await prefs.setString('active_user_name', activeUserName!);
    }
    debugPrint('🔔 [NOTIF LISTENER] Identitas tersinkron: ID="$activeUserId", Nama="$activeUserName"');
  }

  /// Membersihkan gelar dan karakter khusus untuk pencocokan tag yang akurat
  static String _cleanName(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r',.*$'), '') // Hapus gelar setelah tanda koma (misal: , S.M., M.M.)
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Memulai pemantauan event notifikasi real-time
  static Future<void> startListening({String? explicitUserId, String? explicitUserName}) async {
    final prefs = await SharedPreferences.getInstance();

    if (explicitUserId != null && explicitUserId.trim().isNotEmpty) {
      activeUserId = explicitUserId.trim();
      await prefs.setString('active_user_id', activeUserId!);
    } else {
      activeUserId = prefs.getString('active_user_id') ??
                     prefs.getString('user_id') ??
                     prefs.getString('npm') ??
                     prefs.getString('nidn');
    }

    if (explicitUserName != null && explicitUserName.trim().isNotEmpty) {
      activeUserName = explicitUserName.trim();
      await prefs.setString('active_user_name', activeUserName!);
    } else {
      activeUserName = prefs.getString('active_user_name') ??
                       prefs.getString('user_name') ??
                       prefs.getString('nama') ??
                       prefs.getString('name');
    }

    if (_isListening) {
      debugPrint('🔔 [NOTIF LISTENER] Listener sudah aktif untuk: ID="$activeUserId", Nama="$activeUserName"');
      return;
    }

    _isListening = true;
    _startTime = DateTime.now().subtract(const Duration(seconds: 30));

    debugPrint('🔔 [NOTIF LISTENER] Mulai aktif memantau sejak: $_startTime');
    debugPrint('   👉 ID Pengguna : "$activeUserId"');
    debugPrint('   👉 Nama Akun   : "$activeUserName"');

    // =========================================================================
    // 1. PANTAU KOMENTAR & MENTION DI 'notifications'
    // =========================================================================
    _firestore
        .collection('notifications')
        .where('created_at', isGreaterThanOrEqualTo: Timestamp.fromDate(_startTime))
        .snapshots()
        .listen((snapshot) {
      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final data = change.doc.data();
          if (data == null) continue;

          final notifType = (data['type'] ?? '').toString().trim().toLowerCase();
          final recipientId = (data['recipient_id'] ?? '').toString().trim();
          final recipientName = (data['recipient_name'] ?? '').toString().trim();
          final senderName = (data['sender_name'] ?? 'Seseorang').toString().trim();
          final senderId = (data['sender_id'] ?? '').toString().trim();
          final commentText = (data['comment'] ?? '').toString().trim();

          final myId = (activeUserId ?? '').trim();
          final myName = (activeUserName ?? '').trim();

          debugPrint('📥 [NOTIF MASUK] Tipe: $notifType | Untuk ID: "$recipientId" | Target Nama: "$recipientName"');
          debugPrint('   🔎 Akun Saya   : ID="$myId" | Nama="$myName"');

          // Jangan bunyikan jika pengirim adalah diri sendiri
          if (myId.isNotEmpty && senderId.isNotEmpty && senderId.toLowerCase() == myId.toLowerCase()) {
            debugPrint('   ⏭️ Dilewati: Aksi dari akun sendiri.');
            continue;
          }

          // 1. Skenario Komentar: ID pemilik postingan harus sama persis dengan ID saya
          final bool isMyPostComment = notifType == 'comment' &&
              myId.isNotEmpty &&
              recipientId.isNotEmpty &&
              recipientId.toLowerCase() == myId.toLowerCase();

          // 2. Skenario Mention: Cocokkan ID langsung atau kemiripan nama (kebal gelar)
          bool isMentionTarget = false;
          if (notifType == 'mention') {
            if (myId.isNotEmpty && recipientId.isNotEmpty && recipientId.toLowerCase() == myId.toLowerCase()) {
              isMentionTarget = true;
            } else if (myName.isNotEmpty && recipientName.isNotEmpty) {
              final cleanMy = _cleanName(myName);
              final cleanTarget = _cleanName(recipientName);

              // Cek kesamaan nama lengkap atau nama depan/belakang
              if (cleanMy == cleanTarget ||
                  cleanMy.contains(cleanTarget) ||
                  cleanTarget.contains(cleanMy)) {
                isMentionTarget = true;
              }
            }
          }

          if (isMyPostComment || isMentionTarget) {
            final String title = isMentionTarget
                ? '💬 $senderName menandai Anda!'
                : '💬 $senderName mengomentari postingan Anda';

            debugPrint('   🚀 Munculkan Pop-up Notifikasi: "$title"');

            LocalNotificationService.showFloatingNotification(
              id: change.doc.id.hashCode,
              title: title,
              body: commentText.length > 80 ? '${commentText.substring(0, 80)}...' : commentText,
              type: 'feed',
            );
          } else {
            debugPrint('   ℹ️ Notifikasi bukan untuk akun ini.');
          }
        }
      }
    }, onError: (e) {
      debugPrint('❌ Error Notifications Listener: $e');
    });

    // =========================================================================
    // 2. PANTAU BUKU BARU DI 'books'
    // =========================================================================
    _firestore.collection('books').snapshots().listen((snapshot) {
      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final data = change.doc.data();
          if (data == null) continue;

          final createdAt = (data['created_at'] as Timestamp?)?.toDate();
          if (createdAt != null && createdAt.isBefore(_startTime)) {
            continue;
          }

          final title = data['judul'] ?? data['title'] ?? 'Buku Baru';
          final writer = data['pengarang'] ?? data['author'] ?? 'Perpustakaan STIELM';

          LocalNotificationService.showFloatingNotification(
            id: change.doc.id.hashCode,
            title: 'Koleksi Buku Baru!',
            body: '$title oleh $writer telah tersedia.',
            type: 'buku',
          );
        }
      }
    }, onError: (e) {
      debugPrint('❌ Error Book Notification Listener: $e');
    });
  }
}
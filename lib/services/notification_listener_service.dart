import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'local_notification_service.dart';

class NotificationListenerService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static bool _isListening = false;
  static DateTime _startTime = DateTime.now();

  static String? activeUserId;
  static String? activeUserName;

  /// Memulai pemantauan event notifikasi real-time
  static Future<void> startListening({String? explicitUserId, String? explicitUserName}) async {
    final prefs = await SharedPreferences.getInstance();

    // Perbarui identitas akun aktif jika diberikan secara eksplisit atau dari storage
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
      debugPrint('🔔 [NOTIF LISTENER] Identitas diperbarui untuk: ID="$activeUserId", Nama="$activeUserName"');
      return;
    }

    _isListening = true;
    _startTime = DateTime.now();

    debugPrint('🔔 [NOTIF LISTENER] Mulai aktif memantau sejak: $_startTime');
    debugPrint('   👉 ID Pengguna : "$activeUserId"');
    debugPrint('   👉 Nama Akun   : "$activeUserName"');

    // =========================================================================
    // 1. PANTAU POSTINGAN BARU DI 'campus_feed' (BROADCAST)
    // =========================================================================
    _firestore
        .collection('campus_feed')
        .where('created_at', isGreaterThanOrEqualTo: Timestamp.fromDate(_startTime))
        .snapshots()
        .listen((snapshot) {
      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final data = change.doc.data();
          if (data == null) continue;

          final authorId = (data['author_id'] ?? '').toString().trim();
          final myId = (activeUserId ?? '').trim();

          // Skenario 1: Jangan kirim notifikasi ke pembuat postingan itu sendiri
          if (myId.isNotEmpty && authorId.isNotEmpty && authorId == myId) {
            continue;
          }

          final authorName = (data['author_name'] ?? 'Seseorang').toString();
          final content = (data['content'] ?? 'Membagikan postingan baru di linimasa').toString();

          LocalNotificationService.showFloatingNotification(
            id: change.doc.id.hashCode,
            title: '📢 Postingan Baru dari $authorName',
            body: content.length > 80 ? '${content.substring(0, 80)}...' : content,
            type: 'feed',
          );
        }
      }
    }, onError: (e) {
      debugPrint('❌ Error Feed Notification Listener: $e');
    });

    // =========================================================================
    // 2. PANTAU KOMENTAR & MENTION DI 'notifications'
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
          final recipientName = (data['recipient_name'] ?? '').toString().toLowerCase().trim();
          final senderName = (data['sender_name'] ?? 'Seseorang').toString().trim();
          final senderId = (data['sender_id'] ?? '').toString().trim();
          final commentText = (data['comment'] ?? '').toString().trim();

          final myId = (activeUserId ?? '').trim();
          final myName = (activeUserName ?? '').toLowerCase().trim();

          // Jangan bunyikan jika pengirim adalah akun sendiri
          if (myId.isNotEmpty && senderId.isNotEmpty && senderId == myId) {
            continue;
          }

          // Skenario 2: Komentar khusus untuk pemilik postingan
          final bool isMyPostComment = notifType == 'comment' &&
              myId.isNotEmpty &&
              recipientId.isNotEmpty &&
              recipientId == myId;

          // Skenario 3: Mention khusus untuk nama yang ditandai (Pencocokan Persis)
          final bool isMentionTarget = notifType == 'mention' &&
              myName.isNotEmpty &&
              recipientName.isNotEmpty &&
              recipientName == myName;

          if (isMyPostComment || isMentionTarget) {
            final String title = isMentionTarget
                ? '💬 $senderName menandai Anda!'
                : '💬 $senderName mengomentari postingan Anda';

            LocalNotificationService.showFloatingNotification(
              id: change.doc.id.hashCode,
              title: title,
              body: commentText.length > 80 ? '${commentText.substring(0, 80)}...' : commentText,
              type: 'feed',
            );
          }
        }
      }
    }, onError: (e) {
      debugPrint('❌ Error Notifications Listener: $e');
    });

    // =========================================================================
    // 3. PANTAU BUKU BARU DI 'books'
    // =========================================================================
    _firestore
        .collection('books')
        .snapshots()
        .listen((snapshot) {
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
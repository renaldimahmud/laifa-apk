import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'local_notification_service.dart';

class NotificationListenerService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static bool _isListening = false;
  static DateTime _startTime = DateTime.now();

  /// Mulai memantau postingan feed dan buku baru
  static Future<void> startListening() async {
    if (_isListening) return;
    _isListening = true;
    _startTime = DateTime.now();

    final prefs = await SharedPreferences.getInstance();
    // Ambil ID user dari sesi lokal yang tersimpan
    final currentUserId = prefs.getString('user_id') ?? 
                          prefs.getString('npm') ?? 
                          prefs.getString('nidn');

    // 1. Pantau Postingan Baru di 'campus_feed'
    _firestore
        .collection('campus_feed')
        .where('created_at', isGreaterThanOrEqualTo: Timestamp.fromDate(_startTime))
        .snapshots()
        .listen((snapshot) {
      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final data = change.doc.data();
          if (data == null) continue;

          final authorId = data['author_id'] as String?;
          // Abaikan notifikasi jika postingan dibuat oleh akun ini sendiri
          if (authorId != null && currentUserId != null && authorId == currentUserId) {
            continue;
          }

          final authorName = data['author_name'] ?? 'Seseorang';
          final content = data['content'] ?? 'Membagikan postingan baru di feed';

          LocalNotificationService.showFloatingNotification(
            id: change.doc.id.hashCode,
            title: 'Postingan Baru dari $authorName',
            body: content.toString().length > 80
                ? '${content.toString().substring(0, 80)}...'
                : content.toString(),
            type: 'feed',
          );
        }
      }
    }, onError: (e) {
      debugPrint('Error Feed Notification Listener: $e');
    });

    // 2. Pantau Buku Baru di 'books'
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
            continue; // Lewati buku yang sudah lama ada di katalog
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
      debugPrint('Error Book Notification Listener: $e');
    });
  }
}

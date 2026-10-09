import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ChatMessage {
  final String id;
  final String roomId;
  final String senderNpm;
  final String senderName;
  final String receiverNpm;
  final String receiverName;
  final String? content;
  final String? attachmentUrl;
  final String? attachmentType;
  final bool isEdited;
  final bool isDeleted;
  final bool isRead;
  final DateTime createdAt;

  ChatMessage({
    required this.id,
    required this.roomId,
    required this.senderNpm,
    required this.senderName,
    required this.receiverNpm,
    required this.receiverName,
    this.content,
    this.attachmentUrl,
    this.attachmentType,
    this.isEdited = false,
    this.isDeleted = false,
    this.isRead = false,
    required this.createdAt,
  });

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['id']?.toString() ?? '',
      roomId: map['room_id'] ?? '',
      senderNpm: map['sender_npm'] ?? '',
      senderName: map['sender_name'] ?? '',
      receiverNpm: map['receiver_npm'] ?? '',
      receiverName: map['receiver_name'] ?? '',
      content: map['content'],
      attachmentUrl: map['attachment_url'],
      attachmentType: map['attachment_type'],
      isEdited: map['is_edited'] == true,
      isDeleted: map['is_deleted'] == true,
      isRead: map['is_read'] == true,
      createdAt: DateTime.tryParse(map['created_at'] ?? '') ?? DateTime.now(),
    );
  }

  bool get canModify {
    final diff = DateTime.now().difference(createdAt.toLocal());
    return diff.inMinutes < 10;
  }
}

class ChatService {
  static final Map<String, String> userAvatars = {};
  static final Map<String, String> userRoles = {};
  static String? getAvatar(String npm) => userAvatars[npm.trim()];
  static String? getRole(String npm) => userRoles[npm.trim()];
  
  static final SupabaseClient _client = Supabase.instance.client;

  /// Ambil URL foto pertama yang tidak kosong dari satu baris tabel `members`.
  /// Urutannya: `foto` -> `avatar_url` -> `foto_url`.
  static String? _pickPhoto(Map<String, dynamic>? row) {
    if (row == null) return null;
    for (final key in const ['foto', 'avatar_url', 'foto_url']) {
      final value = row[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  /// Ambil foto profil seorang user dari tabel `members`.
  /// Set [force] = true untuk mengabaikan cache di [userAvatars]
  /// (mis. saat perlu mengambil foto terbaru setelah user menggantinya).
  static Future<String?> fetchAvatar(String npm, {bool force = false}) async {
    final id = npm.trim();
    if (id.isEmpty) return null;
    if (!force && userAvatars.containsKey(id) && userAvatars[id]!.isNotEmpty) {
      return userAvatars[id];
    }
    try {
      final res = await _client
          .from('members')
          .select('foto, avatar_url, foto_url')
          .eq('npm', id)
          .maybeSingle();
      final url = _pickPhoto(res);
      if (url != null) {
        userAvatars[id] = url;
        return url;
      }
    } catch (e) {
      debugPrint('fetchAvatar error: $e');
    }
    return null;
  }

  static Future<void> syncAllAvatars() async {
    try {
      // Sumber tunggal foto profil adalah tabel `members`
      // (kolom `foto`/`avatar_url`/`foto_url`).
      // Tabel `chat_profiles` TIDAK menyimpan kolom avatar.
      final membersList = await _client
          .from('members')
          .select('npm, foto, avatar_url, foto_url');
      for (final item in membersList) {
        final id = item['npm']?.toString().trim();
        if (id == null || id.isEmpty) continue;
        final photo = _pickPhoto(item);
        if (photo != null) {
          userAvatars[id] = photo;
        }
      }
    } catch (e) {
      debugPrint('Sync all avatars error: $e');
    }
  }

  /// Centang biru HANYA untuk non-mahasiswa (Dosen, Staf, Admin, dll)
  static bool isVerifiedUser(String? role, String npm) {
    final cleanRole = (role ?? '').trim().toLowerCase();
    if (cleanRole.contains('admin') ||
        cleanRole.contains('dosen') ||
        cleanRole.contains('staf') ||
        cleanRole.contains('staff') ||
        cleanRole.contains('pegawai')) {
      return true;
    }
    if (cleanRole.contains('mahasiswa')) {
      return false;
    }

    final rawId = npm.trim();
    if (rawId.isEmpty) return false;
    if (rawId.toLowerCase() == 'admin') return true;

    // Format ID civitas kampus STIE LM:
    // Mahasiswa = 7 digit angka (NPM) -> TIDAK centang biru
    final digits = rawId.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 7) {
      return false;
    }

    // Selain 7 digit (Dosen 4 digit / >=10 digit NIDN, Staf 5 digit, ID teks) = Centang biru
    return true;
  }

  static String getRoomId(String npmA, String npmB) {
    final list = [npmA.trim().toLowerCase(), npmB.trim().toLowerCase()]..sort();
    return '${list[0]}_${list[1]}';
  }

  static Future<void> syncUserProfile({
    required String npm,
    required String name,
    String role = 'Mahasiswa',
  }) async {
    try {
      final payload = <String, dynamic>{
        'npm': npm.trim(),
        'name': name.trim(),
        'role': role,
        'last_seen': DateTime.now().toUtc().toIso8601String(),
      };
      await _client.from('chat_profiles').upsert(payload);
    } catch (e) {
      debugPrint('Sync user profile error: $e');
    }
  }

  static Future<List<Map<String, dynamic>>> getRegisteredContacts(String myNpm) async {
    try {
      final res = await _client
          .from('chat_profiles')
          .select()
          .neq('npm', myNpm.trim())
          .order('name', ascending: true);
      return List<Map<String, dynamic>>.from(res);
    } catch (e) {
      debugPrint('Get contacts error: $e');
      return [];
    }
  }

    // Stream seluruh pesan aktif (masuk & keluar) untuk rekap last message ala WhatsApp
  static Stream<List<Map<String, dynamic>>> getAllRecentMessagesStream(String myNpm) async* {
    final cleanNpm = myNpm.trim();
    if (cleanNpm.isEmpty) return;

    while (true) {
      try {
        final res = await _client
            .from('chat_messages')
            .select()
            .or('sender_npm.eq.$cleanNpm,receiver_npm.eq.$cleanNpm')
            .order('created_at', ascending: false)
            .limit(500);
        yield List<Map<String, dynamic>>.from(res);
      } catch (e) {
        debugPrint('Error getAllRecentMessagesStream: $e');
      }
      await Future.delayed(const Duration(seconds: 3));
    }
  }

  // Stream pesan masuk untuk notifikasi dan badge icon chat
  static Stream<List<Map<String, dynamic>>> getIncomingMessagesStream(String myNpm) async* {
    final cleanNpm = myNpm.trim();
    if (cleanNpm.isEmpty) return;

    while (true) {
      try {
        final res = await _client
            .from('chat_messages')
            .select()
            .eq('receiver_npm', cleanNpm)
            .eq('is_read', false);
        yield List<Map<String, dynamic>>.from(res);
      } catch (e) {
        debugPrint('Error getIncomingMessages: $e');
      }
      await Future.delayed(const Duration(seconds: 4));
    }
  }

  static Future<void> markMessagesAsRead({
    required String roomId,
    required String myNpm,
  }) async {
    try {
      await _client
          .from('chat_messages')
          .update({'is_read': true})
          .eq('room_id', roomId)
          .eq('receiver_npm', myNpm.trim())
          .eq('is_read', false);
    } catch (e) {
      debugPrint('Mark as read error: $e');
    }
  }

  // Stream pesan di room chat (instan dan kebal timeout)
  static Stream<List<ChatMessage>> getMessagesStream(String roomId) async* {
    try {
      final res = await _client
          .from('chat_messages')
          .select()
          .eq('room_id', roomId)
          .order('created_at', ascending: false)
          .limit(100);
      yield (res as List).map((item) => ChatMessage.fromMap(item)).toList().reversed.toList();
    } catch (e) {
      debugPrint('Error getMessages initial: $e');
    }

    while (true) {
      await Future.delayed(const Duration(seconds: 2));
      try {
        final res = await _client
            .from('chat_messages')
            .select()
            .eq('room_id', roomId)
            .order('created_at', ascending: false)
            .limit(100);
        yield (res as List).map((item) => ChatMessage.fromMap(item)).toList().reversed.toList();
      } catch (_) {}
    }
  }

  // Stream lonceng & drawer notifikasi
  static Stream<List<Map<String, dynamic>>> getNotificationsStream(String myNpm) {
    final cleanNpm = myNpm.trim();
    if (cleanNpm.isEmpty) return const Stream.empty();

    return _client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('recipient_id', cleanNpm)
        .order('created_at', ascending: false)
        .limit(50);
  }

  static Future<void> sendTextMessage({
    required String roomId,
    required String senderNpm,
    required String senderName,
    required String receiverNpm,
    required String receiverName,
    required String content,
  }) async {
    await _client.from('chat_messages').insert({
      'room_id': roomId,
      'sender_npm': senderNpm,
      'sender_name': senderName,
      'receiver_npm': receiverNpm,
      'receiver_name': receiverName,
      'content': content,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  static Future<void> editMessage({
    required String messageId,
    required String newContent,
  }) async {
    await _client.from('chat_messages').update({
      'content': newContent,
      'is_edited': true,
    }).eq('id', messageId);
  }

  static Future<void> deleteMultipleMessages(List<String> messageIds) async { if (messageIds.isEmpty) return; try { await Future.wait(messageIds.map((id) => _client.from('chat_messages').delete().eq('id', id))); } catch (_) {} }

  static Future<void> clearRoomMessages(String roomId) async { if (roomId.trim().isEmpty) return; try { await _client.from('chat_messages').delete().eq('room_id', roomId.trim()); } catch (_) {} }

  static Future<void> unsendMessage({
    required String messageId,
    String reason = 'Pesan ini telah ditarik',
  }) async {
    await _client.from('chat_messages').update({
      'content': reason,
      'attachment_url': null,
      'attachment_type': null,
      'is_deleted': true,
    }).eq('id', messageId);
  }

  static Future<void> sendDriveFileMessage({
    
    required File file,
    required String fileName,
    required String roomId,
    required String senderNpm,
    required String senderName,
    required String receiverNpm,
    required String receiverName,
    required bool isImage,
  }) async {
    try {
      final safeName = '${DateTime.now().millisecondsSinceEpoch}_$fileName';
      final storagePath = 'chat/$roomId/$safeName';

      await _client.storage.from('campus-media').upload(storagePath, file);
      final fileUrl = _client.storage.from('campus-media').getPublicUrl(storagePath);

      await _client.from('chat_messages').insert({
        'room_id': roomId,
        'sender_npm': senderNpm,
        'sender_name': senderName,
        'receiver_npm': receiverNpm,
        'receiver_name': receiverName,
        'attachment_url': fileUrl,
        'attachment_type': isImage ? 'image' : 'file',
        'content': isImage ? 'Mengirim gambar' : fileName,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Error upload lampiran chat: $e');
      rethrow;
    }
  }

  static int _lastLocationSendEpoch = 0;

  static Future<void> sendLocationMessage({
    required String roomId,
    required String senderNpm,
    required String senderName,
    required String receiverNpm,
    required String receiverName,
    required double latitude,
    required double longitude,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    if (now - _lastLocationSendEpoch < 5000) {
      return;
    }
    _lastLocationSendEpoch = now;

    final mapsUrl = 'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude';
    final localTimeIso = DateTime.now().toUtc().toIso8601String();

    await _client.from('chat_messages').insert({
      'room_id': roomId,
      'sender_npm': senderNpm,
      'sender_name': senderName,
      'receiver_npm': receiverNpm,
      'receiver_name': receiverName,
      'content': '$latitude,$longitude',
      'attachment_type': 'location',
      'attachment_url': mapsUrl,
      'created_at': localTimeIso,
    });
  }
}



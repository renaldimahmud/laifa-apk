import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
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
      createdAt: DateTime.tryParse(map['created_at'] ?? '') ?? DateTime.now(),
    );
  }
}

class ChatService {
  static final SupabaseClient _client = Supabase.instance.client;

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
      await _client.from('chat_profiles').upsert({
        'npm': npm.trim(),
        'name': name.trim(),
        'role': role,
        'last_seen': DateTime.now().toIso8601String(),
      });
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

  static Stream<List<ChatMessage>> getMessagesStream(String roomId) {
    return _client
        .from('direct_messages')
        .stream(primaryKey: ['id'])
        .eq('room_id', roomId)
        .order('created_at', ascending: true)
        .map((data) => data.map((item) => ChatMessage.fromMap(item)).toList());
  }

  static Future<void> sendTextMessage({
    required String roomId,
    required String senderNpm,
    required String senderName,
    required String receiverNpm,
    required String receiverName,
    required String content,
  }) async {
    await _client.from('direct_messages').insert({
      'room_id': roomId,
      'sender_npm': senderNpm,
      'sender_name': senderName,
      'receiver_npm': receiverNpm,
      'receiver_name': receiverName,
      'content': content,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  // Upload ke Google Drive via GAS, lalu catat URL Drive-nya ke Supabase
  static Future<void> sendDriveFileMessage({
    required String gasUrl,
    required File file,
    required String fileName,
    required String roomId,
    required String senderNpm,
    required String senderName,
    required String receiverNpm,
    required String receiverName,
    required bool isImage,
  }) async {
    final bytes = await file.readAsBytes();
    final base64File = base64Encode(bytes);

    var response = await http.post(
      Uri.parse(gasUrl),
      body: jsonEncode({
        'action': 'upload_chat_attachment',
        'file_data': base64File,
        'file_name': fileName,
        'mime_type': isImage ? 'image/jpeg' : 'application/octet-stream',
        'sender_npm': senderNpm,
        'room_id': roomId,
      }),
    );

    // Antisipasi 302/301 HTTP Redirect dari GAS
    if (response.statusCode == 302 || response.statusCode == 301) {
      final location = response.headers['location'];
      if (location != null) {
        response = await http.get(Uri.parse(location));
      }
    }

    final respJson = jsonDecode(response.body);
    if (respJson['success'] != true) {
      throw Exception(respJson['message'] ?? 'Gagal upload file ke Google Drive');
    }

    // Ambil URL dari respJson['data']['file_url'] atau respJson['file_url']
    String? fileUrl;
    if (respJson['data'] is Map && respJson['data']['file_url'] != null) {
      fileUrl = respJson['data']['file_url'];
    } else if (respJson['file_url'] != null) {
      fileUrl = respJson['file_url'];
    }

    if (fileUrl == null) {
      throw Exception('Tautan file dari Google Drive tidak ditemukan.');
    }

    // Simpan riwayat chat ke Supabase
    await _client.from('direct_messages').insert({
      'room_id': roomId,
      'sender_npm': senderNpm,
      'sender_name': senderName,
      'receiver_npm': receiverNpm,
      'receiver_name': receiverName,
      'attachment_url': fileUrl,
      'attachment_type': isImage ? 'image' : 'file',
      'content': isImage ? 'Mengirim gambar' : fileName,
      'created_at': DateTime.now().toIso8601String(),
    });
  }
}

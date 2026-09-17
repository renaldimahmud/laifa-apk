import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CallSession {
  final String id;
  final String channelId;
  final String callerNpm;
  final String callerName;
  final String receiverNpm;
  final String receiverName;
  final String status;
  final DateTime createdAt;

  CallSession({
    required this.id,
    required this.channelId,
    required this.callerNpm,
    required this.callerName,
    required this.receiverNpm,
    required this.receiverName,
    required this.status,
    required this.createdAt,
  });

  factory CallSession.fromMap(Map<String, dynamic> map) {
    return CallSession(
      id: map['id']?.toString() ?? '',
      channelId: map['channel_id'] ?? '',
      callerNpm: map['caller_npm'] ?? '',
      callerName: map['caller_name'] ?? '',
      receiverNpm: map['receiver_npm'] ?? '',
      receiverName: map['receiver_name'] ?? '',
      status: map['status'] ?? 'ringing',
      createdAt: DateTime.tryParse(map['created_at'] ?? '') ?? DateTime.now(),
    );
  }
}

class CallService {
  static final SupabaseClient _client = Supabase.instance.client;

  // Mulai sesi panggilan baru
  static Future<CallSession?> startCall({
    required String callerNpm,
    required String callerName,
    required String receiverNpm,
    required String receiverName,
  }) async {
    try {
      final channelId = 'call_${callerNpm.trim()}_${DateTime.now().millisecondsSinceEpoch}';
      final res = await _client.from('call_sessions').insert({
        'channel_id': channelId,
        'caller_npm': callerNpm.trim(),
        'caller_name': callerName.trim(),
        'receiver_npm': receiverNpm.trim(),
        'receiver_name': receiverName.trim(),
        'status': 'ringing',
      }).select().single();

      return CallSession.fromMap(res);
    } catch (e) {
      debugPrint('Error startCall: $e');
      return null;
    }
  }

  // Update status panggilan (accepted, rejected, ended)
  static Future<void> updateStatus(String callId, String status) async {
    try {
      final updateData = <String, dynamic>{'status': status};
      if (status == 'ended' || status == 'rejected') {
        updateData['ended_at'] = DateTime.now().toIso8601String();
      }
      await _client.from('call_sessions').update(updateData).eq('id', callId);
    } catch (e) {
      debugPrint('Error updateStatus: $e');
    }
  }

  // Stream status sesi panggilan tertentu (untuk deteksi diangkat / ditutup)
  static Stream<CallSession?> streamCallSession(String callId) {
    return _client
        .from('call_sessions')
        .stream(primaryKey: ['id'])
        .eq('id', callId)
        .map((list) => list.isNotEmpty ? CallSession.fromMap(list.first) : null);
  }

  // Stream mendengarkan panggilan masuk untuk penerima tertentu
  static Stream<List<CallSession>> streamIncomingCalls(String myNpm) {
    return _client
        .from('call_sessions')
        .stream(primaryKey: ['id'])
        .eq('receiver_npm', myNpm.trim())
        .order('created_at', ascending: false)
        .map((list) => list
            .map((item) => CallSession.fromMap(item))
            .where((s) => s.status == 'ringing')
            .toList());
  }
}

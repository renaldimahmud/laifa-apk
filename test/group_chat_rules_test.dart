// Mengunci aturan dasar obrolan grup.
//
// Dua hal yang dijaga di sini:
//
// 1. Pembeda ruang grup vs ruang 1:1. Ruang 1:1 selalu berbentuk
//    '<npm>_<npm>' (dua User ID yang diurutkan), sedangkan ruang grup selalu
//    berawalan 'group_'. Kalau pembedanya meleset, pesan grup akan dianggap
//    pesan pribadi — atau sebaliknya, dan daftar obrolan menampilkan baris
//    yang salah tanpa galat apa pun.
//
// 2. Hitungan pesan grup yang belum dibaca. Pesan grup TIDAK memakai kolom
//    `is_read` (satu boolean pada baris bersama tidak bisa mewakili status
//    baca banyak anggota), melainkan `last_read_at` per anggota. Salah
//    membandingkan waktunya berarti lencana merah yang salah angka.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/services/chat_group_service.dart';
import 'package:perpus_stielm/services/chat_service.dart';

/// Baris pesan grup: `receiver_npm` sengaja null.
Map<String, dynamic> groupMessage({
  required String sender,
  required DateTime at,
  String room = 'group_abc',
}) =>
    {
      'room_id': room,
      'sender_npm': sender,
      'receiver_npm': null,
      'created_at': at.toUtc().toIso8601String(),
    };

/// Baris pesan 1:1: ada penerimanya.
Map<String, dynamic> directMessage({
  required String sender,
  required String receiver,
  required DateTime at,
}) =>
    {
      'room_id': '2501040_3000',
      'sender_npm': sender,
      'receiver_npm': receiver,
      'created_at': at.toUtc().toIso8601String(),
    };

void main() {
  group('Pembeda ruang grup', () {
    test('room_id berawalan group_ adalah ruang grup', () {
      expect(ChatGroupService.isGroupRoom('group_abc123'), isTrue);
      expect(ChatGroupService.isGroupRoom('group_'), isTrue);
    });

    test('room_id 1:1 bukan ruang grup', () {
      // Bentuk inilah yang dihasilkan ChatService.getRoomId.
      expect(ChatGroupService.isGroupRoom('2501040_3000'), isFalse);
      expect(ChatGroupService.isGroupRoom('admin_2501040'), isFalse);
      expect(ChatGroupService.isGroupRoom(''), isFalse);
    });
  });

  group('Hitungan pesan grup belum dibaca', () {
    final sekarang = DateTime.utc(2026, 10, 11, 12, 0);

    test('tanpa pesan sama sekali', () {
      expect(
        ChatService.groupUnreadCount(const [], myNpm: '2501040', lastReadAt: sekarang),
        0,
      );
    });

    test('pesan orang lain sesudah waktu baca terakhir dihitung', () {
      final pesan = [
        groupMessage(sender: '3000', at: sekarang.add(const Duration(minutes: 5))),
        groupMessage(sender: '2068', at: sekarang.add(const Duration(minutes: 9))),
      ];
      expect(
        ChatService.groupUnreadCount(pesan, myNpm: '2501040', lastReadAt: sekarang),
        2,
      );
    });

    test('pesan orang lain sebelum waktu baca terakhir tidak dihitung', () {
      final pesan = [
        groupMessage(sender: '3000', at: sekarang.subtract(const Duration(minutes: 5))),
      ];
      expect(
        ChatService.groupUnreadCount(pesan, myNpm: '2501040', lastReadAt: sekarang),
        0,
      );
    });

    test('kiriman sendiri tidak pernah dihitung', () {
      final pesan = [
        groupMessage(sender: '2501040', at: sekarang.add(const Duration(minutes: 5))),
      ];
      expect(
        ChatService.groupUnreadCount(pesan, myNpm: '2501040', lastReadAt: sekarang),
        0,
      );
    });

    test('pesan 1:1 tidak ikut terhitung sebagai pesan grup', () {
      final pesan = [
        directMessage(
          sender: '3000',
          receiver: '2501040',
          at: sekarang.add(const Duration(minutes: 5)),
        ),
      ];
      expect(
        ChatService.groupUnreadCount(pesan, myNpm: '2501040', lastReadAt: sekarang),
        0,
      );
    });

    test('belum pernah membaca sama sekali: semua pesan orang lain dihitung', () {
      final pesan = [
        groupMessage(sender: '3000', at: sekarang.subtract(const Duration(days: 3))),
      ];
      expect(
        ChatService.groupUnreadCount(pesan, myNpm: '2501040', lastReadAt: null),
        1,
      );
    });
  });
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_group.dart';
import 'chat_service.dart';

/// Data lapisan grup obrolan.
///
/// Semua nama & foto anggota digabung dari `chat_profiles` dan `members` di
/// sini, bukan disimpan ulang di `chat_group_members`. Sengaja TIDAK dipasang
/// foreign key ke `chat_profiles`: calon anggota yang belum pernah membuka tab
/// obrolan belum punya baris di sana, dan orang seperti itu tetap harus bisa
/// dimasukkan ke grup.
class ChatGroupService {
  static final SupabaseClient _client = Supabase.instance.client;

  /// Satu-satunya bucket yang dipakai aplikasi (lihat ChatService).
  static const String _bucket = 'campus-media';

  /// Awalan room_id grup. Ruang 1:1 selalu berbentuk '<npm>_<npm>', jadi
  /// awalan ini tidak bisa bertabrakan.
  static const String groupRoomPrefix = 'group_';

  /// Apakah [roomId] menunjuk ke sebuah ruang grup?
  ///
  /// Fungsi murni — dipakai chat list dan lencana untuk memisahkan pesan grup
  /// dari pesan 1:1, dan dikunci unit test.
  static bool isGroupRoom(String roomId) =>
      roomId.trim().startsWith(groupRoomPrefix);

  // ================= BACA =================

  /// Semua grup yang diikuti [myNpm], terbaru dulu.
  static Future<List<ChatGroup>> getMyGroups(String myNpm) async {
    final cleanNpm = myNpm.trim();
    if (cleanNpm.isEmpty) return [];

    try {
      final mine = await _client
          .from('chat_group_members')
          .select('room_id, role, last_read_at')
          .eq('npm', cleanNpm);
      if ((mine as List).isEmpty) return [];

      final rooms = mine.map((e) => e['room_id'].toString()).toList();

      final groupRows = await _client
          .from('chat_groups')
          .select()
          .inFilter('room_id', rooms);

      // Jumlah anggota dihitung dari baris keanggotaan yang sama, jadi tidak
      // perlu kueri hitung terpisah per grup.
      final allMemberRows = await _client
          .from('chat_group_members')
          .select('room_id')
          .inFilter('room_id', rooms);

      final counts = <String, int>{};
      for (final row in (allMemberRows as List)) {
        final id = row['room_id'].toString();
        counts[id] = (counts[id] ?? 0) + 1;
      }

      final memberships = <String, Map<String, dynamic>>{
        for (final row in (mine as List))
          row['room_id'].toString(): Map<String, dynamic>.from(row as Map),
      };

      final groups = (groupRows as List).map((row) {
        final map = Map<String, dynamic>.from(row as Map);
        final roomId = map['room_id'].toString();
        return ChatGroup.fromMap(
          map,
          membership: memberships[roomId],
          memberCount: counts[roomId] ?? 0,
        );
      }).toList();

      groups.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return groups;
    } catch (e) {
      debugPrint('ChatGroupService.getMyGroups error: $e');
      return [];
    }
  }

  /// Anggota satu grup, admin lebih dulu lalu urut nama.
  static Future<List<ChatGroupMember>> getGroupMembers(String roomId) async {
    if (roomId.trim().isEmpty) return [];

    try {
      final rows = await _client
          .from('chat_group_members')
          .select('npm, role, joined_at')
          .eq('room_id', roomId.trim());
      if ((rows as List).isEmpty) return [];

      final npms = rows.map((e) => e['npm'].toString()).toList();

      // Nama & peran kampus dari registry kontak. Foto TIDAK diambil dari sini
      // (tabel itu memang tidak menyimpan avatar) melainkan dari peta yang
      // sudah diisi ChatService.syncAllAvatars.
      final profiles = <String, Map<String, dynamic>>{};
      try {
        final res = await _client
            .from('chat_profiles')
            .select('npm, name, role')
            .inFilter('npm', npms);
        for (final row in (res as List)) {
          profiles[row['npm'].toString()] = Map<String, dynamic>.from(row as Map);
        }
      } catch (e) {
        debugPrint('ChatGroupService.getGroupMembers profil error: $e');
      }

      final members = rows.map((row) {
        final map = Map<String, dynamic>.from(row as Map);
        final npm = map['npm'].toString();
        final profile = profiles[npm];
        return ChatGroup.memberFromMap(
          map,
          name: profile?['name']?.toString(),
          userRole: profile?['role']?.toString(),
          photoUrl: ChatService.getAvatar(npm),
        );
      }).toList();

      members.sort((a, b) {
        if (a.isAdmin != b.isAdmin) return a.isAdmin ? -1 : 1;
        return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
      });
      return members;
    } catch (e) {
      debugPrint('ChatGroupService.getGroupMembers error: $e');
      return [];
    }
  }

  // ================= TULIS =================

  /// Membuat grup baru dan mengembalikannya. Pembuat otomatis jadi admin.
  ///
  /// Urutan langkahnya penting: baris grup dibuat lebih dulu supaya `room_id`
  /// dari DEFAULT database sudah ada, baru keanggotaan, baru foto (path-nya
  /// memakai room_id). Trigger keanggotaan di database hanya menyala saat
  /// pesan pertama dikirim, jadi urutan ini juga yang membuat kiriman pertama
  /// tidak ditolak.
  static Future<ChatGroup?> createGroup({
    required String name,
    required String creatorNpm,
    List<String> memberNpms = const [],
    File? photo,
  }) async {
    final cleanName = name.trim();
    final creator = creatorNpm.trim();
    if (cleanName.isEmpty || creator.isEmpty) return null;

    String? roomId;
    try {
      final created = await _client
          .from('chat_groups')
          .insert({'name': cleanName, 'created_by': creator})
          .select()
          .single();

      roomId = created['room_id'].toString();

      // Duplikat dibuang, dan pembuat tidak ikut ditulis dua kali.
      final others = memberNpms
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && e != creator)
          .toSet()
          .toList();

      await _client.from('chat_group_members').insert([
        {'room_id': roomId, 'npm': creator, 'role': 'admin'},
        for (final npm in others)
          {'room_id': roomId, 'npm': npm, 'role': 'member'},
      ]);

      String? photoUrl;
      if (photo != null) {
        photoUrl = await updateGroupPhoto(roomId, photo);
      }

      return ChatGroup(
        roomId: roomId,
        name: cleanName,
        photoUrl: photoUrl,
        createdBy: creator,
        createdAt: DateTime.now(),
        role: 'admin',
        lastReadAt: DateTime.now(),
        memberCount: others.length + 1,
      );
    } catch (e) {
      debugPrint('ChatGroupService.createGroup error: $e');
      // Jangan tinggalkan grup setengah jadi tanpa anggota: grup seperti itu
      // tak terlihat oleh siapa pun dan hanya menumpuk di database.
      if (roomId != null) {
        try {
          await _client.from('chat_groups').delete().eq('room_id', roomId);
        } catch (_) {}
      }
      return null;
    }
  }

  static Future<bool> updateGroupName(String roomId, String name) async {
    final cleanName = name.trim();
    if (roomId.trim().isEmpty || cleanName.isEmpty) return false;
    try {
      await _client
          .from('chat_groups')
          .update({'name': cleanName})
          .eq('room_id', roomId.trim());
      return true;
    } catch (e) {
      debugPrint('ChatGroupService.updateGroupName error: $e');
      return false;
    }
  }

  /// Mengunggah foto grup dan menyimpan URL-nya. Mengembalikan URL baru.
  static Future<String?> updateGroupPhoto(String roomId, File photo) async {
    final cleanRoom = roomId.trim();
    if (cleanRoom.isEmpty) return null;
    try {
      final lower = photo.path.toLowerCase();
      final ext = lower.contains('.') ? lower.split('.').last : 'jpg';
      // Nama bertimestamp supaya unggahan berikutnya tidak menimpa yang lama
      // (dan tidak kena galat "already exists").
      final storagePath =
          'chat_groups/$cleanRoom/${DateTime.now().millisecondsSinceEpoch}.$ext';

      await _client.storage.from(_bucket).upload(storagePath, photo);
      final url = _client.storage.from(_bucket).getPublicUrl(storagePath);

      await _client
          .from('chat_groups')
          .update({'photo_url': url}).eq('room_id', cleanRoom);
      return url;
    } catch (e) {
      debugPrint('ChatGroupService.updateGroupPhoto error: $e');
      return null;
    }
  }

  /// Menambah anggota. Aman dipanggil dengan orang yang sudah jadi anggota.
  static Future<bool> addGroupMembers(String roomId, List<String> npms) async {
    final cleanRoom = roomId.trim();
    if (cleanRoom.isEmpty) return false;

    final clean = npms.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList();
    if (clean.isEmpty) return true;

    try {
      // upsert, bukan insert: PK-nya (room_id, npm), jadi anggota yang sudah
      // ada cukup dilewati alih-alih menggagalkan seluruh penambahan.
      await _client.from('chat_group_members').upsert([
        for (final npm in clean)
          {'room_id': cleanRoom, 'npm': npm, 'role': 'member'},
      ], onConflict: 'room_id,npm');
      return true;
    } catch (e) {
      debugPrint('ChatGroupService.addGroupMembers error: $e');
      return false;
    }
  }

  static Future<bool> removeGroupMember(String roomId, String npm) async {
    final cleanRoom = roomId.trim();
    final cleanNpm = npm.trim();
    if (cleanRoom.isEmpty || cleanNpm.isEmpty) return false;
    try {
      await _client
          .from('chat_group_members')
          .delete()
          .eq('room_id', cleanRoom)
          .eq('npm', cleanNpm);
      return true;
    } catch (e) {
      debugPrint('ChatGroupService.removeGroupMember error: $e');
      return false;
    }
  }

  /// Keluar dari grup. Sama dengan mengeluarkan diri sendiri — dibedakan
  /// namanya hanya supaya maksud pemanggilnya jelas.
  static Future<bool> leaveGroup(String roomId, String npm) =>
      removeGroupMember(roomId, npm);

  static Future<bool> setGroupAdmin(String roomId, String npm, bool isAdmin) async {
    final cleanRoom = roomId.trim();
    final cleanNpm = npm.trim();
    if (cleanRoom.isEmpty || cleanNpm.isEmpty) return false;
    try {
      await _client
          .from('chat_group_members')
          .update({'role': isAdmin ? 'admin' : 'member'})
          .eq('room_id', cleanRoom)
          .eq('npm', cleanNpm);
      return true;
    } catch (e) {
      debugPrint('ChatGroupService.setGroupAdmin error: $e');
      return false;
    }
  }
}

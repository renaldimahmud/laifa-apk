
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_group.dart';
import '../utils/image_pick.dart';
import 'chat_service.dart';

/// Data lapisan grup obrolan.
///
/// DUA KUNCI YANG BERBEDA, dan bedanya penting:
///
///  - **groupId** — uuid grup. Kunci tabel `chat_groups.id`, dan nilai kolom
///    `chat_group_members.room_id`. Semua metode di kelas ini memakai ini.
///  - **roomId** — 'group_' + groupId. Nilai kolom `chat_messages.room_id`,
///    yang harus bisa dibedakan dari ruang 1:1 berbentuk '<npm>_<npm>'.
///
/// Jadi: keanggotaan, nama, foto, dan status baca memakai [groupId]; pesan
/// memakai [roomId]. Jangan menukar keduanya.
///
/// Nama & foto anggota digabung dari `chat_profiles` dan `members` di sini,
/// bukan disimpan ulang di `chat_group_members`. Sengaja TIDAK dipasang
/// foreign key ke `chat_profiles`: calon anggota yang belum pernah membuka tab
/// obrolan belum punya baris di sana, dan orang seperti itu tetap harus bisa
/// dimasukkan ke grup.
class ChatGroupService {
  static final SupabaseClient _client = Supabase.instance.client;

  /// Satu-satunya bucket yang dipakai aplikasi (lihat ChatService).
  static const String _bucket = 'campus-media';

  /// Awalan kunci ruang grup. Bentuk lengkapnya ada di model — dipakai ulang
  /// dari sana supaya tidak ada dua definisi yang bisa menyimpang.
  static const String groupRoomPrefix = kGroupRoomPrefix;

  /// Apakah [roomId] menunjuk ke sebuah ruang grup di `chat_messages`?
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

      // Di tabel ini `room_id` berisi uuid grup, jadi ia menunjuk ke
      // `chat_groups.id` — bukan ke kunci ruang obrolannya.
      final groupIds = mine.map((e) => e['room_id'].toString()).toList();

      final groupRows = await _client
          .from('chat_groups')
          .select()
          .inFilter('id', groupIds);

      // Jumlah anggota dihitung dari baris keanggotaan yang sama, jadi tidak
      // perlu kueri hitung terpisah per grup.
      final allMemberRows = await _client
          .from('chat_group_members')
          .select('room_id')
          .inFilter('room_id', groupIds);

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
        final groupId = map['id'].toString();
        return ChatGroup.fromMap(
          map,
          membership: memberships[groupId],
          memberCount: counts[groupId] ?? 0,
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
  ///
  /// [groupId] adalah uuid grup, bukan kunci ruang obrolannya.
  static Future<List<ChatGroupMember>> getGroupMembers(String groupId) async {
    if (groupId.trim().isEmpty) return [];

    try {
      final rows = await _client
          .from('chat_group_members')
          .select('npm, role, joined_at')
          .eq('room_id', groupId.trim());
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
  /// Urutan langkahnya penting: baris grup dibuat lebih dulu supaya `id` dari
  /// DEFAULT database sudah ada, baru keanggotaan, baru foto (path-nya memakai
  /// id itu). Trigger keanggotaan di database hanya menyala saat pesan pertama
  /// dikirim, jadi urutan ini juga yang membuat kiriman pertama tidak ditolak.
  static Future<ChatGroup?> createGroup({
    required String name,
    required String creatorNpm,
    List<String> memberNpms = const [],
    Uint8List? photo,
    String photoName = 'grup.jpg',
  }) async {
    final cleanName = name.trim();
    final creator = creatorNpm.trim();
    if (cleanName.isEmpty || creator.isEmpty) return null;

    String? groupId;
    try {
      // `id` sengaja tidak disebut: kolomnya punya nilai bawaan uuid di
      // database, dan nilai itulah yang kita baca kembali di sini.
      final created = await _client
          .from('chat_groups')
          .insert({'name': cleanName, 'created_by': creator})
          .select()
          .single();

      groupId = created['id'].toString();

      // Duplikat dibuang, dan pembuat tidak ikut ditulis dua kali.
      final others = memberNpms
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && e != creator)
          .toSet()
          .toList();

      await _client.from('chat_group_members').insert([
        {'room_id': groupId, 'npm': creator, 'role': 'admin'},
        for (final npm in others)
          {'room_id': groupId, 'npm': npm, 'role': 'member'},
      ]);

      String? photoUrl;
      if (photo != null) {
        photoUrl = await updateGroupPhoto(groupId, photo, fileName: photoName);
      }

      return ChatGroup(
        id: groupId,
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
      if (groupId != null) {
        try {
          await _client.from('chat_groups').delete().eq('id', groupId);
        } catch (_) {}
      }
      return null;
    }
  }

  static Future<bool> updateGroupName(String groupId, String name) async {
    final cleanName = name.trim();
    if (groupId.trim().isEmpty || cleanName.isEmpty) return false;
    try {
      await _client
          .from('chat_groups')
          .update({'name': cleanName})
          .eq('id', groupId.trim());
      return true;
    } catch (e) {
      debugPrint('ChatGroupService.updateGroupName error: $e');
      return false;
    }
  }

  /// Mengunggah foto grup dan menyimpan URL-nya. Mengembalikan URL baru.
  ///
  /// Menerima byte, bukan `File` — `File` berasal dari `dart:io` yang tidak
  /// berfungsi di web, sehingga foto grup dulu tidak bisa dipasang dari PWA.
  static Future<String?> updateGroupPhoto(
    String groupId,
    Uint8List bytes, {
    String fileName = 'grup.jpg',
  }) async {
    final cleanId = groupId.trim();
    if (cleanId.isEmpty) return null;
    try {
      final ext = imageExtension(fileName);
      // Nama bertimestamp supaya unggahan berikutnya tidak menimpa yang lama
      // (dan tidak kena galat "already exists").
      final storagePath =
          'chat_groups/$cleanId/${DateTime.now().millisecondsSinceEpoch}.$ext';

      await _client.storage.from(_bucket).uploadBinary(storagePath, bytes);
      final url = _client.storage.from(_bucket).getPublicUrl(storagePath);

      await _client
          .from('chat_groups')
          .update({'photo_url': url}).eq('id', cleanId);
      return url;
    } catch (e) {
      debugPrint('ChatGroupService.updateGroupPhoto error: $e');
      return null;
    }
  }

  /// Menambah anggota. Aman dipanggil dengan orang yang sudah jadi anggota.
  static Future<bool> addGroupMembers(String groupId, List<String> npms) async {
    final cleanId = groupId.trim();
    if (cleanId.isEmpty) return false;

    final clean = npms.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList();
    if (clean.isEmpty) return true;

    try {
      // upsert, bukan insert: ada indeks unik (room_id, npm), jadi anggota yang
      // sudah ada cukup dilewati alih-alih menggagalkan seluruh penambahan.
      await _client.from('chat_group_members').upsert([
        for (final npm in clean)
          {'room_id': cleanId, 'npm': npm, 'role': 'member'},
      ], onConflict: 'room_id,npm');
      return true;
    } catch (e) {
      debugPrint('ChatGroupService.addGroupMembers error: $e');
      return false;
    }
  }

  static Future<bool> removeGroupMember(String groupId, String npm) async {
    final cleanId = groupId.trim();
    final cleanNpm = npm.trim();
    if (cleanId.isEmpty || cleanNpm.isEmpty) return false;
    try {
      await _client
          .from('chat_group_members')
          .delete()
          .eq('room_id', cleanId)
          .eq('npm', cleanNpm);
      return true;
    } catch (e) {
      debugPrint('ChatGroupService.removeGroupMember error: $e');
      return false;
    }
  }

  /// Keluar dari grup. Sama dengan mengeluarkan diri sendiri — dibedakan
  /// namanya hanya supaya maksud pemanggilnya jelas.
  static Future<bool> leaveGroup(String groupId, String npm) =>
      removeGroupMember(groupId, npm);

  static Future<bool> setGroupAdmin(String groupId, String npm, bool isAdmin) async {
    final cleanId = groupId.trim();
    final cleanNpm = npm.trim();
    if (cleanId.isEmpty || cleanNpm.isEmpty) return false;
    try {
      await _client
          .from('chat_group_members')
          .update({'role': isAdmin ? 'admin' : 'member'})
          .eq('room_id', cleanId)
          .eq('npm', cleanNpm);
      return true;
    } catch (e) {
      debugPrint('ChatGroupService.setGroupAdmin error: $e');
      return false;
    }
  }
}

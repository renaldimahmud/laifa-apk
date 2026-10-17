import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Identitas admin — satu-satunya tempat string ini ditulis.
///
/// Sama persis dengan yang dipakai `admin_dashboard.dart` saat membuka
/// FeedScreen untuk keperluan moderasi. Kalau nilainya berubah di satu tempat
/// saja, jejak audit akan mencatat pelaku yang berbeda dari yang tampil di
/// layar.
const String kAdminId = 'admin_master';
const String kAdminName = 'Admin Perpustakaan';
const String kAdminRole = 'Admin';

/// Tindakan moderasi admin atas konten PUBLIK.
///
/// Sengaja TIDAK menyentuh obrolan sama sekali — tidak ada metode apa pun di
/// sini yang membaca atau menulis `chat_messages`, `chat_groups`, maupun
/// `chat_group_members`. Sesuai keputusan pengelola, admin tidak masuk ke
/// obrolan grup maupun percakapan pribadi.
///
/// Catatan keamanan: aplikasi ini memakai anon key tanpa Supabase Auth. Seluruh
/// penjagaan "hanya admin" ada di sisi aplikasi, dan siapa pun yang memegang
/// anon key bisa memanggil titik-titik ini. Yang benar-benar dijamin database
/// hanyalah bahwa catatan moderasi tidak dapat diubah atau dihapus.
class AdminModerationService {
  static final SupabaseClient _client = Supabase.instance.client;

  // ================= CATATAN MODERASI =================

  /// Menulis catatan moderasi TANPA menunggu hasilnya.
  ///
  /// Kegagalan mencatat tidak boleh menahan atau membatalkan tindakan
  /// moderasinya — sebab itu pemanggilnya sengaja tidak menunggu, dan galatnya
  /// hanya dicatat di log debug.
  ///
  /// Selalu panggil SETELAH aksi utamanya berhasil, jangan sebelumnya: catatan
  /// yang mendahului aksinya akan menyesatkan kalau aksinya ternyata gagal.
  static void logFireAndForget({
    required String action,
    required String targetType,
    String? targetId,
    String? targetLabel,
    Map<String, dynamic>? detail,
  }) {
    unawaited(_writeLog(
      action: action,
      targetType: targetType,
      targetId: targetId,
      targetLabel: targetLabel,
      detail: detail,
    ));
  }

  static Future<void> _writeLog({
    required String action,
    required String targetType,
    String? targetId,
    String? targetLabel,
    Map<String, dynamic>? detail,
  }) async {
    try {
      await _client.from('moderation_log').insert({
        'actor_id': kAdminId,
        'actor_name': kAdminName,
        'action': action,
        'target_type': targetType,
        'target_id': targetId,
        'target_label': targetLabel,
        'detail': detail ?? const <String, dynamic>{},
      });
    } catch (e) {
      debugPrint('moderation_log gagal ditulis (diabaikan): $e');
    }
  }

  /// Catatan moderasi terbaru lebih dulu.
  static Future<List<Map<String, dynamic>>> fetchLog({int limit = 100}) async {
    try {
      final res = await _client
          .from('moderation_log')
          .select()
          .order('created_at', ascending: false)
          .limit(limit);
      return List<Map<String, dynamic>>.from(res);
    } catch (e) {
      debugPrint('Gagal memuat catatan moderasi: $e');
      return [];
    }
  }

  /// Banyaknya tindakan moderasi yang tercatat. Dipakai kartu di dashboard.
  ///
  /// Memakai hitungan `exact` sehingga PostgREST hanya mengirim jumlahnya —
  /// isi catatannya tidak ikut terunduh.
  static Future<int> countLog() async {
    try {
      return await _client.from('moderation_log').count(CountOption.exact);
    } catch (e) {
      debugPrint('Gagal menghitung catatan moderasi: $e');
      return 0;
    }
  }

  /// Label yang bisa dibaca manusia untuk sebuah `action`.
  static String actionLabel(String action) {
    switch (action) {
      case 'edit_post':
        return 'Menyunting kiriman';
      case 'delete_post':
        return 'Menghapus kiriman';
      case 'pin_post':
        return 'Menyematkan kiriman';
      case 'unpin_post':
        return 'Melepas sematan';
      case 'edit_comment':
        return 'Menyunting komentar';
      case 'delete_comment':
        return 'Menghapus komentar';
      case 'suspend_member':
        return 'Menonaktifkan akun';
      case 'unsuspend_member':
        return 'Mengaktifkan akun kembali';
      case 'create_member':
        return 'Menambah anggota';
      case 'update_member':
        return 'Memperbaiki data anggota';
      case 'delete_member':
        return 'Menghapus anggota';
      case 'import_members':
        return 'Mengimpor anggota dari berkas';
      default:
        return action;
    }
  }

  // ================= PENANGGUHAN AKUN =================

  /// Mengubah kolom `members.status`.
  ///
  /// `'Nonaktif'` ditolak saat login — lihat pemeriksaan status di
  /// `auth_service.dart`, sehingga menangguhkan akun benar-benar menghalangi
  /// pemiliknya masuk.
  static Future<bool> setMemberActive(String npm, {required bool active}) async {
    final clean = npm.trim();
    if (clean.isEmpty) return false;
    try {
      await _client
          .from('members')
          .update({'status': active ? 'Aktif' : 'Nonaktif'})
          .eq('npm', clean);
      return true;
    } catch (e) {
      debugPrint('Gagal mengubah status anggota: $e');
      return false;
    }
  }

  /// Pencarian anggota untuk layar penangguhan.
  static Future<List<Map<String, dynamic>>> searchMembers(String query) async {
    final q = query.trim();
    try {
      var builder = _client.from('members').select('npm, nama, role, status, prodi');
      final res = q.isEmpty
          ? await builder.order('nama', ascending: true).limit(30)
          : await builder
              .or('nama.ilike.%$q%,npm.ilike.%$q%')
              .order('nama', ascending: true)
              .limit(30);
      return List<Map<String, dynamic>>.from(res);
    } catch (e) {
      debugPrint('Gagal mencari anggota: $e');
      return [];
    }
  }
}

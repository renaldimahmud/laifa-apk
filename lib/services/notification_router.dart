import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_group.dart';
import '../screens/chat_room_screen.dart';
import '../screens/feed_screen.dart' show FullCommentSheet;
import '../screens/softskill/softskill_screen.dart';
import 'chat_group_service.dart';

/// Ke mana sebuah notifikasi membawa pemakainya — murni, tanpa jaringan maupun
/// navigasi, supaya bisa dikunci unit test (lihat
/// test/notification_router_test.dart).
class TujuanNotifikasi {
  /// Salah satu dari [NotificationRouter.kJenisObrolan], [kJenisGrup],
  /// [kJenisKomentar].
  final String jenis;

  /// Sasaran ketukannya: npm lawan bicara, kunci ruang grup, atau id kiriman.
  final String sasaran;

  /// Nama yang ditampilkan sebelum data terbaru dari server tiba.
  final String nama;

  /// Id baris `notifications` yang perlu ditandai sudah dibaca, atau ''.
  final String notifId;

  const TujuanNotifikasi({
    required this.jenis,
    required this.sasaran,
    this.nama = '',
    this.notifId = '',
  });
}

/// Menentukan ke mana balon notifikasi membawa pemakainya saat diketuk.
///
/// Tanpa ini, mengetuk notifikasi hanya membuka aplikasi di layar terakhir yang
/// tersisa: pemakainya masih harus mencari sendiri ruang obrolannya, padahal
/// notifikasi itu muncul justru supaya balasannya bisa langsung ditulis. Ini
/// perilaku yang sama dengan WhatsApp dan Facebook — dan sama pula untuk
/// komentar: yang dibuka adalah kolom komentar kiriman yang dimaksud.
///
/// Layar dibuka lewat [navigatorKey] karena callback notifikasi hidup di dalam
/// layanan, jauh dari pohon widget tempat sebuah `BuildContext` bisa dipinjam.
class NotificationRouter {
  /// Dipasang di `MaterialApp` (lihat lib/main.dart).
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// Payload yang diketuk saat aplikasi belum siap dibuka layar.
  ///
  /// Terjadi kalau aplikasi dibuka DARI keadaan mati: callback notifikasi
  /// berjalan sebelum navigatornya ada. Kalau langsung dipaksa, layarnya
  /// tertimpa layar beranda yang menyusul — persis kelakuan lama yang ingin
  /// dibuang. Karena itu payload-nya ditahan sampai [prosesTertunda] dipanggil
  /// dari layar utama, saat aplikasi benar-benar siap menerima layar baru.
  static TujuanNotifikasi? _tertunda;

  static const String kJenisObrolan = 'obrolan';
  static const String kJenisGrup = 'grup';
  static const String kJenisKomentar = 'komentar';
  static const String kJenisSoftskill = 'softskill';

  /// Payload obrolan pribadi — membuka ruang obrolan dengan [npm].
  static String payloadObrolan({required String npm, required String nama}) =>
      jsonEncode({'jenis': kJenisObrolan, 'npm': npm, 'nama': nama});

  /// Payload obrolan grup — membuka ruang grup [roomId] ('group_<uuid>').
  static String payloadGrup({required String roomId, required String nama}) =>
      jsonEncode({'jenis': kJenisGrup, 'room': roomId, 'nama': nama});

  /// Payload komentar/mention — membuka kolom komentar kiriman [postId].
  ///
  /// [notifId] ikut dibawa supaya notifikasinya ditandai sudah dibaca begitu
  /// diketuk, sama seperti yang dilakukan daftar notifikasi di dalam aplikasi.
  static String payloadKomentar({required String postId, Object? notifId}) =>
      jsonEncode({
        'jenis': kJenisKomentar,
        'post': postId,
        'notif': notifId?.toString() ?? '',
      });

  /// Payload hasil review softskill — membuka dashboard Poin Softskill.
  static String payloadSoftskill({Object? notifId}) => jsonEncode({
        'jenis': kJenisSoftskill,
        'notif': notifId?.toString() ?? '',
      });

  /// Membaca payload menjadi tujuan yang bisa dijalankan.
  ///
  /// Mengembalikan null untuk payload yang tidak dikenali DAN untuk payload
  /// yang sasarannya kosong: notifikasi tanpa tujuan bukan alasan menampilkan
  /// layar kosong yang membingungkan.
  static TujuanNotifikasi? uraiTujuan(String? payload) {
    if (payload == null || payload.trim().isEmpty) return null;

    Map<String, dynamic> data;
    try {
      final hasil = jsonDecode(payload);
      if (hasil is! Map) return null;
      data = Map<String, dynamic>.from(hasil);
    } catch (e) {
      debugPrint('Payload notifikasi tidak terbaca: $e');
      return null;
    }

    String baca(String kunci) => (data[kunci] ?? '').toString().trim();

    switch (baca('jenis')) {
      case kJenisObrolan:
        final npm = baca('npm');
        if (npm.isEmpty) return null;
        return TujuanNotifikasi(
          jenis: kJenisObrolan,
          sasaran: npm,
          nama: baca('nama'),
        );
      case kJenisGrup:
        final room = baca('room');
        if (room.isEmpty) return null;
        return TujuanNotifikasi(
          jenis: kJenisGrup,
          sasaran: room,
          nama: baca('nama'),
        );
      case kJenisKomentar:
        final post = baca('post');
        if (post.isEmpty) return null;
        return TujuanNotifikasi(
          jenis: kJenisKomentar,
          sasaran: post,
          notifId: baca('notif'),
        );
      case kJenisSoftskill:
        return TujuanNotifikasi(
          jenis: kJenisSoftskill,
          sasaran: '',
          notifId: baca('notif'),
        );
    }
    return null;
  }

  /// Titik masuk dari callback notifikasi Android.
  static Future<void> buka(String? payload) async {
    final tujuan = uraiTujuan(payload);
    if (tujuan == null) return;

    if (navigatorKey.currentState == null) {
      _tertunda = tujuan;
      return;
    }
    await _jalankan(tujuan);
  }

  /// Dipanggil layar utama setelah aplikasi siap menerima layar baru.
  static Future<void> prosesTertunda() async {
    final tujuan = _tertunda;
    if (tujuan == null) return;
    _tertunda = null;
    await _jalankan(tujuan);
  }

  static Future<void> _jalankan(TujuanNotifikasi tujuan) async {
    final navigator = navigatorKey.currentState;
    if (navigator == null) {
      // Belum siap juga — ditahan lagi, bukan dibuang.
      _tertunda = tujuan;
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final myNpm = (prefs.getString('user_npm') ?? '').trim();
    final myName = (prefs.getString('user_nama') ?? '').trim();
    // Belum masuk: tidak ada ruang obrolan maupun kolom komentar yang bisa
    // dibuka atas nama siapa pun. Notifikasinya dibuang diam-diam, bukan
    // menampilkan layar yang pasti gagal.
    if (myNpm.isEmpty) return;

    try {
      if (tujuan.jenis == kJenisObrolan) {
        navigator.push(MaterialPageRoute(
          builder: (_) => ChatRoomScreen(
            myNpm: myNpm,
            myName: myName,
            targetNpm: tujuan.sasaran,
            // Nama dari payload hanya cadangan: nama terbaru diambil ruang
            // obrolannya sendiri lewat ChatService.
            targetName: tujuan.nama.isNotEmpty ? tujuan.nama : 'Civitas',
          ),
        ));
        return;
      }

      if (tujuan.jenis == kJenisGrup) {
        final grup = await _grupDariRoom(tujuan.sasaran, myNpm);
        navigator.push(MaterialPageRoute(
          builder: (_) => ChatRoomScreen(
            myNpm: myNpm,
            myName: myName,
            groupRoomId: tujuan.sasaran,
            groupName:
                grup?.name ?? (tujuan.nama.isNotEmpty ? tujuan.nama : 'Grup'),
            groupPhotoUrl: grup?.photoUrl,
            groupMemberCount: grup?.memberCount ?? 0,
          ),
        ));
        return;
      }

      if (tujuan.jenis == kJenisKomentar) {
        if (tujuan.notifId.isNotEmpty) {
          // Ditandai lebih dulu, dan kegagalannya tidak menghalangi pembukaan
          // kolom komentarnya — penandaan itu hanya penanda, bukan syarat.
          unawaited(_tandaiDibaca(tujuan.notifId));
        }

        final konteks = navigatorKey.currentContext;
        // Diperiksa ulang SESUDAH await di atas: pohon widgetnya bisa sudah
        // dibongkar saat penandaan notifikasi berjalan.
        if (konteks == null || !konteks.mounted) return;
        showModalBottomSheet(
          context: konteks,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => FullCommentSheet(
            postId: tujuan.sasaran,
            currentUserId: myNpm,
            currentUserName: myName,
            currentUserRole:
                (prefs.getString('user_role') ?? 'Mahasiswa').trim(),
          ),
        );
        return;
      }

      if (tujuan.jenis == kJenisSoftskill) {
        if (tujuan.notifId.isNotEmpty) {
          unawaited(_tandaiDibaca(tujuan.notifId));
        }
        // SENGAJA tidak membuka ruang obrolan. Percakapan softskill hanya
        // berupa catatan/notifikasi di dashboard ini; chat privat tetap hanya
        // bisa dimulai dari daftar obrolan di beranda.
        //
        // Dashboard memuat ulang riwayat & poin saat dibuka, jadi angka yang
        // dilihat sudah termasuk keputusan yang baru saja dibuat.
        navigator.push(
          MaterialPageRoute(builder: (_) => const SoftskillScreen()),
        );
      }
    } catch (e) {
      debugPrint('Gagal membuka notifikasi: $e');
    }
  }

  /// Grup yang dimaksud sebuah kunci ruang obrolan, atau null bila tak terbaca.
  ///
  /// Dicari lewat daftar grup milik pemilik akun, bukan kueri `chat_groups`
  /// langsung: nama, foto, dan jumlah anggotanya sudah dikemas di sana, dan
  /// grup yang bukan miliknya memang tidak boleh dibuka.
  static Future<ChatGroup?> _grupDariRoom(String roomId, String myNpm) async {
    try {
      final uuid = groupIdFromChatRoomId(roomId);
      if (uuid == null) return null;
      final daftar = await ChatGroupService.getMyGroups(myNpm);
      for (final g in daftar) {
        if (g.id == uuid) return g;
      }
    } catch (e) {
      debugPrint('Grup notifikasi tidak terbaca: $e');
    }
    return null;
  }

  static Future<void> _tandaiDibaca(String notifId) async {
    try {
      await Supabase.instance.client
          .from('notifications')
          .update({'is_read': true}).eq('id', notifId);
    } catch (e) {
      debugPrint('Gagal menandai notifikasi dibaca: $e');
    }
  }
}

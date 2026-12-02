import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/chat_group.dart';
import 'local_notification_service.dart';
import 'notification_router.dart';

class NotificationListenerService {
  static final SupabaseClient _client = Supabase.instance.client;
  static bool _isListening = false;
  static Timer? _pollingTimer;

  static String? activeUserId;
  static String? activeUserName;

  /// Dinaikkan setiap kali notifikasi hasil review softskill baru terlihat.
  ///
  /// Dashboard Poin Softskill mendengarkan ini lalu mengambil ulang riwayat,
  /// sehingga total poin ikut bertambah tanpa perlu menutup layar. Notifikasi
  /// ini dibuat aplikasi dosen saat menyetujui; tanpa pemicu ini angka baru
  /// terlihat setelah layar dibuka ulang.
  static final ValueNotifier<int> softskillRevision = ValueNotifier<int>(0);

  // Cache ID notifikasi yang sudah dibunyikan agar tidak berulang
  static final Set<dynamic> _notifiedNotifIds = {};
  static final Set<dynamic> _notifiedChatIds = {};

  /// Memperbarui identitas pengguna aktif secara instan
  static Future<void> updateActiveUser(
      {String? userId, String? userName}) async {
    final prefs = await SharedPreferences.getInstance();
    if (userId != null && userId.trim().isNotEmpty) {
      activeUserId = userId.trim();
      await prefs.setString('active_user_id', activeUserId!);
      await prefs.setString('user_npm', activeUserId!);
    }
    if (userName != null && userName.trim().isNotEmpty) {
      activeUserName = userName.trim();
      await prefs.setString('active_user_name', activeUserName!);
    }
    debugPrint(
        '🔔 [NOTIF LISTENER] Identitas tersinkron: ID="$activeUserId", Nama="$activeUserName"');
    _checkNotifications();
  }

  /// Memulai pemantauan notifikasi
  static Future<void> startListening(
      {String? explicitUserId, String? explicitUserName}) async {
    final prefs = await SharedPreferences.getInstance();

    if (explicitUserId != null && explicitUserId.trim().isNotEmpty) {
      activeUserId = explicitUserId.trim();
      await prefs.setString('active_user_id', activeUserId!);
      await prefs.setString('user_npm', activeUserId!);
    } else {
      activeUserId = prefs.getString('active_user_id') ??
          prefs.getString('user_npm') ??
          prefs.getString('user_id') ??
          prefs.getString('npm');
    }

    if (explicitUserName != null && explicitUserName.trim().isNotEmpty) {
      activeUserName = explicitUserName.trim();
      await prefs.setString('active_user_name', activeUserName!);
    } else {
      activeUserName = prefs.getString('active_user_name') ??
          prefs.getString('user_nama') ??
          prefs.getString('nama');
    }

    debugPrint(
        '🔔 [NOTIF LISTENER] Aktif memantau untuk ID: "$activeUserId" (${activeUserName ?? "Civitas"})');

    // Selalu jalankan pemeriksaan seketika
    _checkNotifications();

    if (_isListening) return;
    _isListening = true;

    // Loop berkala setiap 4 detik
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _checkNotifications();
    });
  }

  /// Isi pesan untuk badan notifikasi.
  ///
  /// Berbagi lokasi diperiksa LEBIH DULU, dan sengaja tidak memakai `content`:
  /// pada pesan lokasi kolom itu berisi "lat,lng". Notifikasi tampil di layar
  /// kunci — terbaca siapa pun yang memegang HP-nya — dan salinannya tetap ada
  /// di riwayat notifikasi, tempat tarik-otomatis 2 jam milik fitur itu tidak
  /// menjangkau apa pun. Sama persis dengan aturan yang sudah dipakai kutipan
  /// di lib/utils/chat_reply.dart.
  ///
  /// Sisanya memakai `content` apa adanya, seperti sebelumnya.
  static String _isiNotifikasi(Map<String, dynamic> msg) {
    if ((msg['attachment_type'] ?? '').toString() == 'location') {
      return '[Lokasi]';
    }
    return (msg['content'] ??
            (msg['attachment_url'] != null
                ? '[Mengirim Lampiran]'
                : 'Mengirim pesan'))
        .toString();
  }

  /// Notifikasi hasil review softskill memakai tipe `softskill_setuju`,
  /// `softskill_revisi`, atau `softskill_tolak`.
  static bool _adalahSoftskill(String tipe) => tipe.startsWith('softskill');

  static String _judulSoftskill(String tipe, String sender) {
    if (tipe.contains('setuju')) return '✅ $sender menyetujui softskill';
    if (tipe.contains('revisi')) {
      return '📝 $sender meminta revisi softskill';
    }
    if (tipe.contains('tolak')) return '❌ $sender menolak softskill';
    if (tipe.contains('ingat')) {
      return '⏰ Pengingat softskill dari $sender';
    }
    return '📋 Hasil review softskill dari $sender';
  }

  static Future<void> _checkNotifications() async {
    final myId = (activeUserId ?? '').trim();
    if (myId.isEmpty) {
      debugPrint('🔔 [NOTIF LISTENER] Menunggu sesi login civitas...');
      return;
    }

    try {
      // 1. CEK NOTIFIKASI DI TABEL NOTIFICATIONS
      final notifRes = await _client
          .from('notifications')
          .select()
          .eq('recipient_id', myId)
          .eq('is_read', false)
          .order('id', ascending: false)
          .limit(10);

      final notifs = List<Map<String, dynamic>>.from(notifRes);

      for (final data in notifs) {
        final id = data['id'];
        if (_notifiedNotifIds.contains(id)) continue;
        _notifiedNotifIds.add(id);

        final notifType = (data['type'] ?? '').toString().trim().toLowerCase();
        final senderName =
            (data['sender_name'] ?? 'Seseorang').toString().trim();
        final commentText =
            (data['comment'] ?? data['content'] ?? data['title'] ?? '')
                .toString()
                .trim();
        final isSoftskill = _adalahSoftskill(notifType);

        final String title = isSoftskill
            ? _judulSoftskill(notifType, senderName)
            : notifType == 'mention'
                ? '💬 $senderName menandai Anda!'
                : '💬 $senderName berinteraksi dengan Anda';

        debugPrint('🚀 [NOTIF LISTENER] Memunculkan banner notifikasi: $title');

        LocalNotificationService.showFloatingNotification(
          id: (id ?? DateTime.now().millisecondsSinceEpoch).hashCode,
          title: title,
          body: commentText.length > 80
              ? '${commentText.substring(0, 80)}...'
              : commentText,
          type: 'feed',
          // Softskill membuka dashboard poin; komentar membuka kolom komentar
          // kiriman yang dimaksud, bukan sekadar membuka aplikasi.
          payload: isSoftskill
              ? NotificationRouter.payloadSoftskill(notifId: id)
              : NotificationRouter.payloadKomentar(
                  postId: (data['post_id'] ?? '').toString(),
                  notifId: id,
                ),
        );

        // Beri tahu dashboard Poin Softskill bahwa ada keputusan baru, supaya
        // totalnya diambil ulang tanpa menunggu layar dibuka kembali.
        // Pengingat tidak mengubah poin, jadi tidak perlu memicu penyegaran.
        if (isSoftskill && !notifType.contains('ingat')) {
          softskillRevision.value++;
        }
      }

      // 2. CEK PESAN CHAT MASUK BELUM DIBACA
      final chatRes = await _client
          .from('chat_messages')
          .select()
          .eq('receiver_npm', myId)
          .eq('is_read', false)
          .order('id', ascending: false)
          .limit(5);

      final chats = List<Map<String, dynamic>>.from(chatRes);

      for (final msg in chats) {
        final id = msg['id'];
        if (_notifiedChatIds.contains(id)) continue;
        _notifiedChatIds.add(id);

        final sender = msg['sender_name'] ?? 'Pesan Baru';
        final content = _isiNotifikasi(msg);

        debugPrint('🚀 [NOTIF LISTENER] Memunculkan banner chat dari: $sender');

        LocalNotificationService.showFloatingNotification(
          id: (id ?? DateTime.now().millisecondsSinceEpoch).hashCode,
          title: '💬 Pesan dari $sender',
          body: content.toString(),
          type: 'feed',
          // Ketukannya langsung membuka ruang obrolannya, supaya balasan bisa
          // ditulis tanpa mencari-cari dulu — seperti WhatsApp.
          payload: NotificationRouter.payloadObrolan(
            npm: (msg['sender_npm'] ?? '').toString().trim(),
            nama: sender.toString(),
          ),
        );
      }
    } catch (e) {
      debugPrint('⚠️ Error polling notifikasi: $e');
    }

    // 3. CEK PESAN GRUP MASUK
    //
    //    Dipanggil TERPISAH, di luar blok try di atas, supaya kegagalannya
    //    (mis. tabel grup belum ada karena berkas SQL belum dijalankan) tidak
    //    ikut mematikan notifikasi linimasa dan obrolan pribadi.
    await _notifyGroupMessages(myId);
  }

  /// Balon notifikasi untuk pesan grup yang belum lama masuk.
  ///
  /// Kueri nomor 2 di atas mencari `receiver_npm = saya`, sedangkan pesan grup
  /// TIDAK punya penerima sama sekali — jadi tanpa jalur ini, pesan grup tidak
  /// pernah memunculkan balon.
  ///
  /// Sengaja dibatasi pada pesan beberapa menit terakhir: daftar "sudah
  /// dibunyikan" hanya hidup di memori (tidak ikut tersimpan), jadi tanpa
  /// batas ini seluruh riwayat grup akan membanjiri layar tiap aplikasi dibuka.
  static Future<void> _notifyGroupMessages(String myId) async {
    try {
      final mem = await _client
          .from('chat_group_members')
          .select('room_id')
          .eq('npm', myId);
      // `chat_group_members.room_id` berisi UUID grup; `chat_messages.room_id`
      // berisi 'group_' + UUID. Diterjemahkan di sini — tanpa ini, kueri pesan
      // grup tidak akan menemukan apa pun.
      final rooms = (mem as List)
          .map((e) => groupChatRoomId(e['room_id'].toString()))
          .toList();
      if (rooms.isEmpty) return;

      final since = DateTime.now().toUtc().subtract(const Duration(minutes: 2));

      final res = await _client
          .from('chat_messages')
          // `attachment_type` ikut diminta: tanpa kolomnya, pesan lokasi tidak
          // bisa dibedakan dari pesan teks, dan "lat,lng"-nya ikut terkirim ke
          // badan notifikasi (lihat _isiNotifikasi).
          .select('id, room_id, sender_npm, sender_name, content, '
              'attachment_url, attachment_type, receiver_npm, created_at')
          .inFilter('room_id', rooms)
          .gte('created_at', since.toIso8601String())
          .order('created_at', ascending: false)
          .limit(10);

      // Pesan yang layak dibunyikan dikumpulkan dulu, baru nama grupnya
      // diambil. Satu kueri tambahan hanya kalau memang ada yang perlu
      // ditampilkan — bukan tiap putaran 4 detik.
      final baru = <Map<String, dynamic>>[];
      for (final row in (res as List)) {
        final msg = Map<String, dynamic>.from(row as Map);

        // Hanya pesan grup, dan bukan kiriman sendiri.
        if (msg['receiver_npm'] != null) continue;
        if (msg['sender_npm']?.toString().trim() == myId) continue;

        final id = msg['id'];
        if (_notifiedChatIds.contains(id)) continue;
        _notifiedChatIds.add(id);
        baru.add(msg);
      }
      if (baru.isEmpty) return;

      final namaGrup = await _namaGrup(
        baru.map((m) => (m['room_id'] ?? '').toString()).toSet(),
      );

      for (final msg in baru) {
        final id = msg['id'];
        final sender = (msg['sender_name'] ?? 'Seseorang').toString().trim();
        final content = (msg['content'] ??
                (msg['attachment_url'] != null
                    ? '[Mengirim Lampiran]'
                    : 'Mengirim pesan'))
            .toString();
        final roomId = (msg['room_id'] ?? '').toString();
        final grup = namaGrup[roomId] ?? 'grup';

        LocalNotificationService.showFloatingNotification(
          id: (id ?? DateTime.now().millisecondsSinceEpoch).hashCode,
          // Nama grupnya ikut disebut: dengan beberapa grup sekaligus, "di
          // grup" saja tidak menerangkan ruang mana yang harus dibuka.
          title: '💬 $sender di $grup',
          body: content,
          type: 'feed',
          // Ketukannya membuka ruang grupnya langsung.
          payload: NotificationRouter.payloadGrup(roomId: roomId, nama: grup),
        );
      }
    } catch (e) {
      debugPrint('⚠️ Error polling notifikasi grup: $e');
    }
  }

  /// Nama grup untuk sekumpulan kunci ruang obrolan ('group_<uuid>').
  ///
  /// Nilai baliknya bertanda kunci ruang yang sama seperti masukannya, supaya
  /// pemanggilnya tidak perlu menerjemahkan uuid lagi. Grup yang tak terbaca
  /// hanya tidak ada di peta ini — notifikasinya tetap muncul dengan sebutan
  /// "grup" sebagai gantinya.
  static Future<Map<String, String>> _namaGrup(Set<String> roomIds) async {
    final uuid = <String>[];
    for (final room in roomIds) {
      final id = groupIdFromChatRoomId(room);
      if (id != null) uuid.add(id);
    }
    if (uuid.isEmpty) return {};

    final hasil = <String, String>{};
    try {
      final rows = await _client
          .from('chat_groups')
          .select('id, name')
          .inFilter('id', uuid);
      for (final row in (rows as List)) {
        final id = row['id']?.toString() ?? '';
        final nama = row['name']?.toString().trim() ?? '';
        if (id.isNotEmpty && nama.isNotEmpty) hasil[groupChatRoomId(id)] = nama;
      }
    } catch (e) {
      debugPrint('Nama grup untuk notifikasi tidak terbaca: $e');
    }
    return hasil;
  }

  static void stopListening() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _isListening = false;
  }
}

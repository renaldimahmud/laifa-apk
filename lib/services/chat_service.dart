import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/chat_produk.dart';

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

  /// Kutipan balasan — salinan pesan yang dibalas, bukan rujukan yang harus
  /// dicari ulang. Null bila pesan ini bukan balasan.
  ///
  /// Lihat supabase/chat_reply.sql untuk alasan memakai salinan, dan
  /// lib/utils/chat_reply.dart untuk aturan isinya (terutama: kutipan lokasi
  /// tidak boleh memuat koordinat).
  final String? replyToId;

  /// Label tampilan pengirim pesan asal — sudah jadi, 'Anda' atau nama
  /// orangnya. BUKAN npm.
  final String? replyToSender;
  final String? replyToPreview;

  /// text | image | file | location | poll | sticker | deleted
  final String? replyToType;

  /// Id survei, diisi HANYA pada pesan survei (`attachment_type = 'poll'`).
  /// Kartu survei memakai ini untuk menemukan pertanyaan dan suaranya.
  final String? pollId;

  /// Id iklan BUMK, diisi HANYA pada pesan kartu barang
  /// (`attachment_type = 'produk'`).
  ///
  /// Rujukan lunak: iklan yang dihapus penjualnya TIDAK menghapus pesannya —
  /// kartunya berubah menjadi keterangan "Iklan sudah tidak ada". Lihat
  /// supabase/chat_product_share.sql.
  final String? productId;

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
    this.replyToId,
    this.replyToSender,
    this.replyToPreview,
    this.replyToType,
    this.pollId,
    this.productId,
  });

  /// Apakah pesan ini membawa survei.
  bool get isPoll => (pollId ?? '').isNotEmpty;

  /// Apakah pesan ini membalas pesan lain.
  bool get isReply => (replyToId ?? '').isNotEmpty;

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
      // Sengaja TANPA `?? ''`: di database yang belum menjalankan
      // supabase/chat_reply.sql kolomnya memang belum ada, dan null di sini
      // berarti "bukan balasan" — bukan string kosong.
      replyToId: map['reply_to_id'],
      replyToSender: map['reply_to_sender'],
      replyToPreview: map['reply_to_preview'],
      replyToType: map['reply_to_type'],
      pollId: map['poll_id'],
      productId: map['product_id'],
    );
  }

  bool get canModify {
    final diff = DateTime.now().difference(createdAt.toLocal());
    return diff.inMinutes < 10;
  }

  /// Salinan dengan beberapa medan diganti.
  ///
  /// Dipakai untuk perubahan LOKAL yang tidak perlu menunggu server — terutama
  /// menandai pesan sudah dibaca di cache ruang, supaya cache tidak perlu
  /// dimuat ulang hanya untuk satu boolean.
  ChatMessage copyWith({
    String? content,
    bool? isRead,
    bool? isEdited,
    bool? isDeleted,
    String? attachmentUrl,
    String? attachmentType,
  }) {
    return ChatMessage(
      id: id,
      roomId: roomId,
      senderNpm: senderNpm,
      senderName: senderName,
      receiverNpm: receiverNpm,
      receiverName: receiverName,
      content: content ?? this.content,
      attachmentUrl: attachmentUrl ?? this.attachmentUrl,
      attachmentType: attachmentType ?? this.attachmentType,
      isEdited: isEdited ?? this.isEdited,
      isDeleted: isDeleted ?? this.isDeleted,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
      replyToId: replyToId,
      replyToSender: replyToSender,
      replyToPreview: replyToPreview,
      replyToType: replyToType,
      pollId: pollId,
      productId: productId,
    );
  }
}

class ChatService {
  /// Banyak pesan terakhir yang dimuat ke sebuah ruang obrolan.
  ///
  /// Dipakai juga oleh [ChatPollService] sebagai batas jumlah survei yang
  /// dibaca: setiap survei menempati tepat satu pesan, jadi membaca survei
  /// sebanyak ini menjamin setiap survei yang pesannya masih termuat ikut
  /// terbaca. Dulu batas surveinya 50 sementara pesannya 100 — dan survei
  /// ke-51 yang pesannya masih ada di riwayat kehilangan kartunya, lalu
  /// tampil sebagai balon teks biasa tanpa keterangan apa pun.
  static const int kBatasPesanPerRuang = 100;

  static final Map<String, String> userAvatars = {};
  static final Map<String, String> userRoles = {};

  /// Program studi tiap user, dari `members.prodi`. Dipakai daftar obrolan
  /// untuk memisahkan Manajemen (S1), KP (D3), dan Manajemen (S2).
  ///
  /// NIM saja TIDAK cukup untuk itu: angkatan 24 dan 25 berisi mahasiswa S1
  /// maupun S2, jadi keduanya hanya terbedakan lewat kolom ini. Bila prodi
  /// seorang kontak belum ada di sini (mis. barisnya belum termuat), pemanggil
  /// membaca kode prodi dari NIM-nya sebagai cadangan — lihat
  /// lib/utils/chat_semester.dart.
  static final Map<String, String> userProdi = {};

  static String? getAvatar(String npm) => userAvatars[npm.trim()];
  static String? getRole(String npm) => userRoles[npm.trim()];
  static String? getProdi(String npm) => userProdi[npm.trim()];
  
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
    // Sumber tunggal foto profil adalah tabel `members`
    // (kolom `foto`/`avatar_url`/`foto_url`).
    // Tabel `chat_profiles` TIDAK menyimpan kolom avatar.
    //
    // Kolom `prodi` ikut diminta dalam permintaan yang sama: daftar obrolan
    // memakainya untuk memisahkan S1/KP/S2, dan satu kueri yang membaca seluruh
    // tabel jauh lebih murah daripada satu kueri per kontak.
    List<dynamic> membersList;
    var prodiTerbaca = true;
    try {
      membersList = await _client
          .from('members')
          .select('npm, foto, avatar_url, foto_url, prodi');
    } catch (e) {
      // Cadangan yang sama polanya dengan kolom `alumni` di auth_service.dart:
      // di database yang hak baca kolom `prodi`-nya belum diberikan, permintaan
      // ini ditolak SELURUHNYA — dan tanpa cadangan ini seluruh foto profil
      // ikut mati hanya karena satu kolom tambahan.
      debugPrint('Kolom `prodi` belum terbaca, memakai daftar kolom lama: $e');
      prodiTerbaca = false;
      try {
        membersList =
            await _client.from('members').select('npm, foto, avatar_url, foto_url');
      } catch (e2) {
        debugPrint('Sync all avatars error: $e2');
        return;
      }
    }

    final prodiBaru = <String, String>{};
    for (final item in membersList) {
      final id = item['npm']?.toString().trim();
      if (id == null || id.isEmpty) continue;
      final photo = _pickPhoto(item);
      if (photo != null) {
        userAvatars[id] = photo;
      }
      if (prodiTerbaca) {
        final prodi = item['prodi']?.toString().trim();
        // Yang kosong dilewati, bukan disimpan sebagai '': pemanggil membedakan
        // "prodi belum diketahui" (boleh ditebak dari NIM) dari "prodi memang
        // kosong di database".
        if (prodi != null && prodi.isNotEmpty) prodiBaru[id] = prodi;
      }
    }

    // Diganti SELURUHNYA dan hanya setelah kueri berhasil: kegagalan sesaat
    // tidak boleh mengosongkan peta prodi yang sudah terisi.
    if (prodiTerbaca) {
      userProdi
        ..clear()
        ..addAll(prodiBaru);
    }
  }

  /// Centang biru HANYA untuk non-mahasiswa (Dosen, Staf, Admin, dll).
  ///
  /// Yang menentukan adalah BENTUK USER ID, bukan kolom `role`.
  ///
  /// Kolom `role` di `chat_profiles` terbukti tidak bisa dipercaya: pada
  /// 2026-10-10 seluruh 95 barisnya berisi 'Mahasiswa' — termasuk "Ujang
  /// Mulyanto" (npm 3000), "Ahdi Nurudin" (2068), dan "Admin Perpustakaan"
  /// (admin_master). Penyebabnya ada di [syncUserProfile], yang dulu selalu
  /// menulis role bawaan 'Mahasiswa' karena pemanggilnya tidak pernah
  /// mengirimnya. Karena itu 'Mahasiswa' TIDAK lagi diperlakukan sebagai
  /// penolakan — kalau tetap dianggap penolakan, centangnya tidak akan pernah
  /// muncul untuk siapa pun.
  ///
  /// Aturan penggantinya cocok dengan SELURUH isi tabel saat itu:
  ///   mahasiswa = 7 digit NPM (mis. 2501040)          -> tanpa centang
  ///   dosen     = 4 digit (mis. 3000, 2065) atau
  ///               10 digit NIDN (mis. 0405049502)      -> centang
  ///   staf      = 5 digit
  ///   admin     = ID teks ("admin", "admin_master")
  ///
  /// Role tetap dihormati sebagai penanda POSITIF, supaya aturannya tidak
  /// meleset kalau kolomnya suatu saat benar-benar terisi.
  static bool isVerifiedUser(String? role, String npm) {
    final cleanRole = (role ?? '').trim().toLowerCase();
    if (cleanRole.contains('admin') ||
        cleanRole.contains('dosen') ||
        cleanRole.contains('staf') ||
        cleanRole.contains('staff') ||
        cleanRole.contains('pegawai')) {
      return true;
    }

    final rawId = npm.trim().toLowerCase();
    if (rawId.isEmpty || rawId == 'guest') return false;
    if (rawId == 'admin') return true;

    // Selain 7 digit (Dosen 4 digit / >=10 digit NIDN, Staf 5 digit, ID teks)
    // = centang biru.
    final digits = rawId.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 7) {
      return false;
    }

    return true;
  }

  static String getRoomId(String npmA, String npmB) {
    final list = [npmA.trim().toLowerCase(), npmB.trim().toLowerCase()]..sort();
    return '${list[0]}_${list[1]}';
  }

  /// Menyimpan (atau memperbarui) baris profil obrolan.
  ///
  /// [role] sengaja TIDAK punya nilai bawaan dan hanya ikut ditulis kalau
  /// benar-benar diberikan. Sebelumnya bawaannya 'Mahasiswa' dan pemanggilnya
  /// tidak pernah mengirim role, jadi tiap kali tab obrolan dibuka kolom `role`
  /// SEMUA orang ditimpa jadi 'Mahasiswa' — termasuk dosen dan admin. Seluruh
  /// 95 baris `chat_profiles` berisi 'Mahasiswa' karena itu (lihat
  /// [isVerifiedUser]). Tabel yang tidak tahu harus menulis apa lebih baik
  /// diam daripada menulis nilai yang salah.
  static Future<void> syncUserProfile({
    required String npm,
    required String name,
    String? role,
  }) async {
    try {
      final payload = <String, dynamic>{
        'npm': npm.trim(),
        'name': name.trim(),
        'last_seen': DateTime.now().toUtc().toIso8601String(),
      };
      final String? cleanRole = role?.trim();
      if (cleanRole != null && cleanRole.isNotEmpty) {
        payload['role'] = cleanRole;
      }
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

  /// Versi publik dari pembanding di bawah; dipakai cache daftar chat agar
  /// urutannya sama persis dengan rekap lama.
  static int bandingkanWaktuTurun(
    Map<String, dynamic> a,
    Map<String, dynamic> b,
  ) =>
      _compareCreatedAtDesc(a, b);

  /// Urut menurun berdasarkan created_at, dibandingkan sebagai waktu — bukan
  /// sebagai teks. Nilai `created_at` bisa datang dalam dua bentuk
  /// ('...Z' dari aplikasi, '... +00:00' dari database) yang urutan
  /// abjadnya tidak sama dengan urutan waktunya.
  static int _compareCreatedAtDesc(Map<String, dynamic> a, Map<String, dynamic> b) {
    final da = DateTime.tryParse(a['created_at']?.toString() ?? '');
    final db = DateTime.tryParse(b['created_at']?.toString() ?? '');
    if (da == null && db == null) return 0;
    if (da == null) return 1;
    if (db == null) return -1;
    return db.compareTo(da);
  }

  /// Menggabungkan dua kumpulan pesan: dedupe per id (versi yang diberikan
  /// belakangan menang), urut naik berdasarkan waktu, simpan [batas] terbaru.
  ///
  /// `created_at` bisa datang dalam dua bentuk (`...Z` dari aplikasi,
  /// `... +00:00` dari database), jadi pengurutannya memakai `DateTime`, bukan
  /// perbandingan teks.
  static List<ChatMessage> gabungPesan(
    Iterable<ChatMessage> lama,
    Iterable<ChatMessage> baru, {
    int batas = kBatasPesanPerRuang,
  }) {
    final perId = <String, ChatMessage>{};
    for (final m in lama) {
      if (m.id.isNotEmpty) perId[m.id] = m;
    }
    for (final m in baru) {
      if (m.id.isNotEmpty) perId[m.id] = m;
    }
    final hasil = perId.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final lebih = hasil.length - batas;
    return lebih > 0 ? hasil.sublist(lebih) : hasil;
  }

  /// Apakah dua daftar pesan akan TAMPIL sama.
  ///
  /// `isRead` sengaja diabaikan: ruang chat tidak menggambar status baca, jadi
  /// perubahan baca tidak boleh membangun ulang seluruh daftar pesan. Medan
  /// yang benar-benar digambar dibandingkan satu per satu — membandingkan
  /// identitas objek tidak berguna karena setiap emisi membuat objek baru.
  static bool pesanTampilanSama(List<ChatMessage> a, List<ChatMessage> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.id != y.id ||
          x.content != y.content ||
          x.attachmentUrl != y.attachmentUrl ||
          x.attachmentType != y.attachmentType ||
          x.isEdited != y.isEdited ||
          x.isDeleted != y.isDeleted ||
          x.replyToId != y.replyToId ||
          x.replyToPreview != y.replyToPreview ||
          x.replyToType != y.replyToType ||
          x.pollId != y.pollId ||
          x.productId != y.productId ||
          x.createdAt != y.createdAt) {
        return false;
      }
    }
    return true;
  }

  /// Apakah daftar ini memuat pesan masuk yang belum dibaca oleh [myNpm].
  ///
  /// Hanya pesan 1:1: pesan grup tidak punya penerima, dan status bacanya
  /// disimpan di `chat_group_members.last_read_at`, bukan di `is_read`.
  static bool adaPesanMasukBelumDibaca(
    Iterable<ChatMessage> pesan,
    String myNpm,
  ) {
    final me = myNpm.trim();
    if (me.isEmpty) return false;
    for (final m in pesan) {
      if (m.receiverNpm.trim() != me) continue;
      if (!m.isRead) return true;
    }
    return false;
  }

  /// Menghitung pesan grup yang belum dibaca pemilik akun.
  ///
  /// Fungsi murni supaya bisa dikunci unit test. Aturannya:
  /// - hanya baris pesan grup (`receiver_npm` kosong) yang dihitung,
  /// - kiriman sendiri tidak pernah dihitung,
  /// - pesan yang lebih tua dari [lastReadAt] sudah dianggap terbaca.
  ///
  /// Pemanggil WAJIB menyaring baris per ruangnya lebih dulu; fungsi ini
  /// menghitung seluruh baris yang diberikan.
  static int groupUnreadCount(
    List<Map<String, dynamic>> messages, {
    required String myNpm,
    required DateTime? lastReadAt,
  }) {
    final me = myNpm.trim();
    return messages.where((m) {
      if (m['receiver_npm'] != null) return false;
      if (m['sender_npm']?.toString() == me) return false;
      final created = DateTime.tryParse(m['created_at']?.toString() ?? '');
      if (created == null) return false;
      if (lastReadAt == null) return true;
      return created.isAfter(lastReadAt);
    }).length;
  }

  /// Menandai seluruh pesan grup [groupId] sudah dibaca oleh [myNpm].
  ///
  /// [groupId] adalah UUID grup — bukan kunci ruang obrolan 'group_<uuid>'.
  /// Status baca tersimpan di `chat_group_members.room_id`, yang berisi UUID.
  ///
  /// Memakai `last_read_at` per anggota, BUKAN kolom `is_read` pada pesan:
  /// `is_read` hanya satu boolean pada baris yang dibaca bersama, jadi tidak
  /// bisa mewakili "sudah dibaca 4 dari 7 anggota". Kolom itu sengaja
  /// dibiarkan apa adanya untuk pesan grup.
  static Future<void> markGroupRead({
    required String groupId,
    required String myNpm,
    DateTime? sampai,
  }) async {
    final cleanGroup = groupId.trim();
    final cleanNpm = myNpm.trim();
    if (cleanGroup.isEmpty || cleanNpm.isEmpty) return;
    // Penerima yang jamnya lebih maju bisa mengirim pesan dengan `created_at`
    // di masa depan; menulis `now()` membuat pesan itu tetap terhitung belum
    // dibaca selamanya. Pemanggil yang tahu waktu pesan terbaru boleh
    // mengirimkannya lewat [sampai].
    final waktu = (sampai ?? DateTime.now()).toUtc().toIso8601String();
    try {
      await _client.from('chat_group_members').update({
        'last_read_at': waktu,
      }).eq('room_id', cleanGroup).eq('npm', cleanNpm);
    } catch (e) {
      debugPrint('Mark group read error: $e');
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
      // Lembar kontak hanya terbuka sebentar; 8 detik sudah cukup segar dan
      // lima kali lebih ringan daripada 4 detik yang lama.
      await Future.delayed(const Duration(seconds: 8));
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
          .limit(kBatasPesanPerRuang);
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
            .limit(kBatasPesanPerRuang);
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

  /// Menyisipkan kolom kutipan ke [payload] — HANYA bila pesan ini memang
  /// balasan.
  ///
  /// Kenapa tidak ditempel saja dengan nilai null: di database yang belum
  /// menjalankan supabase/chat_reply.sql, keempat kolom itu belum ada, dan
  /// setiap insert yang menyebutnya akan ditolak. Kalau kuncinya ditempel pada
  /// SEMUA pesan, yang gagal bukan hanya balasan — seluruh pengiriman pesan
  /// mati di aplikasi yang database-nya belum dimigrasi.
  static void _sisipkanKutipan(
    Map<String, dynamic> payload, {
    String? replyToId,
    String? replyToSender,
    String? replyToPreview,
    String? replyToType,
  }) {
    if (replyToId == null || replyToId.trim().isEmpty) return;
    payload['reply_to_id'] = replyToId;
    payload['reply_to_sender'] = replyToSender;
    payload['reply_to_preview'] = replyToPreview;
    payload['reply_to_type'] = replyToType;
  }

  /// Mengirim pesan teks.
  ///
  /// [receiverNpm]/[receiverName] boleh null HANYA untuk pesan grup: baris
  /// tanpa penerima itulah yang menandai sebuah pesan sebagai pesan grup
  /// (lihat ChatGroupService.isGroupRoom). Pemanggil obrolan 1:1 tetap
  /// mengirimkan keduanya seperti semula.
  ///
  /// [replyToId] dan kawan-kawan mengisi kutipan balasan; isinya dibentuk
  /// lib/utils/chat_reply.dart, bukan di sini.
  static Future<ChatMessage?> sendTextMessage({
    required String roomId,
    required String senderNpm,
    required String senderName,
    String? receiverNpm,
    String? receiverName,
    required String content,
    String? replyToId,
    String? replyToSender,
    String? replyToPreview,
    String? replyToType,
  }) async {
    final payload = <String, dynamic>{
      'room_id': roomId,
      'sender_npm': senderNpm,
      'sender_name': senderName,
      'receiver_npm': receiverNpm,
      'receiver_name': receiverName,
      'content': content,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    _sisipkanKutipan(
      payload,
      replyToId: replyToId,
      replyToSender: replyToSender,
      replyToPreview: replyToPreview,
      replyToType: replyToType,
    );
    final row = await _client
        .from('chat_messages')
        .insert(payload)
        .select()
        .single();
    // Baris yang dikembalikan server dipakai layar untuk menampilkan pesan
    // seketika, tanpa menunggu realtime atau penyegaran berikutnya.
    return ChatMessage.fromMap(Map<String, dynamic>.from(row));
  }

  /// Mengirim satu kartu barang BUMK ke sebuah ruang obrolan.
  ///
  /// `content`-nya diisi "nama — harga", bukan dikosongkan: aplikasi versi
  /// lama, daftar obrolan, notifikasi, dan kutipan balasan membacanya sebagai
  /// pesan teks biasa, sehingga kartunya tidak muncul sebagai baris kosong di
  /// sana. Yang menggemukannya menjadi kartu hanyalah versi aplikasi yang
  /// sudah mengenal `attachment_type = 'produk'`.
  ///
  /// Menulis `product_id` akan DITOLAK server selama supabase/
  /// chat_product_share.sql belum dijalankan; pemanggilnya yang menampilkan
  /// petunjuknya (lihat _kirimKartuProduk di chat_room_screen.dart).
  static Future<ChatMessage?> sendProductMessage({
    required String roomId,
    required String senderNpm,
    required String senderName,
    String? receiverNpm,
    String? receiverName,
    required RingkasanProduk produk,
  }) async {
    final row = await _client.from('chat_messages').insert({
      'room_id': roomId,
      'sender_npm': senderNpm,
      'sender_name': senderName,
      'receiver_npm': receiverNpm,
      'receiver_name': receiverName,
      'content': isiPesanKartuProduk(produk),
      'attachment_type': 'produk',
      // Foto barangnya dipasang sebagai tautan lampiran supaya versi aplikasi
      // yang belum mengenal kartu ini pun menampilkan gambarnya, bukan kotak
      // kosong.
      'attachment_url': produk.gambar,
      'product_id': produk.id,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    }).select().single();
    return ChatMessage.fromMap(Map<String, dynamic>.from(row));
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

  static Future<bool> unsendMessage({
    required String messageId,
    String reason = 'Pesan ini telah ditarik',
  }) async {
    await _client.from('chat_messages').update({
      'content': reason,
      'attachment_url': null,
      'attachment_type': null,
      'is_deleted': true,
    }).eq('id', messageId);

    // Kutipan yang mengutip pesan ini ikut ditarik.
    //
    // Tanpa langkah ini, orang bisa membalas sebuah pesan lalu pesan aslinya
    // ditarik — dan kutipannya tetap memperlihatkan isi yang seharusnya sudah
    // hilang. Itu persis yang ingin dicegah fitur tarik pesan, jadi mengutip
    // tidak boleh jadi celah untuk mengawetkannya.
    //
    // Kegagalan di sini TIDAK boleh lewat tanpa jejak. Penarikan pesan di atas
    // tetap berhasil, jadi pesannya memang hilang — tetapi kalau pembersihan
    // kutipan gagal, isinya masih terbaca di setiap balasan yang mengutipnya,
    // dan layar akan memperlihatkan pesan yang "sudah ditarik" padahal
    // salinannya masih beredar. Pemanggil menerima [kutipanBersih] supaya bisa
    // mengatakannya apa adanya.
    try {
      await _client.from('chat_messages').update({
        'reply_to_preview': 'Pesan ini telah ditarik',
        'reply_to_type': 'deleted',
      }).eq('reply_to_id', messageId);
      return true;
    } catch (e) {
      debugPrint('Tarik kutipan dilewati: $e');
      // Kolomnya belum ada berarti supabase/chat_reply.sql belum dijalankan —
      // dan tanpa kolom itu memang tidak ada kutipan yang tersimpan, jadi tidak
      // ada yang perlu dibereskan. Yang dilaporkan hanyalah kegagalan
      // sungguhan.
      final teks = e.toString();
      return teks.contains('reply_to_') || teks.contains('42703') || teks.contains('PGRST204');
    }
  }

  /// Mengirim lampiran obrolan dari ISI BERKAS, bukan `File`.
  ///
  /// Menerima byte supaya jalur ini bekerja juga di web: `File` berasal dari
  /// `dart:io` yang tidak berfungsi di peramban, sehingga lampiran obrolan
  /// dulu mati di PWA.
  static Future<ChatMessage?> sendDriveFileMessage({
    required Uint8List bytes,
    required String fileName,
    required String roomId,
    required String senderNpm,
    required String senderName,
    String? receiverNpm,
    String? receiverName,
    required bool isImage,
    String? replyToId,
    String? replyToSender,
    String? replyToPreview,
    String? replyToType,
  }) async {
    try {
      final safeName = '${DateTime.now().millisecondsSinceEpoch}_$fileName';
      final storagePath = 'chat/$roomId/$safeName';

      await _client.storage.from('campus-media').uploadBinary(storagePath, bytes);
      final fileUrl = _client.storage.from('campus-media').getPublicUrl(storagePath);

      final payload = <String, dynamic>{
        'room_id': roomId,
        'sender_npm': senderNpm,
        'sender_name': senderName,
        'receiver_npm': receiverNpm,
        'receiver_name': receiverName,
        'attachment_url': fileUrl,
        'attachment_type': isImage ? 'image' : 'file',
        'content': isImage ? 'Mengirim gambar' : fileName,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      };
      _sisipkanKutipan(
        payload,
        replyToId: replyToId,
        replyToSender: replyToSender,
        replyToPreview: replyToPreview,
        replyToType: replyToType,
      );
      final row = await _client
          .from('chat_messages')
          .insert(payload)
          .select()
          .single();
      return ChatMessage.fromMap(Map<String, dynamic>.from(row));
    } catch (e) {
      debugPrint('Error upload lampiran chat: $e');
      rethrow;
    }
  }

  /// Mengirim stiker.
  ///
  /// Ini metode pengirim PALING RINGAN di berkas ini: tidak ada berkas yang
  /// diunggah, tidak ada baris katalog yang dibuat. Gambarnya sudah ada di
  /// penyimpanan sejak admin mengunggahnya sekali (lihat
  /// `ChatStickerService.uploadSticker`), dan setiap orang memakai ulang URL
  /// yang sama. Yang terjadi di sini hanya satu insert — persis seperti
  /// mengirim teks.
  ///
  /// [content] sengaja diisi 'Stiker', bukan dikosongkan. Aplikasi versi lama
  /// yang belum mengenal `attachment_type = 'sticker'` membaca `content` lebih
  /// dulu di pratinjau daftar obrolan, jadi ia menampilkan "Anda: Stiker".
  /// Kalau dikosongkan, versi lama jatuh ke label bawaannya dan menulis
  /// "[Dokumen]" — menyesatkan, padahal memperbaikinya sesederhana ini.
  static Future<ChatMessage?> sendStickerMessage({
    required String roomId,
    required String senderNpm,
    required String senderName,
    String? receiverNpm,
    String? receiverName,
    required String imageUrl,
    String? replyToId,
    String? replyToSender,
    String? replyToPreview,
    String? replyToType,
  }) async {
    final url = imageUrl.trim();
    if (url.isEmpty) return null;

    final payload = <String, dynamic>{
      'room_id': roomId,
      'sender_npm': senderNpm,
      'sender_name': senderName,
      'receiver_npm': receiverNpm,
      'receiver_name': receiverName,
      'content': 'Stiker',
      'attachment_type': 'sticker',
      'attachment_url': url,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    _sisipkanKutipan(
      payload,
      replyToId: replyToId,
      replyToSender: replyToSender,
      replyToPreview: replyToPreview,
      replyToType: replyToType,
    );
    final row = await _client
        .from('chat_messages')
        .insert(payload)
        .select()
        .single();
    return ChatMessage.fromMap(Map<String, dynamic>.from(row));
  }

  static int _lastLocationSendEpoch = 0;

  /// Mengirim kartu lokasi. Mengembalikan `null` bila pengiriman ditelan
  /// pembatas 5 detik — bukan galat, dan pemanggil perlu tahu supaya mode balas
  /// tidak dibersihkan untuk pesan yang tidak pernah terkirim.
  static Future<ChatMessage?> sendLocationMessage({
    required String roomId,
    required String senderNpm,
    required String senderName,
    String? receiverNpm,
    String? receiverName,
    required double latitude,
    required double longitude,
    String? replyToId,
    String? replyToSender,
    String? replyToPreview,
    String? replyToType,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    if (now - _lastLocationSendEpoch < 5000) {
      return null;
    }
    _lastLocationSendEpoch = now;

    final mapsUrl = 'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude';
    final localTimeIso = DateTime.now().toUtc().toIso8601String();

    final payload = <String, dynamic>{
      'room_id': roomId,
      'sender_npm': senderNpm,
      'sender_name': senderName,
      'receiver_npm': receiverNpm,
      'receiver_name': receiverName,
      'content': '$latitude,$longitude',
      'attachment_type': 'location',
      'attachment_url': mapsUrl,
      'created_at': localTimeIso,
    };
    _sisipkanKutipan(
      payload,
      replyToId: replyToId,
      replyToSender: replyToSender,
      replyToPreview: replyToPreview,
      replyToType: replyToType,
    );
    final row = await _client
        .from('chat_messages')
        .insert(payload)
        .select()
        .single();
    return ChatMessage.fromMap(Map<String, dynamic>.from(row));
  }
}



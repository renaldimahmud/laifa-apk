import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/chat_poll.dart';
import 'chat_service.dart';

/// Satu putaran pembacaan keadaan survei sebuah grup.
class PollState {
  final List<ChatPoll> polls;

  /// Suara, dikelompokkan per id survei.
  final Map<String, List<ChatPollVote>> votes;

  /// Jumlah anggota grup — penyebut pada "n dari m anggota menjawab".
  final int memberCount;

  const PollState({
    this.polls = const <ChatPoll>[],
    this.votes = const <String, List<ChatPollVote>>{},
    this.memberCount = 0,
  });

  bool get isEmpty => polls.isEmpty;

  ChatPoll? pollById(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final p in polls) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<ChatPollVote> votesFor(String pollId) => votes[pollId] ?? const <ChatPollVote>[];

  /// Survei yang sedang disematkan, bila ada.
  ChatPoll? get pinned {
    for (final p in polls) {
      if (p.pinned) return p;
    }
    return null;
  }
}

/// Survei obrolan grup. Gaya [ChatService]: metode statis, tanpa keadaan.
class ChatPollService {
  static final SupabaseClient _client = Supabase.instance.client;

  /// Batas jumlah survei terbaru yang ikut dibaca tiap putaran.
  ///
  /// Seluruh suara grup ditarik tiap beberapa detik, jadi jumlah survei yang
  /// dibaca harus punya batas. Survei yang tersemat selalu ikut terbaca lewat
  /// kueri terpisah, berapa pun tuanya — itulah gunanya disematkan.
  ///
  /// Diambil dari batas pesan sebuah ruang, bukan angka sendiri. Setiap survei
  /// menempati tepat satu pesan, jadi batas yang lebih kecil membuat survei
  /// yang pesannya MASIH termuat di layar tidak ikut terbaca — kartunya hilang
  /// dan pertanyaannya jatuh menjadi balon teks biasa. Mengambilnya dari sana
  /// membuat kedua batas tidak bisa lagi berbeda tanpa disengaja.
  static const int _batasSurvei = ChatService.kBatasPesanPerRuang;

  /// Membuat survei, sekaligus pesan yang menampilkannya di riwayat.
  ///
  /// Tiga langkah berurutan, dan urutannya penting: id survei dibuat oleh
  /// database (tidak ada paket `uuid` di proyek ini), jadi pesannya baru bisa
  /// dibuat setelah baris surveinya ada.
  ///
  /// [roomId] adalah kunci ruang obrolan ('group_<uuid>') untuk baris pesan,
  /// sedangkan [groupId] adalah uuid grupnya untuk baris survei. Keduanya
  /// memang berbeda — lihat supabase/chat_polls.sql.
  static Future<ChatPoll> createPoll({
    required String roomId,
    required String groupId,
    required String question,
    required List<String> options,
    required bool allowText,
    required String createdBy,
    required String createdByName,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();

    final baris = await _client
        .from('chat_polls')
        .insert({
          'group_id': groupId,
          'question': question,
          'options': options,
          'allow_text': allowText,
          'created_by': createdBy,
          'created_by_name': createdByName,
          'created_at': now,
        })
        .select()
        .single();

    final survei = ChatPoll.fromMap(Map<String, dynamic>.from(baris));

    try {
      final pesan = await _client
          .from('chat_messages')
          .insert({
            'room_id': roomId,
            'sender_npm': createdBy,
            'sender_name': createdByName,
            // Pesan grup TIDAK punya satu penerima: baris tanpa receiver
            // itulah yang menandainya sebagai pesan grup.
            'receiver_npm': null,
            'receiver_name': null,
            // Pertanyaannya sekaligus jadi isi pesan, sehingga daftar obrolan,
            // pencarian di dalam ruang, dan balon notifikasi ikut
            // menampilkannya tanpa perubahan apa pun di sana.
            'content': question,
            'attachment_type': 'poll',
            'poll_id': survei.id,
            'created_at': now,
          })
          .select('id')
          .single();

      final messageId = pesan['id'].toString();
      await _client.from('chat_polls').update({'message_id': messageId}).eq('id', survei.id);

      return ChatPoll(
        id: survei.id,
        groupId: survei.groupId,
        messageId: messageId,
        question: survei.question,
        options: survei.options,
        allowText: survei.allowText,
        createdBy: survei.createdBy,
        createdByName: survei.createdByName,
        createdAt: survei.createdAt,
      );
    } catch (e) {
      // Survei tanpa pesan tidak akan pernah muncul di riwayat dan tidak bisa
      // diisi siapa pun. Lebih baik dibuang daripada meninggalkan sampah yang
      // tak terlihat.
      try {
        await _client.from('chat_polls').delete().eq('id', survei.id);
      } catch (bersih) {
        debugPrint('Gagal membersihkan survei yatim: $bersih');
      }
      rethrow;
    }
  }

  /// Satu putaran pembacaan keadaan survei grup.
  ///
  /// SELURUH galat ditelan. Tanpa itu, database yang belum menjalankan
  /// supabase/chat_polls.sql akan melempar galat setiap beberapa detik selama
  /// ruang obrolan terbuka — dan yang terlihat pengguna hanyalah obrolan yang
  /// terasa rusak.
  ///
  /// [sebelumnya] adalah keadaan yang sedang tampil di layar. Bila ada bagian
  /// yang gagal dibaca, bagian itu TIDAK diganti kosong melainkan dibiarkan
  /// seperti semula. Menggantinya kosong berarti satu gangguan jaringan
  /// sekejap membuat seluruh kartu survei lenyap dari layar — pertanyaannya
  /// jatuh menjadi balon teks biasa, bilah tersemat ikut hilang — lalu
  /// semuanya muncul lagi tiga detik kemudian. Terlihat seperti obrolan yang
  /// rusak berkedip, padahal tidak ada yang rusak.
  static Future<PollState> fetchPollState(
    String groupId, {
    PollState? sebelumnya,
  }) async {
    if (groupId.trim().isEmpty) return const PollState();

    final List<ChatPoll> polls;
    try {
      final terbaru = await _client
          .from('chat_polls')
          .select()
          .eq('group_id', groupId)
          .not('message_id', 'is', null)
          .order('created_at', ascending: false)
          .limit(_batasSurvei);

      // Survei tersemat dibaca terpisah, tanpa batas umur: menyematkan memang
      // untuk menahannya berminggu-minggu, dan tanpa kueri ini ia akan hilang
      // dari bilah begitu tergeser 50 survei berikutnya.
      final tersemat = await _client
          .from('chat_polls')
          .select()
          .eq('group_id', groupId)
          .eq('pinned', true)
          .not('message_id', 'is', null)
          .limit(1);

      final peta = <String, ChatPoll>{};
      for (final baris in <dynamic>[...(terbaru as List), ...(tersemat as List)]) {
        final p = ChatPoll.fromMap(Map<String, dynamic>.from(baris));
        peta[p.id] = p;
      }
      polls = peta.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (e) {
      debugPrint('Survei dilewati: $e');
      return sebelumnya ?? const PollState();
    }

    // Suara dibaca terpisah dari daftar surveinya, supaya kegagalan di sini
    // hanya kehilangan angka — bukan seluruh kartunya. Yang gagal memakai suara
    // dari putaran sebelumnya, sehingga rekapan yang sudah terbaca tidak
    // berkedip kembali ke nol.
    Map<String, List<ChatPollVote>> votes =
        sebelumnya?.votes ?? const <String, List<ChatPollVote>>{};
    if (polls.isEmpty) {
      votes = const <String, List<ChatPollVote>>{};
    } else {
      try {
        final votesBaru = <String, List<ChatPollVote>>{};
        final barisSuara = await _client
            .from('chat_poll_votes')
            .select()
            .inFilter('poll_id', polls.map((p) => p.id).toList());
        for (final baris in barisSuara as List) {
          final v = ChatPollVote.fromMap(Map<String, dynamic>.from(baris));
          (votesBaru[v.pollId] ??= <ChatPollVote>[]).add(v);
        }
        votes = votesBaru;
      } catch (e) {
        debugPrint('Suara survei tidak terbaca: $e');
      }
    }

    return PollState(
      polls: polls,
      votes: votes,
      memberCount: await _jumlahAnggota(groupId) ?? sebelumnya?.memberCount ?? 0,
    );
  }

  /// Jumlah anggota grup, atau null bila tidak terbaca.
  ///
  /// null — bukan 0 — supaya pemanggil bisa memakai angka dari putaran
  /// sebelumnya. Nol akan menuliskan "0 dari 0 anggota menjawab", yang terbaca
  /// seperti grup yang kosong, bukan seperti angka yang gagal diambil.
  static Future<int?> _jumlahAnggota(String groupId) async {
    try {
      final baris = await _client
          .from('chat_group_members')
          .select('npm')
          .eq('room_id', groupId);
      return (baris as List).length;
    } catch (e) {
      debugPrint('Jumlah anggota grup tidak terbaca: $e');
      return null;
    }
  }

  /// Menyimpan suara seseorang.
  ///
  /// Memilih opsi dan menulis jawaban teks tersimpan pada baris yang SAMA:
  /// satu orang satu baris, dan mengganti pilihan berarti menimpa. Yang
  /// menegakkannya indeks unik (poll_id, voter_npm) di database, bukan kode ini.
  static Future<void> castVote({
    required String pollId,
    required String voterNpm,
    required String voterName,
    int? optionIndex,
    String? answerText,
  }) async {
    await _client.from('chat_poll_votes').upsert(
      {
        'poll_id': pollId,
        'voter_npm': voterNpm,
        'voter_name': voterName,
        'option_index': optionIndex,
        'answer_text': (answerText ?? '').trim().isEmpty ? null : answerText!.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      // Kolom yang tidak ikut dikirim — terutama created_at — dibiarkan
      // memakai nilai bawaannya, bukan dikosongkan.
      onConflict: 'poll_id,voter_npm',
      defaultToNull: false,
    );
  }

  /// Menutup survei. Sekali tutup, tidak bisa dibuka lagi lewat aplikasi.
  static Future<void> closePoll(String pollId) async {
    await _client
        .from('chat_polls')
        .update({'closed_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', pollId);
  }

  /// Menyematkan atau melepas sematan.
  ///
  /// Melepas yang lama WAJIB dilakukan lebih dulu: indeks unik parsial hanya
  /// mengizinkan satu baris bertanda pinned per grup, jadi menyematkan yang baru
  /// tanpa melepas yang lama akan ditolak database.
  static Future<void> setPinned({
    required String groupId,
    required String pollId,
    required bool pinned,
  }) async {
    if (pinned) {
      await _client
          .from('chat_polls')
          .update({'pinned': false})
          .eq('group_id', groupId)
          .eq('pinned', true);
    }
    await _client.from('chat_polls').update({'pinned': pinned}).eq('id', pollId);
  }

  /// Menutup survei yang pesannya baru saja ditarik atau dihapus.
  ///
  /// Ini dikerjakan dari sisi aplikasi, bukan lewat trigger di database.
  /// Alasannya: pesan juga dihapus sungguhan oleh "hapus beberapa pesan", yang
  /// tidak melewati penandaan `is_deleted` — sehingga trigger hanya menangkap
  /// separuh jalurnya, sementara ia harus ikut berjalan pada tabel teramai di
  /// aplikasi ini.
  ///
  /// Kegagalan diabaikan: menutup survei bukan alasan membuat penarikan pesan
  /// ikut gagal.
  static Future<void> closePollsForMessages(List<String> messageIds) async {
    final id = messageIds.where((e) => e.trim().isNotEmpty).toList();
    if (id.isEmpty) return;

    try {
      final baris = await _client
          .from('chat_polls')
          .select('id, closed_at')
          .inFilter('message_id', id);

      final belumDitutup = (baris as List)
          .where((r) => r['closed_at'] == null)
          .map((r) => r['id'].toString())
          .toList();
      if (belumDitutup.isEmpty) return;

      await _client
          .from('chat_polls')
          .update({'closed_at': DateTime.now().toUtc().toIso8601String()})
          .inFilter('id', belumDitutup);
    } catch (e) {
      debugPrint('Tutup survei dilewati: $e');
    }
  }
}

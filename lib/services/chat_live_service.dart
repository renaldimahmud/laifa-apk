import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_group.dart';
import 'chat_service.dart';

/// Cache di memori + langganan realtime untuk obrolan.
///
/// Menggantikan tiga polling lama yang membuat obrolan terasa "reload terus":
/// ruang chat menembak ulang 100 pesan tiap 2 detik (dan stream-nya dibuat
/// ulang di dalam `build`), daftar chat mengambil 500+200 baris tiap 3 detik,
/// dan lencana belum dibaca dua kueri tiap 4 detik.
///
/// Aturan yang dipegang:
///  - **satu langganan per ruang**, dibuat saat ada yang menonton dan dilepas
///    saat tidak ada — cache-nya tetap tinggal supaya membuka lagi sekejap;
///  - **satu pipeline per pengguna** untuk daftar + lencana, dengan dua
///    tampilan broadcast yang berbagi saluran realtime;
///  - penyegaran penuh berkala (15 dtk ruang, 30 dtk daftar) sebagai jaring
///    pengaman bila realtime mati — bukan sebagai sumber utama.
///
/// Catatan penting: proyek ini **sengaja tidak** menyalakan
/// `replica identity full` pada `chat_messages` (lihat
/// supabase/enable_chat_realtime.sql). Akibatnya sunting/tarik/hapus dari
/// perangkat lain tidak datang lewat realtime, melainkan lewat penyegaran
/// berkala di atas. Itu pertukaran yang dipilih sadar: dengan identity penuh,
/// isi pesan yang sudah ditarik ikut terkirim ke setiap pelanggan realtime,
/// dan anon key tertanam di APK.
class ChatLiveService {
  ChatLiveService._();

  /// Jumlah ruang yang cache-nya disimpan. Ruang yang sedang ditonton tidak
  /// pernah dibuang; yang paling lama tidak dipakai dibuang lebih dulu.
  static const int kBatasRuangCache = 8;

  static final Map<String, ChatRoomLive> _ruang = <String, ChatRoomLive>{};
  static final Map<String, ChatListLive> _daftar = <String, ChatListLive>{};

  static ChatRoomLive ruang(String roomId) {
    final kunci = roomId.trim();
    final sudahAda = _ruang.remove(kunci);
    if (sudahAda != null) {
      _ruang[kunci] = sudahAda; // sentuh: jadi yang terbaru
      return sudahAda;
    }

    final baru = ChatRoomLive(kunci);
    _ruang[kunci] = baru;
    if (_ruang.length > kBatasRuangCache) {
      final usang = _ruang.entries
          .where((e) => !e.value.sedangDitonton)
          .map((e) => e.key)
          .take(_ruang.length - kBatasRuangCache)
          .toList();
      for (final k in usang) {
        _ruang.remove(k)?.buang();
      }
    }
    return baru;
  }

  static ChatListLive daftar(String npm) =>
      _daftar.putIfAbsent(npm.trim(), () => ChatListLive(npm.trim()));

  /// Dipanggil saat pengguna berganti atau keluar. Cache pesan orang lain
  /// tidak boleh tertinggal untuk pengguna berikutnya di perangkat yang sama.
  static void lupakanSemua() {
    for (final r in _ruang.values) {
      r.buang();
    }
    _ruang.clear();
    for (final d in _daftar.values) {
      d.buang();
    }
    _daftar.clear();
  }
}

/// Keadaan hidup satu ruang obrolan.
class ChatRoomLive {
  ChatRoomLive(this.ruangId) {
    _keluar = StreamController<List<ChatMessage>>.broadcast(
      onListen: _mulai,
      onCancel: _berhenti,
    );
  }

  final String ruangId;

  late final StreamController<List<ChatMessage>> _keluar;
  final List<ChatMessage> _pesan = <ChatMessage>[];

  /// Baris yang datang selagi pengambilan awal berjalan; diterapkan sesudahnya
  /// supaya pesan yang masuk di celah itu tidak hilang.
  final List<Map<String, dynamic>> _buffer = <Map<String, dynamic>>[];
  final Set<String> _bufferHapus = <String>{};

  RealtimeChannel? _kanal;

  /// Nomor topik: setiap langganan baru memakai nama unik, supaya kanal lama
  /// yang sedang dilepas tidak bertabrakan dengan kanal baru bernama sama.
  int _topik = 0;

  Timer? _timer;
  bool _aktif = false;
  bool _memuat = false;
  bool _dariServer = false;
  List<ChatMessage>? _terakhirEmit;

  SupabaseClient get _client => Supabase.instance.client;

  /// Data ini sudah pernah datang dari server (bukan hanya cache lama).
  /// Dipakai layar untuk menunda gulir awal sampai isi yang benar tersedia.
  bool get dariServer => _dariServer;

  bool get sedangDitonton => _aktif;

  Stream<List<ChatMessage>> get aliran => _keluar.stream;

  List<ChatMessage> get pesan => List<ChatMessage>.unmodifiable(_pesan);

  // ── Daur hidup ──────────────────────────────────────────────────────────

  void _mulai() {
    if (_aktif) return;
    _aktif = true;

    // Langganan dipasang SEBELUM pengambilan awal: pesan yang masuk di
    // antaranya masuk ke buffer, bukan hilang.
    _pasangKanal();
    if (_pesan.isNotEmpty) _kirimEmit(paksa: true);
    unawaited(_muatPenuh());
    _timer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(_muatPenuh(senyap: true)),
    );
  }

  void _berhenti() {
    if (!_aktif) return;
    _aktif = false;
    _timer?.cancel();
    _timer = null;
    _lepasKanal();
    _buffer.clear();
    _bufferHapus.clear();
  }

  /// Membuang cache dan menutup stream (dipakai saat keluar/pengguna berganti).
  void buang() {
    _berhenti();
    _pesan.clear();
    if (!_keluar.isClosed) _keluar.close();
  }

  // ── Realtime ────────────────────────────────────────────────────────────

  void _pasangKanal() {
    if (_kanal != null) return;
    final kanal = _client.channel('chat-ruang:$ruangId:${++_topik}');
    kanal.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'chat_messages',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'room_id',
        value: ruangId,
      ),
      callback: (payload) => _terimaPayload(payload),
    );
    kanal.subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.closed ||
          status == RealtimeSubscribeStatus.timedOut) {
        // Sengaja TIDAK diteruskan sebagai error stream: layar ruang akan
        // mengganti seluruh percakapan dengan layar galat, padahal yang mati
        // hanyalah pembaruan seketika. Jaring pengaman 15 detik tetap jalan.
        debugPrint('Realtime ruang $ruangId tidak aktif ($status): $error');
      }
    });
    _kanal = kanal;
  }

  void _lepasKanal() {
    final kanal = _kanal;
    _kanal = null;
    if (kanal != null) unawaited(_client.removeChannel(kanal));
  }

  void _terimaPayload(PostgresChangePayload payload) {
    if (payload.eventType == PostgresChangeEvent.delete) {
      final id = payload.oldRecord['id']?.toString() ?? '';
      if (id.isEmpty) return;
      if (_memuat) {
        _bufferHapus.add(id);
      } else if (_pesan.any((m) => m.id == id)) {
        _pesan.removeWhere((m) => m.id == id);
        _kirimEmit();
      }
      return;
    }

    final baris = Map<String, dynamic>.from(payload.newRecord);
    if (_memuat) {
      _buffer.add(baris);
      return;
    }
    _gabungBaris(baris);
  }

  // ── Pengambilan data ────────────────────────────────────────────────────

  Future<void> _muatPenuh({bool senyap = false}) async {
    if (_memuat) return;
    _memuat = true;
    try {
      final res = await _client
          .from('chat_messages')
          .select()
          .eq('room_id', ruangId)
          .order('created_at', ascending: false)
          .limit(ChatService.kBatasPesanPerRuang);
      final rows = List<Map<String, dynamic>>.from(res);

      // Realtime yang datang selama permintaan ikut diterapkan sesudahnya.
      final buffer = List<Map<String, dynamic>>.from(_buffer);
      final bufferHapus = Set<String>.from(_bufferHapus);
      _buffer.clear();
      _bufferHapus.clear();

      final perId = <String, ChatMessage>{};
      for (final r in <Map<String, dynamic>>[...rows, ...buffer]) {
        final m = ChatMessage.fromMap(r);
        if (m.id.isEmpty) continue;
        perId[m.id] = m;
      }
      for (final id in bufferHapus) {
        perId.remove(id);
      }

      _pesan
        ..clear()
        ..addAll(perId.values.toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt)));
      _batasiPesan();
      _dariServer = true;
      _kirimEmit(paksa: !senyap);
    } catch (e) {
      // Gagal menyegarkan bukan alasan mengosongkan layar: cache lama tetap
      // dipakai, dan jaring pengaman akan mencoba lagi.
      debugPrint('Ruang $ruangId gagal dimuat (cache dipertahankan): $e');
    } finally {
      _memuat = false;
    }
  }

  /// Menyegarkan sekarang juga — dipakai sesudah sunting/tarik/hapus/survei,
  /// yang barisnya tidak bisa diturunkan hanya dari `created_at`.
  void segarkanSekarang() => unawaited(_muatPenuh());

  // ── Perubahan lokal (sesudah menulis dari perangkat ini) ────────────────

  void sisipkan(ChatMessage pesan) {
    if (pesan.id.isEmpty) return;
    _gabungPesan(pesan);
  }

  void terapkanPerubahan({
    List<ChatMessage> ganti = const <ChatMessage>[],
    List<String> hapus = const <String>[],
  }) {
    if (hapus.isNotEmpty) {
      final set = hapus.toSet();
      _pesan.removeWhere((m) => set.contains(m.id));
    }
    for (final m in ganti) {
      _pesan.removeWhere((lama) => lama.id == m.id);
      _pesan.add(m);
    }
    _urutkanBatasi();
    _kirimEmit();
  }

  // ── Bagian dalam ────────────────────────────────────────────────────────

  void _gabungBaris(Map<String, dynamic> baris) {
    final pesan = ChatMessage.fromMap(baris);
    if (pesan.id.isEmpty) return;
    _gabungPesan(pesan);
  }

  void _gabungPesan(ChatMessage pesan) {
    _pesan.removeWhere((m) => m.id == pesan.id);
    _pesan.add(pesan);
    _urutkanBatasi();
    _kirimEmit();
  }

  void _urutkanBatasi() {
    _pesan.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    _batasiPesan();
  }

  void _batasiPesan() {
    final lebih = _pesan.length - ChatService.kBatasPesanPerRuang;
    if (lebih > 0) _pesan.removeRange(0, lebih);
  }

  void _kirimEmit({bool paksa = false}) {
    if (_keluar.isClosed) return;
    final salinan = List<ChatMessage>.unmodifiable(_pesan);
    final lama = _terakhirEmit;
    _terakhirEmit = salinan;
    if (!paksa && lama != null && ChatService.pesanTampilanSama(lama, salinan)) {
      return;
    }
    _keluar.add(salinan);
  }
}

/// Keadaan hidup daftar obrolan + lencana belum dibaca untuk satu pengguna.
class ChatListLive {
  ChatListLive(this.npm) {
    _daftarKeluar = StreamController<List<Map<String, dynamic>>>.broadcast(
      onListen: _tambahPendengar,
      onCancel: _kurangiPendengar,
    );
    _angkaKeluar = StreamController<int>.broadcast(
      onListen: _tambahPendengar,
      onCancel: _kurangiPendengar,
    );
  }

  final String npm;

  late final StreamController<List<Map<String, dynamic>>> _daftarKeluar;
  late final StreamController<int> _angkaKeluar;

  List<Map<String, dynamic>> _gabungan = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _keanggotaan = const <Map<String, dynamic>>[];
  int _belumDibaca = 0;

  /// Bagian 1:1 dari [_belumDibaca], disimpan terpisah supaya saat status baca
  /// grup berubah, hitungan 1:1 tidak ikut hilang.
  int _belumDibaca1Lain = 0;
  int? _sidikDaftar;
  int? _angkaTerakhir;

  RealtimeChannel? _kanal;
  String _tandaKanal = '';
  int _topik = 0;
  Timer? _timer;
  Timer? _debounce;
  int _pendengar = 0;
  int _generasi = 0;
  bool _aktif = false;
  bool _sedangMuat = false;

  SupabaseClient get _client => Supabase.instance.client;

  Stream<List<Map<String, dynamic>>> get aliranDaftar => _daftarKeluar.stream;
  Stream<int> get aliranAngka => _angkaKeluar.stream;

  /// Nilai terakhir yang sudah dihitung.
  ///
  /// Stream broadcast TIDAK memutar ulang emisi untuk pendengar yang datang
  /// terlambat — dan di sini itu nyata: pipeline dimulai oleh lencana di dock
  /// saat beranda dibuka, sedangkan tab Chat baru berlangganan ketika dibuka.
  /// Tanpa nilai awal ini, tab Chat tampil dengan daftar kosong (tanpa pesan
  /// terakhir) sampai ada pesan baru atau penyegaran 30 detik — dan penyegaran
  /// itu pun tidak mengirim apa-apa bila datanya tidak berubah.
  List<Map<String, dynamic>> get daftarSekarang => _gabungan;
  int? get angkaSekarang => _angkaTerakhir;

  // ── Daur hidup (dihitung dari kedua tampilan) ───────────────────────────

  void _tambahPendengar() {
    _pendengar++;
    if (_pendengar == 1) _mulai();
  }

  void _kurangiPendengar() {
    _pendengar--;
    if (_pendengar <= 0) {
      _pendengar = 0;
      _berhenti();
    }
  }

  void _mulai() {
    if (_aktif) return;
    _aktif = true;
    if (_gabungan.isNotEmpty) _emitDaftar(paksa: true);
    if (_angkaTerakhir != null) _emitAngka(paksa: true);
    unawaited(_segarkanPenuh());
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_segarkanPenuh()),
    );
  }

  void _berhenti() {
    if (!_aktif) return;
    _aktif = false;
    _timer?.cancel();
    _timer = null;
    _debounce?.cancel();
    _debounce = null;
    _lepasKanal();
  }

  void buang() {
    _berhenti();
    if (!_daftarKeluar.isClosed) _daftarKeluar.close();
    if (!_angkaKeluar.isClosed) _angkaKeluar.close();
  }

  /// Dipanggil ruang chat sesudah menandai pesan terbaca, supaya lencana turun
  /// tanpa menunggu penyegaran 30 detik.
  void laporTerbaca({required String roomId, DateTime? lastReadAt}) {
    if (lastReadAt != null) {
      // Grup: status baca ada di keanggotaan, bukan di kolom pesan.
      final groupId = groupIdFromChatRoomId(roomId);
      if (groupId != null) {
        _keanggotaan = [
          for (final m in _keanggotaan)
            m['room_id']?.toString() == groupId
                ? {...m, 'last_read_at': lastReadAt.toUtc().toIso8601String()}
                : m,
        ];
        _belumDibaca = _belumDibaca1Lain + _hitungGrup();
        _emitAngka();
      }
    }
    _sinyal();
  }

  // ── Penyegaran ──────────────────────────────────────────────────────────

  void _sinyal() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      unawaited(_segarkanPenuh());
    });
  }

  Future<void> _segarkanPenuh() async {
    if (_sedangMuat) {
      _sinyal(); // coba lagi sesudah yang berjalan selesai
      return;
    }
    _sedangMuat = true;
    final generasi = ++_generasi;
    try {
      final langsung = await _client
          .from('chat_messages')
          .select()
          .or('sender_npm.eq.$npm,receiver_npm.eq.$npm')
          .order('created_at', ascending: false)
          .limit(500);

      final anggota = await _client
          .from('chat_group_members')
          .select('room_id, last_read_at')
          .eq('npm', npm);
      final keanggotaan = List<Map<String, dynamic>>.from(anggota);

      // `chat_messages.room_id` untuk grup berbentuk 'group_<uuid>', sedangkan
      // keanggotaan menyimpan UUID-nya. Tanpa terjemahan ini, pesan grup tidak
      // pernah ikut terbaca.
      final rooms = keanggotaan
          .map((e) => groupChatRoomId(e['room_id'].toString()))
          .toList();
      final grup = rooms.isEmpty
          ? const <dynamic>[]
          : await _client
              .from('chat_messages')
              .select()
              .inFilter('room_id', rooms)
              .order('created_at', ascending: false)
              .limit(200);

      final belumDibaca = await _hitungBelumDibaca();

      if (!_aktif || generasi != _generasi) return; // hasil lama, buang

      _keanggotaan = keanggotaan;
      _belumDibaca1Lain = belumDibaca.satuLain;
      _belumDibaca = belumDibaca.total;
      _gabungan = <Map<String, dynamic>>[
        ...List<Map<String, dynamic>>.from(langsung),
        ...List<Map<String, dynamic>>.from(grup),
      ]..sort(ChatService.bandingkanWaktuTurun);
      if (_gabungan.length > 500) {
        _gabungan = _gabungan.sublist(0, 500);
      }

      _pastikanKanal(rooms);
      _emitDaftar();
      _emitAngka();
    } catch (e) {
      debugPrint('Daftar chat gagal disegarkan: $e');
    } finally {
      _sedangMuat = false;
    }
  }

  /// Hitungan 1:1 dibuat EKSAK lewat kueri hitung, bukan dari jendela 500
  /// baris: pesan dari percakapan lain bisa mendorong baris belum dibaca keluar
  /// dari jendela, dan lencana akan kurang dari kenyataan.
  Future<({int satuLain, int total})> _hitungBelumDibaca() async {
    var satuLain = 0;
    try {
      final res = await _client
          .from('chat_messages')
          .select('id')
          .eq('receiver_npm', npm)
          .eq('is_read', false)
          .limit(1)
          .count(CountOption.exact);
      satuLain = res.count;
    } catch (e) {
      debugPrint('Hitung belum dibaca 1:1 gagal: $e');
    }
    return (satuLain: satuLain, total: satuLain + _hitungGrup());
  }

  int _hitungGrup() {
    var total = 0;
    for (final m in _keanggotaan) {
      final chatRoomId = groupChatRoomId(m['room_id'].toString());
      // WAJIB disaring per ruang: groupUnreadCount menghitung seluruh baris
      // yang diberikan, jadi tanpa filter ini pesan grup lain ikut terhitung.
      final rows = _gabungan
          .where((r) => r['room_id']?.toString() == chatRoomId)
          .toList();
      total += ChatService.groupUnreadCount(
        rows,
        myNpm: npm,
        lastReadAt: DateTime.tryParse(m['last_read_at']?.toString() ?? ''),
      );
    }
    return total;
  }

  // ── Realtime ────────────────────────────────────────────────────────────

  void _pastikanKanal(List<String> rooms) {
    final tanda = rooms.join('|');
    if (_kanal != null && tanda == _tandaKanal) return;
    _lepasKanal();
    if (rooms.isEmpty) {
      // Tetap pasang kanal 1:1 walau tidak punya grup.
      _tandaKanal = '';
    } else {
      _tandaKanal = tanda;
    }

    void ikut(PostgresChangeFilter filter) {
      _kanal!.onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'chat_messages',
        filter: filter,
        callback: (_) => _sinyal(),
      );
    }

    _kanal = _client.channel('daftar-chat:$npm:${++_topik}');
    ikut(PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'receiver_npm',
      value: npm,
    ));
    ikut(PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'sender_npm',
      value: npm,
    ));

    // Server menerima paling banyak 100 nilai per filter `in`.
    for (final potong in _potong(rooms, 100)) {
      ikut(PostgresChangeFilter(
        type: PostgresChangeFilterType.inFilter,
        column: 'room_id',
        value: potong,
      ));
    }

    _kanal!.subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.closed ||
          status == RealtimeSubscribeStatus.timedOut) {
        debugPrint('Realtime daftar chat tidak aktif ($status): $error');
      }
    });
  }

  void _lepasKanal() {
    final kanal = _kanal;
    _kanal = null;
    if (kanal != null) unawaited(_client.removeChannel(kanal));
  }

  static List<List<String>> _potong(List<String> nilai, int ukuran) {
    final hasil = <List<String>>[];
    for (var i = 0; i < nilai.length; i += ukuran) {
      final akhir = (i + ukuran < nilai.length) ? i + ukuran : nilai.length;
      hasil.add(nilai.sublist(i, akhir));
    }
    return hasil;
  }

  // ── Emisi ───────────────────────────────────────────────────────────────

  void _emitDaftar({bool paksa = false}) {
    if (_daftarKeluar.isClosed) return;
    final sidik = Object.hashAll(_gabungan.map((r) => Object.hash(
          r['id'],
          r['is_read'],
          r['content'],
          r['created_at'],
          r['attachment_type'],
        )));
    if (!paksa && _sidikDaftar == sidik) return;
    _sidikDaftar = sidik;
    _daftarKeluar.add(_gabungan);
  }

  void _emitAngka({bool paksa = false}) {
    if (_angkaKeluar.isClosed) return;
    if (!paksa && _angkaTerakhir == _belumDibaca) return;
    _angkaTerakhir = _belumDibaca;
    _angkaKeluar.add(_belumDibaca);
  }
}

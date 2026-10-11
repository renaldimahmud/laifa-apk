import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/chat_sticker.dart';
import '../utils/sticker_rules.dart';

/// Katalog stiker obrolan. Gaya `ChatService` dan `ChatPollService`: metode
/// statis, tanpa keadaan.
class ChatStickerService {
  static final SupabaseClient _client = Supabase.instance.client;

  static const String _bucket = 'campus-media';

  /// Awalan folder di dalam bucket. Stiker sengaja tidak bercampur dengan
  /// lampiran obrolan (`chat/...`) supaya berkas yang dipakai bersama ini bisa
  /// ditelusuri dan dibersihkan sendiri.
  static const String _prefix = 'stickers';

  /// Batas jumlah stiker yang dibaca sekali jalan. Grid pemilih memuat
  /// seluruhnya, jadi harus ada batasnya.
  static const int _batas = 300;

  /// Cache memori.
  ///
  /// Ada supaya membuka lembar pemilih untuk kedua kalinya dalam satu sesi
  /// tidak memuat ulang apa pun — inilah bagian "ringan"-nya. Isinya sengaja
  /// tidak ditulis ke `shared_preferences`: katalog bisa berubah kapan saja
  /// dari layar Admin, dan grid yang basi lebih membingungkan daripada grid
  /// yang memuat sedetik.
  static List<ChatSticker>? _cache;

  /// Membaca katalog stiker beserta penanda apakah pembacaannya GAGAL.
  ///
  /// SELURUH galat ditelan, tidak dilempar. Ini bukan kelalaian: pada database
  /// yang belum menjalankan `supabase/chat_stickers.sql`, melempar galat
  /// berarti setiap kali lembar pemilih dibuka pengguna melihat ruang obrolan
  /// yang terasa rusak.
  ///
  /// Tetapi "gagal membaca" dan "papannya memang kosong" adalah dua keadaan
  /// yang berbeda, dan menampilkan keduanya sebagai "Belum ada stiker" berarti
  /// memberi tahu semua orang hal yang tidak benar — padahal papannya bisa
  /// penuh dan servernya yang tidak terjangkau. Karena itu [gagal] ikut
  /// dikembalikan, supaya layarnya bisa membedakan keduanya.
  ///
  /// Bila pembacaan gagal padahal cache sudah ada, cache lama yang dipakai:
  /// stiker kemarin masih lebih berguna daripada layar kosong. [gagal] tetap
  /// bernilai true supaya pemanggil tahu isinya bukan yang terbaru.
  static Future<({List<ChatSticker> data, bool gagal})> bacaKatalog({
    bool force = false,
  }) async {
    if (!force && _cache != null) return (data: _cache!, gagal: false);

    try {
      final res = await _client
          .from('chat_stickers')
          .select()
          .order('created_at', ascending: false)
          .limit(_batas);

      final daftar = (res as List)
          .map((e) => ChatSticker.fromMap(Map<String, dynamic>.from(e as Map)))
          // Stiker tanpa URL tidak bisa digambar sama sekali — di grid ia jadi
          // lubang kosong yang membingungkan, di obrolan jadi kotak gagal-muat.
          .where((s) => s.bisaDipakai)
          .toList();

      _cache = daftar;
      return (data: daftar, gagal: false);
    } catch (e) {
      debugPrint('Katalog stiker tidak terbaca: $e');
      return (data: _cache ?? const <ChatSticker>[], gagal: true);
    }
  }

  /// Membuang cache supaya pembacaan berikutnya mengambil yang terbaru.
  static void lupakanCache() => _cache = null;

  /// Mengunggah satu stiker baru, lalu menambahkan barisnya ke katalog.
  ///
  /// Berbeda dari [bacaKatalog], galat di sini DILEMPAR, bukan ditelan: yang
  /// memanggil adalah admin di layar Admin, dan ia harus tahu kalau berkasnya
  /// ditolak atau unggahannya gagal.
  ///
  /// Mengembalikan stiker beserta penanda [sudahAda]. Berkas yang isinya sama
  /// persis menghasilkan kunci penyimpanan yang sama (lihat [kunciStiker]),
  /// jadi gambar yang sama tidak pernah menempati dua berkas — tetapi ia tetap
  /// akan menjadi DUA baris katalog kalau tidak diperiksa. Akibatnya admin
  /// melihat stiker kembar di papan tanpa sebab yang jelas.
  static Future<({ChatSticker stiker, bool sudahAda})> uploadSticker({
    required Uint8List bytes,
    required String nama,
    required String uploadedBy,
    String uploadedByName = '',
  }) async {
    final periksa = periksaStiker(bytes: bytes, namaBerkas: nama);
    final galat = periksa.galat;
    if (galat != null) throw Exception(galat);

    final kunci = periksa.kunci!;
    final jenis = periksa.jenis!;
    final path = '$_prefix/$kunci';

    // URL-nya sudah pasti SEBELUM berkasnya diunggah: kuncinya diturunkan dari
    // isi berkas, bukan dari sesuatu yang baru diketahui setelah unggahan.
    // Karena itu pemeriksaan kembar bisa didahulukan — dan memang harus, sebab
    // memeriksanya setelah unggahan berarti mengirim ulang sampai 512 KB hanya
    // untuk diberi tahu bahwa gambarnya sudah ada di papan.
    final url = _client.storage.from(_bucket).getPublicUrl(path);

    try {
      final lama = await _client
          .from('chat_stickers')
          .select()
          .eq('image_url', url)
          .limit(1)
          .maybeSingle();
      if (lama != null) {
        return (
          stiker: ChatSticker.fromMap(Map<String, dynamic>.from(lama)),
          sudahAda: true,
        );
      }
    } catch (e) {
      // Pemeriksaan ini hanya penjaga kerapian. Kalau gagal, unggahan tetap
      // dilanjutkan — menolak menambah stiker hanya karena pemeriksaan
      // duplikatnya bermasalah itu jauh lebih merugikan. Yang menahan baris
      // kembar sungguhan adalah indeks unik di supabase/chat_stickers.sql.
      debugPrint('Pemeriksaan stiker kembar dilewati: $e');
    }

    await _client.storage.from(_bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            // Kunci penyimpanannya diturunkan dari isi berkas, jadi isi yang
            // ada di sebuah URL TIDAK MUNGKIN berubah. Itu yang membuat umur
            // cache selama setahun aman, dan itulah yang membuat grid stiker
            // tidak perlu diunduh ulang tiap sesi.
            cacheControl: '31536000',
            upsert: true,
            // Dipasang eksplisit, tidak diserahkan pada tebakan dari ekstensi
            // jalur: Content-Type yang salah membuat gambar tampil sebagai
            // kotak kosong di peramban, tanpa pesan galat yang berarti.
            contentType: mimeGambar(jenis),
          ),
        );

    final label = nama.trim().isEmpty ? 'Stiker' : nama.trim();
    final sekarang = DateTime.now().toUtc().toIso8601String();

    try {
      final baris = await _client
          .from('chat_stickers')
          .insert({
            'nama': label,
            'image_url': url,
            'uploaded_by': uploadedBy,
            'uploaded_by_name': uploadedByName,
            'created_at': sekarang,
          })
          .select()
          .single();

      _cache = null;
      return (
        stiker: ChatSticker.fromMap(Map<String, dynamic>.from(baris)),
        sudahAda: false,
      );
    } on PostgrestException catch (e) {
      // 23505 = pelanggaran indeks unik (image_url). Hanya mungkin terjadi
      // kalau dua admin menekan unggah nyaris bersamaan, sehingga pemeriksaan
      // di atas sama-sama lolos. Hasilnya tetap benar: stiker yang diminta
      // sudah ada di papan, jadi kembalikan barisnya, bukan galat.
      if (e.code != '23505') rethrow;
      final lama = await _client
          .from('chat_stickers')
          .select()
          .eq('image_url', url)
          .limit(1)
          .maybeSingle();
      if (lama == null) rethrow;
      return (
        stiker: ChatSticker.fromMap(Map<String, dynamic>.from(lama)),
        sudahAda: true,
      );
    }
  }

  /// Menghapus satu stiker dari katalog.
  ///
  /// HANYA barisnya. Berkasnya di penyimpanan sengaja DIBIARKAN.
  ///
  /// Ini bukan kelalaian, melainkan konsekuensi langsung dari cara stiker
  /// dikirim: setiap pesan stiker menunjuk URL yang sama, dan pesan lama tidak
  /// bisa disunting lagi. Menghapus berkasnya berarti mematahkan gambar pada
  /// semua percakapan yang pernah memakai stiker itu — termasuk percakapan
  /// orang lain yang tidak tahu apa-apa. Berkas yatim sebesar 200 KB jauh lebih
  /// murah daripada riwayat obrolan yang rusak.
  /// Mengembalikan true bila ada baris yang benar-benar terhapus.
  ///
  /// `.select()` sengaja dirantai: tanpa itu PostgREST menjawab 204 walau TIDAK
  /// ada satu pun baris yang cocok — id yang salah, atau stiker yang sudah
  /// terhapus dari perangkat lain. Layar Admin lalu melaporkan "dihapus" untuk
  /// stiker yang sebenarnya masih di papan, dan menampilkannya kembali pada
  /// pemuatan berikutnya tanpa sebab yang bisa ditelusuri.
  static Future<bool> deleteSticker(String id) async {
    final bersih = id.trim();
    if (bersih.isEmpty) return false;
    final baris = await _client
        .from('chat_stickers')
        .delete()
        .eq('id', bersih)
        .select();
    _cache = null;
    return (baris as List).isNotEmpty;
  }
}

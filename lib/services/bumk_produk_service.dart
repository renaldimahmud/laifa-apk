import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/chat_produk.dart';
import '../utils/image_pick.dart';

/// Urusan iklan BUMK yang dipakai LEBIH dari satu layar: mengunggah fotonya,
/// dan membaca satu iklan beserta ringkasannya.
///
/// Sebelumnya pengunggah foto hanya ada di dalam layar marketplace. Kartu
/// barang di obrolan perlu membuka rincian iklan yang sama, dan layar rincian
/// itu memang menuntut fungsi pengunggah — kalau dibiarkan di layar
/// marketplace, satu-satunya jalan adalah menyalinnya, dan dua salinan
/// pengunggah berarti dua tempat yang bisa menyimpang.
class BumkProdukService {
  static final SupabaseClient _client = Supabase.instance.client;

  static const String kBucketFoto = 'campus-media';

  /// Ringkasan iklan yang sudah pernah dibaca, dipakai kartu barang di
  /// riwayat obrolan.
  ///
  /// WAJIB di-cache: daftar pesan di ruang obrolan menyegar sendiri tiap 2
  /// detik, dan tanpa cache ini setiap kartu barang menembak server 30 kali
  /// per menit — untuk data yang praktis tidak berubah.
  static final Map<String, RingkasanProduk> _ringkasan = {};

  /// Id iklan yang SUDAH dipastikan tidak ada lagi di database.
  ///
  /// Dibedakan dari kegagalan jaringan: yang tidak ada boleh dicap "Iklan
  /// sudah tidak ada" di kartunya, sedangkan kegagalan jaringan tidak — dan
  /// tidak ikut disimpan, supaya percobaan berikutnya masih menembak server.
  static final Set<String> _sudahTidakAda = {};

  /// Ringkasan iklan yang sudah ada di cache, tanpa menyentuh server.
  static RingkasanProduk? getRingkasanTersimpan(String id) =>
      _ringkasan[id.trim()];

  /// Apakah iklan ini sudah dipastikan terhapus dari database.
  static bool sudahTidakAda(String id) => _sudahTidakAda.contains(id.trim());

  /// Membaca baris lengkap satu iklan, atau null bila iklannya tidak ada.
  static Future<Map<String, dynamic>?> fetchProduk(String id) async {
    final bersih = id.trim();
    if (bersih.isEmpty) return null;
    try {
      final res = await _client
          .from('bumk_products')
          .select()
          // `id` di tabel ini bertipe integer; PostgREST menerima angka dalam
          // bentuk teks, jadi tidak perlu diubah dulu di sini.
          .eq('id', bersih)
          .maybeSingle();
      if (res == null) {
        _sudahTidakAda.add(bersih);
        return null;
      }
      return Map<String, dynamic>.from(res);
    } catch (e) {
      debugPrint('Iklan BUMK tidak terbaca: $e');
      return null;
    }
  }

  /// Ringkasan iklan untuk kartu barang, beserta pengisian cache-nya.
  static Future<RingkasanProduk?> fetchRingkasan(String id) async {
    final bersih = id.trim();
    if (bersih.isEmpty) return null;

    final tersimpan = _ringkasan[bersih];
    if (tersimpan != null) return tersimpan;
    if (_sudahTidakAda.contains(bersih)) return null;

    final baris = await fetchProduk(bersih);
    if (baris == null) return null;

    final ringkasan = ringkasanProduk(baris, idFallback: bersih);
    _ringkasan[bersih] = ringkasan;
    return ringkasan;
  }

  /// Mengunggah satu foto barang, mengembalikan URL publiknya.
  ///
  /// Menerima ISI BERKAS, bukan `File`: `dart:io` tidak berfungsi di web,
  /// sehingga mengunggah foto barang dulu mati di PWA. Ekstensinya ditebak
  /// dari isi berkasnya, sebab daftar foto di layar pemasangan hanya
  /// menyimpan byte-nya tanpa nama.
  static Future<String?> uploadFotoProduk(Uint8List bytes, String userId) async {
    try {
      final ekstensi = imageExtensionFromBytes(bytes);
      final namaSimpan =
          'bumk_${DateTime.now().millisecondsSinceEpoch}_${userId}_${bytes.length}.$ekstensi';
      final jalur = 'bumk/$namaSimpan';

      await _client.storage.from(kBucketFoto).uploadBinary(jalur, bytes);
      return _client.storage.from(kBucketFoto).getPublicUrl(jalur);
    } catch (e) {
      debugPrint('Error upload foto BUMK: $e');
      return null;
    }
  }
}

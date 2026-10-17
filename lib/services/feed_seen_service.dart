import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/feed_seen_store.dart';

/// Jejak kiriman yang sudah dilihat pemakai, disimpan di perangkat.
///
/// Satu instance per User ID, dan instance itu DIPAKAI BERSAMA oleh semua
/// beranda yang hidup pada saat yang sama: `home_screen.dart`,
/// `group_partition_screen.dart`, dan `admin_moderation_home.dart` masing-
/// masing membuat `FeedScreen`. Kalau tiap layar punya peta sendiri, layar
/// yang menulis terakhir akan menghapus jejak layar lain tanpa satu pun galat.
///
/// Sandi/identitas tidak terlibat: yang disimpan hanyalah "id kiriman ini
/// pernah tampil di layar pada waktu X". Tidak ada yang dikirim ke server.
class FeedSeenService {
  FeedSeenService._(this.npm);

  static final Map<String, FeedSeenService> _perPengguna =
      <String, FeedSeenService>{};

  /// Instance untuk [npm] — sama objeknya di setiap pemanggilan.
  static FeedSeenService untuk(String npm) {
    final kunci = npm.trim();
    return _perPengguna.putIfAbsent(kunci, () => FeedSeenService._(kunci));
  }

  /// Dipakai test agar keadaan statis tidak bocor antar uji.
  @visibleForTesting
  static void lupakanSemua() => _perPengguna.clear();

  static const String _awalanKunci = 'seen_feed_posts_';

  /// Satu tulis untuk sekumpulan kartu yang terlihat, bukan satu tulis per
  /// kartu: menggulir satu layar penuh bisa menandai belasan kiriman sekaligus.
  static const Duration jedaSimpan = Duration(seconds: 2);

  final String npm;

  Map<String, DateTime> _jejak = <String, DateTime>{};
  bool _sudahDimuat = false;
  Future<void>? _muatBerjalan;
  Timer? _timerSimpan;
  bool _kotor = false;

  /// Salinan jejak di memori. Baca langsung; jangan diubah dari luar.
  Map<String, DateTime> get jejak => _jejak;

  /// false untuk npm kosong: tidak ada yang bisa disimpan, dan menulis kunci
  /// kosong hanya menambah sampah di prefs.
  bool get bisaDipakai => npm.isNotEmpty;

  String get _kunciPrefs => '$_awalanKunci$npm';

  /// Memuat jejak sekali. Pemanggilan berikutnya memakai peta di memori.
  Future<void> muat() {
    if (_sudahDimuat) return Future<void>.value();
    return _muatBerjalan ??= _muatSekali();
  }

  Future<void> _muatSekali() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _jejak = decodeJejakDilihat(prefs.getString(_kunciPrefs));
    } catch (e) {
      debugPrint('Jejak linimasa gagal dimuat (dianggap kosong): $e');
      _jejak = <String, DateTime>{};
    } finally {
      _sudahDimuat = true;
      _muatBerjalan = null;
    }
  }

  /// true bila [id] baru saja dilihat — tidak perlu timer kediaman lagi.
  bool sudahDilihatBaru(
    String id, {
    Duration dalam = const Duration(minutes: 1),
  }) {
    final waktu = _jejak[id.trim()];
    return waktu != null && DateTime.now().difference(waktu) < dalam;
  }

  /// Menandai satu kiriman sudah terlihat.
  ///
  /// Penulisan ke disk ditunda [jedaSimpan]; pemanggil tidak menunggu dan
  /// TIDAK memanggil `setState`, supaya urutan tidak bergerak saat menggulir.
  void tandai(String id, DateTime saat) {
    if (!bisaDipakai) return;
    final bersih = id.trim();
    if (bersih.isEmpty) return;
    _jejak = gabungJejakDilihat(_jejak, <String>[bersih], saat);
    _kotor = true;
    _timerSimpan?.cancel();
    _timerSimpan = Timer(jedaSimpan, () => unawaited(simpan()));
  }

  /// Menulis jejak sekarang juga (dipakai saat aplikasi ke latar atau
  /// pengguna berganti, supaya penundaan tidak menghilangkan tanda terakhir).
  Future<void> simpan() async {
    _timerSimpan?.cancel();
    _timerSimpan = null;
    if (!bisaDipakai || !_kotor) return;

    _kotor = false;
    final npmSaatIni = npm;
    final isi = encodeJejakDilihat(_jejak);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_awalanKunci$npmSaatIni', isi);
    } catch (e) {
      _kotor = true; // biar kesempatan berikutnya mencoba lagi
      debugPrint('Jejak linimasa gagal disimpan: $e');
    }
  }

  Future<void> flush() => simpan();
}

import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

/// Izin penyimpanan dan lokasi berkas untuk fitur unduh/simpan.
///
/// Android 11 ke atas melarang aplikasi menulis langsung ke folder publik
/// seperti `Download` lewat jalur berkas biasa, meskipun
/// `WRITE_EXTERNAL_STORAGE` sudah dideklarasikan. Karena itu, sebelum
/// menyimpan, aplikasi meminta "Akses semua berkas". Jika tetap ditolak,
/// berkas disimpan ke folder milik aplikasi supaya tidak pernah gagal total.
class StoragePermissionService {
  StoragePermissionService._();

  /// Meminta seluruh izin penyimpanan yang relevan. Hasil `false` bukan
  /// berarti penyimpanan mustahil — [simpanBerkas] masih punya cadangan
  /// folder aplikasi.
  static Future<bool> mintaIzin() async {
    if (!Platform.isAndroid) return true;

    // Android 11+ : satu-satunya jalan untuk menulis ke Download.
    var aksesSemua = false;
    try {
      var status = await Permission.manageExternalStorage.status;
      if (!status.isGranted) {
        status = await Permission.manageExternalStorage.request();
      }
      aksesSemua = status.isGranted;
    } catch (_) {
      // Android lama tidak mengenal izin ini; lanjut ke izin klasik.
    }

    // Android 13+ : izin baca foto/video/audio agar pemilih media dan
    // galeri tidak kosong di sebagian HP.
    var adaMedia = false;
    try {
      final media = await <Permission>[
        Permission.photos,
        Permission.videos,
        Permission.audio,
      ].request();
      adaMedia = media.values.any((s) => s.isGranted);
    } catch (_) {
      // Izin media tidak tersedia di versi Android sebelumnya.
    }

    // Android 10 ke bawah : izin penyimpanan klasik.
    var penyimpanan = false;
    try {
      var status = await Permission.storage.status;
      if (!status.isGranted) status = await Permission.storage.request();
      penyimpanan = status.isGranted;
    } catch (_) {
      // Diabaikan; penyimpanan ke folder aplikasi tetap bisa.
    }

    return aksesSemua || penyimpanan || adaMedia;
  }

  /// Menyimpan bytes ke folder Download bila diizinkan. Bila gagal, mencoba
  /// folder eksternal khusus aplikasi, lalu folder dokumen internal. Dengan
  /// begitu pengguna selalu mendapat berkas, di HP mana pun.
  static Future<File> simpanBerkas(List<int> bytes, String namaBerkas) async {
    final kandidat = <Directory>[];

    if (Platform.isAndroid) {
      final publik = Directory('/storage/emulated/0/Download');
      if (publik.existsSync()) kandidat.add(publik);
      final eksternal = await getExternalStorageDirectory();
      if (eksternal != null) kandidat.add(eksternal);
    }
    kandidat.add(await getApplicationDocumentsDirectory());

    Object? galatTerakhir;
    for (final dir in kandidat) {
      try {
        if (!dir.existsSync()) await dir.create(recursive: true);
        final file = File('${dir.path}/$namaBerkas');
        await file.writeAsBytes(bytes, flush: true);
        return file;
      } catch (e) {
        galatTerakhir = e;
      }
    }
    throw Exception('Tidak ada folder yang dapat ditulis: $galatTerakhir');
  }

  static Future<File> simpanTeks(String teks, String namaBerkas) async {
    final kandidat = <Directory>[];

    if (Platform.isAndroid) {
      final publik = Directory('/storage/emulated/0/Download');
      if (publik.existsSync()) kandidat.add(publik);
      final eksternal = await getExternalStorageDirectory();
      if (eksternal != null) kandidat.add(eksternal);
    }
    kandidat.add(await getApplicationDocumentsDirectory());

    Object? galatTerakhir;
    for (final dir in kandidat) {
      try {
        if (!dir.existsSync()) await dir.create(recursive: true);
        final file = File('${dir.path}/$namaBerkas');
        await file.writeAsString(teks, flush: true);
        return file;
      } catch (e) {
        galatTerakhir = e;
      }
    }
    throw Exception('Tidak ada folder yang dapat ditulis: $galatTerakhir');
  }
}

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/chat_sticker.dart';
import '../../services/chat_sticker_service.dart';
import '../../utils/sticker_rules.dart';
import '../../widgets/net_image.dart';

/// Kelola stiker obrolan.
///
/// Layar ini adalah SATU-SATUNYA tempat stiker ditambahkan — mahasiswa tidak
/// punya cara mengunggah apa pun. Batas itu ditegakkan di sini, bukan di
/// database: proyek ini tidak memakai Supabase Auth, jadi status admin tidak
/// ada di sisi server. Pengakuan lengkapnya ada di komentar BAGIAN C
/// `supabase/chat_stickers.sql`.
class AdminStickersScreen extends StatefulWidget {
  const AdminStickersScreen({super.key, this.adminNama = 'Admin'});

  /// Nama admin yang dicatat di kolom `uploaded_by`/`uploaded_by_name`.
  ///
  /// Dipakai untuk keduanya karena aplikasi ini tidak punya id admin sama
  /// sekali — `AdminService` hanya menyimpan nama. Kolom itu untuk penelusuran,
  /// bukan penjaga.
  final String adminNama;

  @override
  State<AdminStickersScreen> createState() => _AdminStickersScreenState();
}

class _AdminStickersScreenState extends State<AdminStickersScreen> {
  List<ChatSticker>? _stiker;
  bool _mengunggah = false;

  /// Pembacaan terakhir gagal. Dipakai hanya saat papannya tampak kosong —
  /// "katalognya tidak terbaca" dan "belum ada stiker" bukan keadaan yang sama,
  /// dan menyebut yang pertama sebagai yang kedua membuat admin mencari-cari
  /// stiker yang sebenarnya masih ada.
  bool _gagal = false;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    final hasil = await ChatStickerService.bacaKatalog(force: true);
    if (!mounted) return;
    setState(() {
      _stiker = hasil.data;
      _gagal = hasil.gagal;
    });
  }

  void _pesan(String teks, {bool galat = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(teks),
        backgroundColor: galat ? Colors.red.shade700 : null,
        duration: Duration(seconds: galat ? 6 : 3),
      ),
    );
  }

  // ── Tambah ────────────────────────────────────────────────────────────────

  Future<void> _tambah() async {
    if (_mengunggah) return;

    // Memakai file_picker, BUKAN image_picker.
    //
    // Dua alasannya nyata, bukan selera:
    //   * `ImagePicker.pickImage` dengan maxWidth/maxHeight/imageQuality —
    //     seperti yang dipakai lampiran obrolan — meng-encode ulang gambar
    //     menjadi JPEG di sisi plugin Android. Kanal alfa stiker ikut terbuang,
    //     sehingga stiker transparan tampil berlatar kotak.
    //   * Pemilih galeri Android 13+ sering tidak menampilkan berkas .webp
    //     yang ada di folder unduhan, padahal justru itu bentuk stiker yang
    //     paling banyak beredar.
    //
    // file_picker memakai SAF (GET_CONTENT), jadi tidak butuh izin penyimpanan
    // dan tidak mengubah AndroidManifest sama sekali.
    PlatformFile? berkas;
    try {
      berkas = await FilePicker.pickFile(
        dialogTitle: 'Pilih gambar stiker',
        type: FileType.custom,
        allowedExtensions: const ['webp', 'png', 'jpg', 'jpeg', 'gif'],
      );
    } catch (e) {
      _pesan('Tidak bisa membuka pemilih berkas: $e', galat: true);
      return;
    }
    if (berkas == null) return; // Dibatalkan — bukan galat.

    // Ukurannya diperiksa SEBELUM isinya dibaca.
    //
    // `readAsBytes()` menyalin seluruh berkas ke memori lebih dulu, dan
    // pemeriksaan batas di periksaStiker() baru berjalan setelahnya. Berkas
    // 200 MB — misalnya video yang namanya kebetulan berakhiran .png, sebab
    // penyaring ekstensi file_picker hanya saran di sebagian platform — akan
    // memakan memori sepenuhnya sebelum ditolak. Di Android itu OOM, bukan
    // pesan galat yang bisa dibaca. length() tidak membaca isinya.
    final panjang = await berkas.length();
    if (panjang != null && panjang > kBatasStikerBytes) {
      _pesan(
        '"${berkas.name}" berukuran ${ukuranRingkas(panjang)}. '
        'Batas stiker ${ukuranRingkas(kBatasStikerBytes)}.',
        galat: true,
      );
      return;
    }

    setState(() => _mengunggah = true);

    try {
      final bytes = await berkas.readAsBytes();
      final hasil = await ChatStickerService.uploadSticker(
        bytes: bytes,
        nama: namaStikerDariBerkas(berkas.name),
        uploadedBy: widget.adminNama,
        uploadedByName: widget.adminNama,
      );
      _pesan(hasil.sudahAda
          ? 'Gambar ini sudah ada di papan — tidak ditambahkan dua kali.'
          : 'Stiker "${hasil.stiker.nama}" ditambahkan.');
      await _muat();
    } catch (e) {
      _pesan('Stiker gagal ditambahkan.\n${_ringkas(e)}', galat: true);
    } finally {
      if (mounted) setState(() => _mengunggah = false);
    }
  }

  /// Pesan galat dari Exception yang kita lempar sendiri berbentuk
  /// "Exception: teks panjang". Awalan itu hanya bising.
  String _ringkas(Object e) {
    final teks = e.toString();
    return teks.startsWith('Exception: ') ? teks.substring(11) : teks;
  }

  // ── Hapus ─────────────────────────────────────────────────────────────────

  Future<void> _hapus(ChatSticker s) async {
    final setuju = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Hapus stiker?'),
        content: Text(
          '"${s.nama}" akan hilang dari papan, jadi tidak bisa dikirim lagi.\n\n'
          'Stiker yang SUDAH terkirim di obrolan tetap tampil seperti semula — '
          'gambarnya memang sengaja tidak ikut dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (setuju != true) return;

    try {
      final terhapus = await ChatStickerService.deleteSticker(s.id);
      if (!mounted) return;
      if (!terhapus) {
        // Barisnya sudah tidak ada di server — mungkin dihapus dari perangkat
        // lain. Kartunya tetap dibuang dari layar, tetapi sebabnya disebut apa
        // adanya, bukan diklaim sebagai "dihapus".
        setState(() => _stiker = [...?_stiker?.where((x) => x.id != s.id)]);
        _pesan('Stiker "${s.nama}" sudah tidak ada di papan — layar disamakan.');
        return;
      }
      // Dibuang dari daftar di sini juga, bukan hanya menunggu pemuatan ulang:
      // kartunya harus hilang seketika, dan pengambilan ulang katalog butuh
      // perjalanan ke server.
      setState(() => _stiker = [...?_stiker?.where((x) => x.id != s.id)]);
      _pesan('Stiker "${s.nama}" dihapus dari papan.');
    } catch (e) {
      _pesan('Stiker gagal dihapus: ${_ringkas(e)}', galat: true);
    }
  }

  // ── Tampilan ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final stiker = _stiker;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Stiker'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat ulang',
            onPressed: _mengunggah ? null : _muat,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _mengunggah ? null : _tambah,
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        icon: _mengunggah
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.add_photo_alternate_outlined),
        label: Text(_mengunggah ? 'Mengunggah...' : 'Tambah Stiker'),
      ),
      body: stiker == null
          ? const Center(child: CircularProgressIndicator())
          : stiker.isEmpty
              ? _kosong()
              : _petunjuk(stiker),
    );
  }

  /// Keterangan di atas grid.
  ///
  /// Batas ukuran dan format ditulis di sini, bukan hanya muncul sebagai galat
  /// setelah berkas ditolak. Admin yang tahu batasnya sejak awal tidak perlu
  /// memilih berkas dua kali.
  Widget _petunjuk(List<ChatSticker> stiker) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFDBEAFE)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline, size: 16, color: Color(0xFF0D47A1)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Format WebP, PNG, JPG, atau GIF — paling besar '
                  '${ukuranRingkas(kBatasStikerBytes)}. '
                  'Stiker berlatar transparan tampil paling rapi. '
                  'Berkasnya diunggah sekali lalu dipakai bersama semua orang.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: Color(0xFF152238),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Text(
            '${stiker.length} stiker di papan',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0D47A1),
            ),
          ),
        ),
        Expanded(
          child: GridView.builder(
            // Ruang ekstra di bawah supaya kartu terakhir tidak tertutup
            // tombol "Tambah Stiker" yang melayang.
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.78,
            ),
            itemCount: stiker.length,
            itemBuilder: (context, i) => _kartu(stiker[i]),
          ),
        ),
      ],
    );
  }

  Widget _kartu(ChatSticker s) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: NetImage(
                imageUrl: s.imageUrl,
                fit: BoxFit.contain,
                memCacheWidth: (140 * dpr).round(),
                memCacheHeight: (140 * dpr).round(),
                errorWidget: (_, __, ___) => Center(
                  child: Icon(Icons.broken_image_outlined,
                      size: 20, color: Colors.grey.shade500),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 4, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s.nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  color: Colors.red.shade700,
                  tooltip: 'Hapus stiker',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  onPressed: () => _hapus(s),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kosong() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _gagal ? Icons.cloud_off_rounded : Icons.emoji_emotions_outlined,
              size: 64,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            Text(
              _gagal ? 'Stiker gagal dimuat.' : 'Belum ada stiker.',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 6),
            Text(
              _gagal
                  ? 'Katalognya tidak terbaca dari server. Papannya bisa saja '
                      'berisi stiker — tekan Muat ulang di kanan atas begitu '
                      'sambungannya pulih.'
                  : 'Tambahkan satu dengan tombol di bawah. Setelah ada isinya, '
                      'stiker bisa dikirim siapa pun di obrolan pribadi maupun grup.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, height: 1.4, color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }
}

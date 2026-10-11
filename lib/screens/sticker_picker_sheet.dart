import 'package:flutter/material.dart';

import '../models/chat_sticker.dart';
import '../services/chat_sticker_service.dart';
import '../theme/feed_palette.dart';
import '../utils/sticker_rules.dart';
import '../widgets/net_image.dart';

/// Membuka lembar "Pilih Stiker".
///
/// Mengembalikan stiker yang diketuk, atau null bila ditutup tanpa memilih.
/// Tampilannya memakai palet linimasa (FeedPalette) karena dibuka dari tab
/// Obrolan di dalam layar linimasa — sama seperti lembar "Buat Survei" dan
/// "Buat Grup Baru".
///
/// [muat] bisa disuntik supaya lembar ini bisa diuji tanpa jaringan. Bawaannya
/// membaca katalog sungguhan.
///
/// Yang disuntik mengembalikan datanya SEKALIGUS penanda gagal, bukan hanya
/// daftarnya: tanpa penanda itu lembar ini tidak bisa membedakan katalog yang
/// gagal dibaca dari papan yang memang kosong.
Future<ChatSticker?> showStickerPickerSheet({
  required BuildContext context,
  Future<({List<ChatSticker> data, bool gagal})> Function()? muat,
}) {
  return showModalBottomSheet<ChatSticker>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => feedScoped(
      context,
      _StickerPickerSheet(muat: muat ?? ChatStickerService.bacaKatalog),
    ),
  );
}

class _StickerPickerSheet extends StatefulWidget {
  const _StickerPickerSheet({required this.muat});

  final Future<({List<ChatSticker> data, bool gagal})> Function() muat;

  @override
  State<_StickerPickerSheet> createState() => _StickerPickerSheetState();
}

class _StickerPickerSheetState extends State<_StickerPickerSheet> {
  /// null berarti masih memuat. Dibedakan dari daftar kosong, sebab keduanya
  /// menuntut tampilan yang berbeda: "sedang memuat" dan "memang belum ada".
  List<ChatSticker>? _stiker;

  /// Pembacaan terakhir gagal. Dipakai hanya saat daftarnya kosong: kalau
  /// masih ada stiker yang bisa digambar, ia lebih berguna daripada pesan galat.
  bool _gagal = false;

  bool _sedangMemuat = false;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    if (_sedangMemuat) return;
    setState(() => _sedangMemuat = true);

    List<ChatSticker> hasil;
    var gagal = false;
    try {
      final baca = await widget.muat();
      hasil = baca.data;
      gagal = baca.gagal;
    } catch (e) {
      // Lembar ini tidak boleh gagal terbuka hanya karena katalognya tidak
      // terbaca — tetapi keadaannya tetap disebut apa adanya, bukan dibulatkan
      // menjadi "belum ada stiker".
      hasil = const <ChatSticker>[];
      gagal = true;
    }
    if (!mounted) return;
    setState(() {
      _stiker = hasil;
      _gagal = gagal;
      _sedangMemuat = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final stiker = _stiker;
    final tinggiMaks = MediaQuery.of(context).size.height * 0.6;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: tinggiMaks),
      child: Container(
        decoration: BoxDecoration(
          color: FeedPalette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        // SafeArea seperti di lembar lampiran obrolan: tanpa ini baris
        // terakhir grid bisa duduk di bawah bilah beranda pada HP yang
        // bernavigasi gestur.
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: FeedPalette.sheetHandle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Row(
                  children: [
                    Icon(Icons.emoji_emotions_outlined, size: 18, color: FeedPalette.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Pilih Stiker',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: FeedPalette.textPrimary,
                        ),
                      ),
                    ),
                    if (stiker != null && stiker.isNotEmpty)
                      Text(
                        '${stiker.length} stiker',
                        style: TextStyle(fontSize: 11.5, color: FeedPalette.textMuted),
                      ),
                  ],
                ),
              ),
              Flexible(child: _isi(stiker, tinggiMaks)),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }

  Widget _isi(List<ChatSticker>? stiker, double tinggiMaks) {
    if (stiker == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (stiker.isEmpty) {
      // "Gagal dibaca" dan "memang belum ada" tidak boleh berbunyi sama.
      // Menyebut yang pertama sebagai yang kedua berarti memberi tahu semua
      // orang hal yang tidak benar — papannya bisa penuh, servernya yang tidak
      // terjangkau.
      final gagal = _gagal;
      return Padding(
        padding: const EdgeInsets.fromLTRB(32, 22, 32, 34),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              gagal ? Icons.cloud_off_rounded : Icons.emoji_emotions_outlined,
              size: 38,
              color: FeedPalette.textMuted,
            ),
            const SizedBox(height: 10),
            Text(
              gagal ? 'Stiker gagal dimuat' : 'Belum ada stiker',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: FeedPalette.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              gagal
                  ? 'Katalognya tidak terbaca. Periksa sambungan, lalu buka '
                      'lembar ini sekali lagi.'
                  : 'Stiker diisi oleh admin perpustakaan. '
                      'Belum satu pun yang ditambahkan.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, height: 1.35, color: FeedPalette.textMuted),
            ),
            if (gagal) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _sedangMemuat ? null : _muat,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Coba lagi'),
              ),
            ],
          ],
        ),
      );
    }

    // Tinggi dipatok sendiri, TIDAK memakai `shrinkWrap`.
    //
    // `shrinkWrap` menghitung seluruh isi grid sebelum digambar, sehingga
    // setiap ubin dibangun sekaligus — dan setiap ubin menembak satu permintaan
    // gambar. Papan berisi 300 stiker berarti 300 permintaan dalam satu
    // bingkai. Dengan tinggi yang sudah pasti, viewport-nya terbatas dan hanya
    // ubin yang terlihat yang dibangun.
    //
    // Tingginya tetap mengikuti isi: papan berisi dua stiker menghasilkan lembar
    // setinggi dua stiker, bukan setinggi layar.
    final tinggiGrid = tinggiGridStiker(
      jumlah: stiker.length,
      lebarTersedia: MediaQuery.of(context).size.width,
      // Dikurangi tinggi gagang, judul, dan jarak bawah, sebab [tinggiMaks]
      // adalah batas untuk SELURUH lembar, bukan untuk gridnya saja.
      maksTinggi: tinggiMaks - 64,
      tinggiTambahan: 20, // padding atas 4 + bawah 16 milik gridnya.
    );

    return SizedBox(
      height: tinggiGrid,
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: kKolomStiker,
          crossAxisSpacing: kJarakStiker,
          mainAxisSpacing: kJarakStiker,
        ),
        itemCount: stiker.length,
        itemBuilder: (context, i) => _petak(stiker[i]),
      ),
    );
  }

  Widget _petak(ChatSticker s) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        // Mengembalikan stikernya lewat Navigator.pop, bukan memanggil layanan
        // pengirim dari sini. Dengan begitu lembar ini tetap bisa diuji tanpa
        // Supabase, dan layar obrolan tetap menjadi satu-satunya tempat yang
        // tahu ke ruang mana pesannya pergi.
        onTap: () => Navigator.of(context).pop(s),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: NetImage(
            imageUrl: s.imageUrl,
            fit: BoxFit.contain,
            // Petaknya kecil (sekitar 70px), jadi gambarnya juga tidak perlu
            // didekode seukuran aslinya.
            memCacheWidth: (80 * dpr).round(),
            memCacheHeight: (80 * dpr).round(),
            errorWidget: (_, __, ___) => Container(
              decoration: BoxDecoration(
                color: FeedPalette.surfaceHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.broken_image_outlined,
                  size: 18, color: FeedPalette.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}

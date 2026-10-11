import 'package:flutter/material.dart';

import '../theme/feed_palette.dart';

/// Pilihan lampiran pada bilah ketik obrolan.
///
/// Menggantikan deretan ikon telanjang yang dulu berjajar di bilah ketik:
/// gambar, lokasi, dan survei kini berkumpul di satu tempat, dan masing-masing
/// punya LABEL. Itu bukan sekadar soal tata letak — ikon sendok-garpu tidak
/// berarti apa-apa bagi mahasiswa yang baru pertama memakai aplikasi ini,
/// sedangkan tulisan "Bagikan Lokasi" langsung terbaca. Bilahnya juga jadi lega
/// karena tinggal satu tombol.
enum JenisLampiran {
  gambar,
  lokasi,
  survei,
}

/// Membuka lembar pilihan lampiran.
///
/// Mengembalikan pilihan pengguna, atau null bila ditutup tanpa memilih.
/// [bolehSurvei] menentukan apakah pilihan Survei ikut ditampilkan — survei
/// memang hanya untuk admin grup, dan menawarkan pilihan yang pasti ditolak
/// hanya membuat bingung.
Future<JenisLampiran?> showChatAttachSheet({
  required BuildContext context,
  required bool bolehSurvei,
}) {
  return showModalBottomSheet<JenisLampiran>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => feedScoped(context, _ChatAttachSheet(bolehSurvei: bolehSurvei)),
  );
}

class _ChatAttachSheet extends StatelessWidget {
  const _ChatAttachSheet({required this.bolehSurvei});

  final bool bolehSurvei;

  @override
  Widget build(BuildContext context) {
    // Material, BUKAN Container berwarna.
    //
    // ListTile menempelkan latar dan efek sentuhnya pada Material terdekat.
    // Kalau di antaranya ada kotak berwarna — dan Container berwarna memang
    // begitu — keduanya tertutup lapisan itu, sehingga barisnya bisa diketuk
    // tanpa satu pun tanda bahwa ketukan itu sampai. Flutter menegurnya
    // sendiri lewat assertion "ListTile background color or ink splashes may be
    // invisible"; itulah yang tertangkap test/chat_attach_sheet_test.dart.
    return Material(
      color: FeedPalette.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      clipBehavior: Clip.antiAlias,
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
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Icon(Icons.attach_file_rounded, size: 17, color: FeedPalette.accent),
                  const SizedBox(width: 8),
                  Text(
                    'Kirim Lampiran',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: FeedPalette.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            _pilihan(
              context,
              jenis: JenisLampiran.gambar,
              ikon: Icons.image_outlined,
              judul: 'Gambar',
              keterangan: 'Pilih foto dari galeri',
            ),
            _pilihan(
              context,
              jenis: JenisLampiran.lokasi,
              ikon: Icons.location_on_outlined,
              judul: 'Lokasi',
              keterangan: 'Bagikan titik lokasi Anda saat ini',
            ),
            if (bolehSurvei)
              _pilihan(
                context,
                jenis: JenisLampiran.survei,
                ikon: Icons.poll_outlined,
                judul: 'Survei',
                keterangan: 'Tanya sesuatu ke seluruh anggota grup',
              ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _pilihan(
    BuildContext context, {
    required JenisLampiran jenis,
    required IconData ikon,
    required String judul,
    required String keterangan,
  }) {
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: FeedPalette.accentSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(ikon, size: 20, color: FeedPalette.accent),
      ),
      title: Text(
        judul,
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: FeedPalette.textPrimary),
      ),
      subtitle: Text(
        keterangan,
        style: TextStyle(fontSize: 12, color: FeedPalette.textMuted),
      ),
      onTap: () => Navigator.of(context).pop(jenis),
    );
  }
}

import 'package:flutter/material.dart';

/// Ikon kecil yang menandai jenis isi kutipan.
///
/// `text` dan `deleted` sengaja tidak berikon: teks sudah jelas dari bentuknya,
/// dan kutipan yang ditarik tidak perlu penanda jenis apa pun.
IconData? ikonJenisKutipan(String jenis) {
  switch (jenis) {
    case 'image':
      return Icons.photo_outlined;
    case 'file':
      return Icons.insert_drive_file_outlined;
    case 'location':
      return Icons.location_on_outlined;
    case 'poll':
      return Icons.poll_outlined;
    case 'sticker':
      return Icons.emoji_emotions_outlined;
    default:
      return null;
  }
}

/// Kalimat pengganti isi kutipan yang pesannya sudah ditarik.
const String kKutipanDitarik = 'Pesan ini telah ditarik';

/// Bilah aksen di tepi kiri kutipan.
///
/// Digambar sebagai anak Row, BUKAN sebagai `Border(left: ...)`: Flutter
/// menolak border yang tidak seragam bila sudutnya dibulatkan
/// ("A borderRadius can only be given on borders with uniform colors"), dan
/// galat itu muncul saat menggambar — bukan saat menyusun tata letak, jadi baru
/// ketahuan di layar.
///
/// IntrinsicHeight yang memberi bilah ini tinggi pasti. Tanpa itu, Row dengan
/// perataan `stretch` di dalam kolom yang tingginya bebas akan mengeluh karena
/// tidak ada tinggi yang bisa dijadikan patokan.
class _BilahAksen extends StatelessWidget {
  const _BilahAksen({required this.warna});

  final Color warna;

  @override
  Widget build(BuildContext context) {
    return SizedBox(width: 3, child: ColoredBox(color: warna));
  }
}

/// Kotak kutipan yang tampil DI DALAM gelembung pesan balasan.
class ChatQuoteBubble extends StatelessWidget {
  const ChatQuoteBubble({
    super.key,
    required this.label,
    required this.preview,
    required this.jenis,
    required this.gelap,
    this.onTap,
  });

  /// Nama pengirim pesan asal — sudah jadi, 'Anda' atau nama orangnya.
  final String label;

  /// Potongan isi pesan asal. Diabaikan bila [jenis] bernilai `deleted`.
  final String preview;

  /// text | image | file | location | poll | sticker | deleted
  final String jenis;

  /// True bila kotaknya berada di dalam gelembung biru milik sendiri. Bukan
  /// soal selera: teks gelap di atas biru tua tidak terbaca sama sekali.
  final bool gelap;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ditarik = jenis == 'deleted';
    final isi = ditarik ? kKutipanDitarik : preview;
    final ikon = ditarik ? null : ikonJenisKutipan(jenis);

    final bilah = gelap ? Colors.white : const Color(0xFF0D47A1);
    final teks = ditarik
        ? (gelap ? Colors.white60 : Colors.black45)
        : (gelap ? Colors.white70 : Colors.black87);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        // Lebar minimum supaya kutipan pendek tidak tampak seperti garis nyasar.
        constraints: const BoxConstraints(minWidth: 150),
        decoration: BoxDecoration(
          color: gelap ? Colors.white.withAlpha(28) : Colors.black.withAlpha(16),
          borderRadius: BorderRadius.circular(6),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BilahAksen(warna: bilah),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (label.isNotEmpty)
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: gelap ? Colors.white : const Color(0xFF0D47A1),
                          ),
                        ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (ikon != null) ...[
                            Icon(ikon, size: 13, color: teks),
                            const SizedBox(width: 4),
                          ],
                          Flexible(
                            child: Text(
                              isi,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: teks,
                                fontStyle: ditarik ? FontStyle.italic : FontStyle.normal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Panel "Membalas ..." yang duduk di atas kotak ketik.
class ChatReplyBanner extends StatelessWidget {
  const ChatReplyBanner({
    super.key,
    required this.label,
    required this.preview,
    required this.jenis,
    required this.onClose,
    this.onTap,
  });

  final String label;
  final String preview;
  final String jenis;
  final VoidCallback onClose;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ditarik = jenis == 'deleted';
    final isi = ditarik ? kKutipanDitarik : preview;
    final ikon = ditarik ? null : ikonJenisKutipan(jenis);

    return GestureDetector(
      // Menekan panelnya mengembalikan kursor ke kotak ketik: pengguna yang
      // menekan "Balas" dari menu hampir selalu langsung ingin menulis.
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.fromLTRB(8, 8, 8, 2),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(10),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _BilahAksen(warna: Color(0xFF0D47A1)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Membalas $label',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0D47A1),
                              ),
                            ),
                            const SizedBox(height: 1),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (ikon != null) ...[
                                  Icon(ikon, size: 13, color: Colors.black54),
                                  const SizedBox(width: 4),
                                ],
                                Flexible(
                                  child: Text(
                                    isi,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12.5, color: Colors.black54),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        color: Colors.grey.shade700,
                        tooltip: 'Batalkan balasan',
                        onPressed: onClose,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

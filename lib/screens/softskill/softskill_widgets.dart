import 'package:flutter/material.dart';

import '../../models/softskill.dart';
import 'softskill_style.dart';

/// Kartu dasar layar softskill. Memakai warna permukaan tema supaya ikut
/// tema gelap tanpa cabang `isDark` di setiap layar.
class SoftskillCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  const SoftskillCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isi = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: borderColor ?? scheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: child,
    );

    if (onTap == null) return isi;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: isi,
      ),
    );
  }
}

class SoftskillBadge extends StatelessWidget {
  final String label;
  final Color warna;
  final IconData? ikon;
  final bool padat;

  const SoftskillBadge({
    super.key,
    required this.label,
    required this.warna,
    this.ikon,
    this.padat = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: padat ? 7 : 9,
        vertical: padat ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ikon != null) ...[
            Icon(ikon, size: padat ? 11 : 12, color: warna),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: padat ? 9.5 : 10.5,
              fontWeight: FontWeight.w700,
              color: warna,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

class SoftskillKategoriBadge extends StatelessWidget {
  final SoftskillKategori kategori;
  final bool ringkas;

  const SoftskillKategoriBadge({
    super.key,
    required this.kategori,
    this.ringkas = true,
  });

  @override
  Widget build(BuildContext context) {
    return SoftskillBadge(
      label: ringkas ? kategori.labelPendek : kategori.label,
      warna: kategori.warna,
      ikon: kategori.ikon,
      padat: ringkas,
    );
  }
}

class SoftskillStatusBadge extends StatelessWidget {
  final SoftskillStatus status;
  final bool padat;

  const SoftskillStatusBadge({
    super.key,
    required this.status,
    this.padat = true,
  });

  @override
  Widget build(BuildContext context) {
    return SoftskillBadge(
      label: status.label,
      warna: status.warna,
      ikon: status.ikon,
      padat: padat,
    );
  }
}

class SoftskillAvatar extends StatelessWidget {
  final String nama;
  final double ukuran;

  const SoftskillAvatar({
    super.key,
    required this.nama,
    this.ukuran = 42,
  });

  String get _inisial {
    final bagian =
        nama.trim().split(RegExp(r'\s+')).where((b) => b.isNotEmpty).toList();
    if (bagian.isEmpty) return '?';
    if (bagian.length == 1) {
      return bagian.first.substring(0, 1).toUpperCase();
    }
    return (bagian[0].substring(0, 1) + bagian[1].substring(0, 1))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: ukuran,
      height: ukuran,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [softskillBiruMuda, softskillBiru],
        ),
        borderRadius: BorderRadius.circular(ukuran * 0.32),
      ),
      child: Text(
        _inisial,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: ukuran * 0.34,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class SoftskillJudulBagian extends StatelessWidget {
  final String judul;
  final String? keterangan;
  final IconData? ikon;
  final Widget? aksi;

  const SoftskillJudulBagian({
    super.key,
    required this.judul,
    this.keterangan,
    this.ikon,
    this.aksi,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (ikon != null) ...[
            Icon(ikon, size: 18, color: scheme.primary),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                if (keterangan != null && keterangan!.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      keterangan!,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (aksi != null) aksi!,
        ],
      ),
    );
  }
}

class SoftskillKategoriTile extends StatelessWidget {
  final ProgresKategori progres;

  const SoftskillKategoriTile({super.key, required this.progres});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final warna =
        progres.cukup ? progres.kategori.warna : const Color(0xFFEA580C);

    return SoftskillCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: progres.kategori.warnaMuda,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              progres.kategori.ikon,
              color: progres.kategori.warna,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        progres.kategori.label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      '${progres.poin}/${progres.minimum}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: warna,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      progres.cukup
                          ? Icons.check_circle_rounded
                          : Icons.error_outline_rounded,
                      size: 15,
                      color: warna,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progres.persen / 100,
                    minHeight: 7,
                    backgroundColor:
                        scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                    valueColor: AlwaysStoppedAnimation<Color>(warna),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  progres.cukup
                      ? 'Minimal ${progres.minimum} poin · terpenuhi'
                      : 'Kurang ${progres.kurang} poin dari minimal ${progres.minimum}',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: progres.cukup
                        ? scheme.onSurfaceVariant
                        : const Color(0xFFC2410C),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SoftskillDemoBanner extends StatelessWidget {
  final VoidCallback? onMuatUlang;

  const SoftskillDemoBanner({super.key, this.onMuatUlang});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          const Icon(Icons.science_rounded, size: 19, color: Color(0xFFB45309)),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Mode demo — backend GAS belum terhubung. Perubahan hanya '
              'tersimpan di HP ini.',
              style: TextStyle(
                fontSize: 10.8,
                height: 1.35,
                color: Color(0xFF92400E),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onMuatUlang != null)
            TextButton(
              onPressed: onMuatUlang,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                foregroundColor: const Color(0xFF92400E),
              ),
              child: const Text('Muat ulang', style: TextStyle(fontSize: 10.5)),
            ),
        ],
      ),
    );
  }
}

class SoftskillGalatBanner extends StatelessWidget {
  final String pesan;
  final VoidCallback? onCobaLagi;

  const SoftskillGalatBanner({
    super.key,
    required this.pesan,
    this.onCobaLagi,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded,
              size: 19, color: Color(0xFFB91C1C)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              pesan,
              style: const TextStyle(
                fontSize: 11,
                height: 1.35,
                color: Color(0xFF991B1B),
              ),
            ),
          ),
          if (onCobaLagi != null)
            TextButton(
              onPressed: onCobaLagi,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                foregroundColor: const Color(0xFF991B1B),
              ),
              child: const Text('Coba lagi', style: TextStyle(fontSize: 10.5)),
            ),
        ],
      ),
    );
  }
}

/// Layar penolakan untuk akun yang bukan mahasiswa. Dipakai layar Poin
/// Softskill dan formulir pengajuan supaya akses langsung pun tetap tertutup.
class SoftskillKhususMahasiswa extends StatelessWidget {
  const SoftskillKhususMahasiswa({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: softskillBiru.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(
                Icons.school_rounded,
                color: softskillBiru,
                size: 32,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Khusus Mahasiswa',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Pengisian poin softskill hanya untuk mahasiswa aktif. '
              'Dosen, admin, dan karyawan memverifikasi lewat menu '
              'Kemahasiswaan.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SoftskillKosong extends StatelessWidget {
  final IconData ikon;
  final String judul;
  final String keterangan;

  const SoftskillKosong({
    super.key,
    required this.ikon,
    required this.judul,
    required this.keterangan,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
      child: Column(
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(ikon, size: 28, color: scheme.primary),
          ),
          const SizedBox(height: 12),
          Text(
            judul,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            keterangan,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class SoftskillInfoBaris extends StatelessWidget {
  final String label;
  final String nilai;
  final IconData? ikon;
  final Color? warnaNilai;

  const SoftskillInfoBaris({
    super.key,
    required this.label,
    required this.nilai,
    this.ikon,
    this.warnaNilai,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ikon != null) ...[
            Icon(ikon, size: 15, color: scheme.onSurfaceVariant),
            const SizedBox(width: 7),
          ],
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              nilai,
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: warnaNilai ?? scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kotak pilihan berkas/bukti yang dipakai form.
class SoftskillBerkasTile extends StatelessWidget {
  final String nama;
  final String? keterangan;
  final bool gambar;
  final VoidCallback? onHapus;
  final VoidCallback? onBuka;

  const SoftskillBerkasTile({
    super.key,
    required this.nama,
    this.keterangan,
    this.gambar = false,
    this.onHapus,
    this.onBuka,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              gambar ? Icons.image_rounded : Icons.picture_as_pdf_rounded,
              size: 20,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                if (keterangan != null)
                  Text(
                    keterangan!,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (onBuka != null)
            IconButton(
              onPressed: onBuka,
              tooltip: 'Buka',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
            ),
          if (onHapus != null)
            IconButton(
              onPressed: onHapus,
              tooltip: 'Hapus lampiran',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
        ],
      ),
    );
  }
}

String ukuranBerkasRingkas(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String tanggalRingkas(DateTime? tanggal) {
  if (tanggal == null) return '-';
  const bulan = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return '${tanggal.day} ${bulan[tanggal.month - 1]} ${tanggal.year}';
}

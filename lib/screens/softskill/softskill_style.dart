// Warna dan ikon untuk kategori/status poin softskill. Dikumpulkan di satu
// tempat supaya dashboard mahasiswa, form, dan layar verifikasi tidak memakai
// warna yang berbeda untuk arti yang sama.

import 'package:flutter/material.dart';

import '../../models/softskill.dart';

const Color softskillBiru = Color(0xFF0D47A1);
const Color softskillBiruMuda = Color(0xFF1565C0);

extension SoftskillKategoriGaya on SoftskillKategori {
  Color get warna => switch (this) {
        SoftskillKategori.tridarma => const Color(0xFF1565C0),
        SoftskillKategori.organisasi => const Color(0xFFC2410C),
        SoftskillKategori.tasawuf => const Color(0xFF047857),
      };

  Color get warnaMuda => warna.withValues(alpha: 0.10);

  IconData get ikon => switch (this) {
        SoftskillKategori.tridarma => Icons.school_rounded,
        SoftskillKategori.organisasi => Icons.groups_rounded,
        SoftskillKategori.tasawuf => Icons.self_improvement_rounded,
      };

  String get labelPendek => switch (this) {
        SoftskillKategori.tridarma => 'Tridarma',
        SoftskillKategori.organisasi => 'Organisasi',
        SoftskillKategori.tasawuf => 'Tasawuf',
      };
}

extension SoftskillStatusGaya on SoftskillStatus {
  Color get warna => switch (this) {
        SoftskillStatus.menunggu => const Color(0xFFB45309),
        SoftskillStatus.revisi => const Color(0xFFC2410C),
        SoftskillStatus.disetujui => const Color(0xFF15803D),
        SoftskillStatus.ditolak => const Color(0xFFB91C1C),
      };

  Color get latar => warna.withValues(alpha: 0.11);

  IconData get ikon => switch (this) {
        SoftskillStatus.menunggu => Icons.hourglass_top_rounded,
        SoftskillStatus.revisi => Icons.edit_note_rounded,
        SoftskillStatus.disetujui => Icons.check_circle_rounded,
        SoftskillStatus.ditolak => Icons.cancel_rounded,
      };
}

/// Warna yang dipakai bar progres: hijau bila lulus, oranye bila masih kurang.
Color warnaProgres(bool lulus) =>
    lulus ? const Color(0xFF15803D) : const Color(0xFFEA580C);

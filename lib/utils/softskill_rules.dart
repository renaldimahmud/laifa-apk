// Aturan siapa yang boleh MENGISI poin softskill — murni, tanpa Flutter,
// supaya bisa dikunci unit test (lihat test/softskill_rules_test.dart).
//
// Pengisian poin adalah kewajiban mahasiswa. Dosen, admin, dan karyawan hanya
// memverifikasi; alumni tidak lagi menempuh syarat kelulusan. Karena itu
// pemeriksaan ini dipakai di tiga tempat sekaligus:
//   * laci beranda (menyembunyikan menu),
//   * layar Poin Softskill (menolak akses langsung),
//   * formulir pengajuan (menolak pengiriman).
//
// `members.role` adalah sumber utamanya. Di database ini nilainya eksplisit:
// 'Mahasiswa', 'Dosen', atau 'Admin'. Prodi 'Umum'/'Karyawan' juga menandai
// bukan mahasiswa, jadi dipakai sebagai penjaga tambahan bila role keliru.

import 'prodi_rules.dart';

/// true bila akun ini boleh mengisi poin softskill.
///
/// [role] diperiksa tanpa membedakan besar-kecil huruf. [alumni] harus false:
/// alumni tidak lagi menempuh syarat kelulusan. [prodi] 'Umum'/'Karyawan'
/// menolak walau role-nya tertulis Mahasiswa — itu tanda data akun campur.
bool bolehMengisiSoftskill({
  String? role,
  String? prodi,
  bool alumni = false,
}) {
  if (alumni) return false;

  final r = (role ?? '').trim().toLowerCase();
  // Hanya role yang benar-benar menyebut mahasiswa. Nilai kosong, 'Dosen',
  // 'Admin', 'Karyawan', 'Alumni', dan varian 'staf' semuanya ditolak —
  // lebih aman menolak akun yang tidak jelas daripada memberi akses.
  if (!r.contains('mahasiswa')) return false;

  final p = (prodi ?? '').trim();
  if (p.isNotEmpty && prodiNonMahasiswa(p)) return false;

  return true;
}

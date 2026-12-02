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

/// Nama super admin softskill yang boleh mengubah bobot MAK.
///
/// Dibandingkan setelah huruf kecil dan tanda baca dibuang, sebab nama dosen
/// bisa tersimpan sebagai "Bambang Kurnia Nugraha", "bambang kurnia nugraha",
/// atau "Bambang Kurnia Nugraha, S.E., M.M." dengan gelar di belakang. Aturan
/// yang sama dipakai backend GAS (`cekSuperAdmin_` di gas/softskill/Code.gs).
const String kNamaSuperAdminSoftskill = 'Bambang Kurnia Nugraha';

/// Bentuk pembanding nama: huruf kecil, hanya huruf dan angka.
String kunciNamaSoftskill(String? nama) =>
    (nama ?? '').trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

/// true bila akun ini adalah super admin softskill.
///
/// Hak prerogatif ini lebih tinggi dari verifikator biasa: super admin boleh
/// mengubah bobot MAK pada master kegiatan. Pemilik nama [kNamaSuperAdminSoftskill]
/// yang berperan sebagai mahasiswa sengaja ditolak supaya akun mahasiswa tidak
/// bisa menaikkan poinnya sendiri bila namanya kebetulan sama.
bool adalahSuperAdminSoftskill({
  String? nama,
  String? role,
}) {
  final kunciNama = kunciNamaSoftskill(nama);
  if (kunciNama.isEmpty) return false;

  final r = (role ?? '').trim().toLowerCase();
  if (r.contains('mahasiswa')) return false;

  // Nama adalah penanda utama. Pemeriksaan role hanya menolak mahasiswa;
  // role kosong tetap diterima agar akun dosen yang belum lengkap datanya
  // tidak kehilangan haknya.
  //
  // `startsWith` menoleransi gelar yang ditulis menempel setelah nama
  // ("...nugrahase mm"). Kuncinya cukup panjang sehingga potongan nama lain
  // yang kebetulan berawalan sama sangat kecil kemungkinannya.
  final kunciAdmin = kunciNamaSoftskill(kNamaSuperAdminSoftskill);
  return kunciNama == kunciAdmin || kunciNama.startsWith(kunciAdmin);
}

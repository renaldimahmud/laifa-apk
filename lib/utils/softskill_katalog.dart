// Katalog resmi Parameter Soft Skills Mahasiswa LAIFA.
//
// Satu sumber untuk data contoh di aplikasi. Backend GAS menyimpan salinan
// yang sama di sheet MasterKegiatan (lihat `gas/softskill/Code.gs`); server
// tetap yang menentukan poin saat pengajuan dikirim.
//
// Nama kegiatan sengaja memuat kelompok dan tingkatnya, sebab formulir hanya
// punya satu dropdown per kategori. Tanpa "Penyaji Makalah — Internasional"
// di nama, dua baris dengan poin berbeda tidak bisa dibedakan pengaju.

import '../models/softskill.dart';

/// Daftar kegiatan bawaan, urut sesuai dokumen parameter:
/// Tridarma PT, Organisasi Kemahasiswaan, Pendidikan Tasawuf.
const List<MasterKegiatan> katalogSoftskillResmi = <MasterKegiatan>[
  // ==========================================================================
  // 1. TRIDARMA PERGURUAN TINGGI
  // ==========================================================================
  // Penyaji Makalah dalam Pertemuan Ilmiah
  MasterKegiatan(
    id: 'TRD-MKL-INT',
    kategori: SoftskillKategori.tridarma,
    nama: 'Penyaji Makalah dalam Pertemuan Ilmiah — Internasional',
    poin: 9,
  ),
  MasterKegiatan(
    id: 'TRD-MKL-NAS',
    kategori: SoftskillKategori.tridarma,
    nama: 'Penyaji Makalah dalam Pertemuan Ilmiah — Nasional',
    poin: 7,
  ),
  MasterKegiatan(
    id: 'TRD-MKL-REG',
    kategori: SoftskillKategori.tridarma,
    nama: 'Penyaji Makalah dalam Pertemuan Ilmiah — Regional',
    poin: 5,
  ),
  MasterKegiatan(
    id: 'TRD-MKL-INTL',
    kategori: SoftskillKategori.tridarma,
    nama: 'Penyaji Makalah dalam Pertemuan Ilmiah — Internal STIE-LM',
    poin: 4,
  ),

  // Publikasi Ilmiah dalam Jurnal Ilmiah
  MasterKegiatan(
    id: 'TRD-PUB-INT',
    kategori: SoftskillKategori.tridarma,
    nama: 'Publikasi Ilmiah dalam Jurnal Ilmiah — Internasional',
    poin: 8,
  ),
  MasterKegiatan(
    id: 'TRD-PUB-NAS',
    kategori: SoftskillKategori.tridarma,
    nama: 'Publikasi Ilmiah dalam Jurnal Ilmiah — Nasional',
    poin: 6,
  ),
  MasterKegiatan(
    id: 'TRD-PUB-REG',
    kategori: SoftskillKategori.tridarma,
    nama: 'Publikasi Ilmiah dalam Jurnal Ilmiah — Regional',
    poin: 4,
  ),
  MasterKegiatan(
    id: 'TRD-PUB-INTL',
    kategori: SoftskillKategori.tridarma,
    nama: 'Publikasi Ilmiah dalam Jurnal Ilmiah — Internal STIE-LM',
    poin: 3,
  ),

  // Menulis Artikel
  MasterKegiatan(
    id: 'TRD-ART-INT',
    kategori: SoftskillKategori.tridarma,
    nama: 'Menulis Artikel — Internasional',
    poin: 8,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'TRD-ART-NAS',
    kategori: SoftskillKategori.tridarma,
    nama: 'Menulis Artikel — Nasional',
    poin: 6,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'TRD-ART-REG',
    kategori: SoftskillKategori.tridarma,
    nama: 'Menulis Artikel — Regional',
    poin: 4,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'TRD-ART-KAMPUS',
    kategori: SoftskillKategori.tridarma,
    nama: 'Menulis Artikel — Kampus STIE-LM',
    poin: 2,
    bolehDiulang: true,
  ),

  // Keikutsertaan Aktif sebagai Peserta
  MasterKegiatan(
    id: 'TRD-PESERTA-ILMIAH',
    kategori: SoftskillKategori.tridarma,
    nama:
        'Keikutsertaan Aktif sebagai Peserta — Pertemuan Ilmiah / Minat Bakat',
    poin: 5,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'TRD-PESERTA-PENGMAS',
    kategori: SoftskillKategori.tridarma,
    nama: 'Keikutsertaan Aktif sebagai Peserta — Pengabdian Masyarakat',
    poin: 4,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'TRD-PESERTA-KKN',
    kategori: SoftskillKategori.tridarma,
    nama: 'Keikutsertaan Aktif sebagai Peserta — Melaksanakan KKN / PKL',
    poin: 3,
  ),
  MasterKegiatan(
    id: 'TRD-PESERTA-HARNAS',
    kategori: SoftskillKategori.tridarma,
    nama:
        'Keikutsertaan Aktif sebagai Peserta — Peringatan Hari Besar Nasional',
    poin: 2,
    bolehDiulang: true,
  ),

  // Kompetisi Bidang Ilmiah / Minat Bakat
  MasterKegiatan(
    id: 'TRD-KOMP-INT',
    kategori: SoftskillKategori.tridarma,
    nama: 'Kompetisi Bidang Ilmiah / Minat Bakat — Prestasi Internasional',
    poin: 10,
  ),
  MasterKegiatan(
    id: 'TRD-KOMP-NAS',
    kategori: SoftskillKategori.tridarma,
    nama: 'Kompetisi Bidang Ilmiah / Minat Bakat — Prestasi Nasional',
    poin: 7,
  ),
  MasterKegiatan(
    id: 'TRD-KOMP-REG',
    kategori: SoftskillKategori.tridarma,
    nama: 'Kompetisi Bidang Ilmiah / Minat Bakat — Prestasi Regional',
    poin: 5,
  ),
  MasterKegiatan(
    id: 'TRD-KOMP-DAERAH',
    kategori: SoftskillKategori.tridarma,
    nama: 'Kompetisi Bidang Ilmiah / Minat Bakat — Prestasi Daerah '
        '(Kabupaten / Kecamatan / Desa)',
    poin: 3,
  ),
  MasterKegiatan(
    id: 'TRD-KOMP-INTERNAL',
    kategori: SoftskillKategori.tridarma,
    nama: 'Kompetisi Bidang Ilmiah / Minat Bakat — Prestasi Internal STIE-LM',
    poin: 2,
  ),
  MasterKegiatan(
    id: 'TRD-KOMP-PESERTA',
    kategori: SoftskillKategori.tridarma,
    nama: 'Kompetisi Bidang Ilmiah / Minat Bakat — Peserta',
    poin: 1,
    bolehDiulang: true,
  ),

  // Magang
  MasterKegiatan(
    id: 'TRD-MAGANG-COOP',
    kategori: SoftskillKategori.tridarma,
    nama: 'Magang — Coop Magang',
    poin: 3,
  ),

  // Proyek Riset
  MasterKegiatan(
    id: 'TRD-RISET-INST',
    kategori: SoftskillKategori.tridarma,
    nama: 'Proyek Riset — Proyek Riset Institusi',
    poin: 5,
  ),
  MasterKegiatan(
    id: 'TRD-RISET-NONINST',
    kategori: SoftskillKategori.tridarma,
    nama: 'Proyek Riset — Proyek Riset Non-Institusi',
    poin: 3,
  ),

  // Status Bekerja
  MasterKegiatan(
    id: 'TRD-KERJA-TETAP',
    kategori: SoftskillKategori.tridarma,
    nama: 'Status Bekerja — Status Pekerja Tetap',
    poin: 5,
  ),
  MasterKegiatan(
    id: 'TRD-KERJA-PARTTIME',
    kategori: SoftskillKategori.tridarma,
    nama: 'Status Bekerja — Part Time',
    poin: 3,
  ),

  // ==========================================================================
  // 2. ORGANISASI KEMAHASISWAAN
  // ==========================================================================
  // Keanggotaan Organisasi Kemahasiswaan (BPM / SENAT / BEM / UKM)
  MasterKegiatan(
    id: 'ORG-ANGGOTA-KETUA',
    kategori: SoftskillKategori.organisasi,
    nama: 'Keanggotaan Organisasi Kemahasiswaan '
        '(BPM / SENAT / BEM / UKM) — Ketua',
    poin: 7,
  ),
  MasterKegiatan(
    id: 'ORG-ANGGOTA-SEKBEN',
    kategori: SoftskillKategori.organisasi,
    nama: 'Keanggotaan Organisasi Kemahasiswaan '
        '(BPM / SENAT / BEM / UKM) — Sekretaris / Bendahara / Kepala Bidang',
    poin: 5,
  ),
  MasterKegiatan(
    id: 'ORG-ANGGOTA-STAF',
    kategori: SoftskillKategori.organisasi,
    nama: 'Keanggotaan Organisasi Kemahasiswaan '
        '(BPM / SENAT / BEM / UKM) — Staf / Anggota',
    poin: 3,
  ),

  // Panitia / Peserta Kegiatan Tingkat STIE-LM
  MasterKegiatan(
    id: 'ORG-KEG-@@@-PEMATERI',
    kategori: SoftskillKategori.organisasi,
    nama: 'Panitia / Peserta Kegiatan Tingkat STIE-LM — Pemateri',
    poin: 3,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-KEG-@@@-KETUA',
    kategori: SoftskillKategori.organisasi,
    nama: 'Panitia / Peserta Kegiatan Tingkat STIE-LM — Ketua / Juara I',
    poin: 3,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-KEG-@@@-MODERATOR',
    kategori: SoftskillKategori.organisasi,
    nama: 'Panitia / Peserta Kegiatan Tingkat STIE-LM — Moderator',
    poin: 2,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-KEG-@@@-SEKBEN',
    kategori: SoftskillKategori.organisasi,
    nama: 'Panitia / Peserta Kegiatan Tingkat STIE-LM — '
        'Sekretaris / Bendahara / Kepala Bidang / Juara II / Juara III',
    poin: 2,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-KEG-@@@-STAF',
    kategori: SoftskillKategori.organisasi,
    nama: 'Panitia / Peserta Kegiatan Tingkat STIE-LM — '
        'Staf / Anggota / Peserta',
    poin: 1,
    bolehDiulang: true,
  ),

  // Panitia / Peserta Kegiatan Tingkat Provinsi
  MasterKegiatan(
    id: 'ORG-KEG-PROV-KETUA',
    kategori: SoftskillKategori.organisasi,
    nama: 'Panitia / Peserta Kegiatan Tingkat Provinsi — Ketua / Juara I',
    poin: 4,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-KEG-PROV-SEKBEN',
    kategori: SoftskillKategori.organisasi,
    nama: 'Panitia / Peserta Kegiatan Tingkat Provinsi — '
        'Sekretaris / Bendahara / Kepala Bidang / Juara II / Juara III',
    poin: 3,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-KEG-PROV-STAF',
    kategori: SoftskillKategori.organisasi,
    nama: 'Panitia / Peserta Kegiatan Tingkat Provinsi — Staf / Anggota',
    poin: 2,
    bolehDiulang: true,
  ),

  // Panitia / Peserta Kegiatan Tingkat Nasional
  MasterKegiatan(
    id: 'ORG-KEG-NAS-KETUA',
    kategori: SoftskillKategori.organisasi,
    nama: 'Panitia / Peserta Kegiatan Tingkat Nasional — Ketua / Juara I',
    poin: 5,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-KEG-NAS-SEKBEN',
    kategori: SoftskillKategori.organisasi,
    nama: 'Panitia / Peserta Kegiatan Tingkat Nasional — '
        'Sekretaris / Bendahara / Kepala Bidang / Juara II / Juara III',
    poin: 4,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-KEG-NAS-STAF',
    kategori: SoftskillKategori.organisasi,
    nama: 'Panitia / Peserta Kegiatan Tingkat Nasional — Staf / Anggota',
    poin: 3,
    bolehDiulang: true,
  ),

  // Keikutsertaan Pelatihan
  MasterKegiatan(
    id: 'ORG-LD-KEPEMIMPINAN',
    kategori: SoftskillKategori.organisasi,
    nama: 'Keikutsertaan Pelatihan — LD Kepemimpinan',
    poin: 4,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-LD-ORGANISASI',
    kategori: SoftskillKategori.organisasi,
    nama: 'Keikutsertaan Pelatihan — LD Organisasi',
    poin: 2,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-LD-EMOSIONAL',
    kategori: SoftskillKategori.organisasi,
    nama: 'Keikutsertaan Pelatihan — LD Emosional',
    poin: 2,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-LD-ADMINISTRASI',
    kategori: SoftskillKategori.organisasi,
    nama: 'Keikutsertaan Pelatihan — LD Administrasi',
    poin: 2,
    bolehDiulang: true,
  ),

  // Mempromosikan STIE-LM
  MasterKegiatan(
    id: 'ORG-PROMOSI-SMA',
    kategori: SoftskillKategori.organisasi,
    nama: 'Mempromosikan STIE-LM — Presentasi di SMA',
    poin: 4,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'ORG-PROMOSI-PAMERAN',
    kategori: SoftskillKategori.organisasi,
    nama: 'Mempromosikan STIE-LM — Petugas Pameran',
    poin: 2,
    bolehDiulang: true,
  ),

  // ==========================================================================
  // 3. PENDIDIKAN TASAWUF
  // ==========================================================================
  // Pelaksana Manakiban
  MasterKegiatan(
    id: 'TSW-MANAKIBAN-QURAN',
    kategori: SoftskillKategori.tasawuf,
    nama: "Pelaksana Manakiban — Membaca Al-Qur'an",
    poin: 4,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'TSW-MANAKIBAN-TANBIH',
    kategori: SoftskillKategori.tasawuf,
    nama: 'Pelaksana Manakiban — Tanbih',
    poin: 4,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'TSW-MANAKIBAN-TAWASUL',
    kategori: SoftskillKategori.tasawuf,
    nama: 'Pelaksana Manakiban — Tawasul',
    poin: 4,
    bolehDiulang: true,
  ),
  MasterKegiatan(
    id: 'TSW-MANAKIBAN-MANQOBAH',
    kategori: SoftskillKategori.tasawuf,
    nama: 'Pelaksana Manakiban — Manqobah',
    poin: 4,
    bolehDiulang: true,
  ),

  // Peserta Manakiban
  MasterKegiatan(
    id: 'TSW-PESERTA-MANAKIBAN',
    kategori: SoftskillKategori.tasawuf,
    nama: 'Peserta Manakiban',
    poin: 1,
    bolehDiulang: true,
  ),
];

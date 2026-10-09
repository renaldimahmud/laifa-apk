# Catatan Rilis

## [1.0.12+12] — 2026-10-09

### Fitur
- **Sebutan `@Nama` (mention)** di linimasa dan obrolan: saran nama muncul saat
  mengetik `@`, sebutan tersorot biru dan bisa diketuk untuk membuka kartu profil,
  dan notifikasi terkirim hanya kepada civitas yang benar-benar di-tag.
- **Kategori Akademik khusus non-mahasiswa.** Mahasiswa tidak lagi bisa membuat
  postingan kategori `Akademik` — di Beranda maupun semua grup jenjang. Sebagai
  gantinya, mahasiswa memakai kategori `Kreatif` (kini tersedia di grup S1, D3/KP,
  dan S2, bukan hanya Umum). Pill `Akademik` tetap tampil untuk dibaca.

### Perbaikan
- Ketuk foto lawan bicara pada ruang obrolan membuka kartu profil (layar terkunci
  saat pop-up terbuka).
- Ikon PWA memakai logo latifah37, seragam dengan ikon launcher APK.

### Kinerja
- PWA: hilangkan layar putih saat aplikasi dibuka, tambah cache offline.
- PWA: bundel font Poppins, perkecil gambar, bersihkan aset tak terpakai.

### Perubahan sisi server (Supabase — jalankan manual)
- `supabase/move_student_posts_to_kreatif.sql` — memindahkan postingan mahasiswa
  dari kategori `Akademik` ke `Kreatif` (UPDATE, tanpa menghapus).
- `supabase/enforce_akademik_non_mahasiswa.sql` — trigger penjaga: menolak
  `Akademik` dari mahasiswa di level database.
- `supabase/verify_akademik_rules.sql` — skrip pemeriksaan (LULUS/GAGAL).

---

Entri 1.0.12 mencakup seluruh perubahan sejak rilis 1.0.11.

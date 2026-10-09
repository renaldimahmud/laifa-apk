-- ============================================================================
-- Pindahkan postingan MAHASISWA dari kategori 'Akademik' ke 'Kreatif'.
--
-- CARA PAKAI
--   Salin SELURUH file ini, tempel di Supabase -> SQL Editor, lalu Run.
--   Jalankan bersamaan dengan rilis aplikasi versi baru yang menyembunyikan
--   kategori 'Akademik' dari mahasiswa (lihat _getAllowedPostCategories di
--   lib/screens/feed_screen.dart).
--
-- PENTING
--   Skrip ini TIDAK menghapus apa pun. Postingan mahasiswa yang sudah ada di
--   'Akademik' tetap utuh — hanya kolom `category`-nya diubah menjadi
--   'Kreatif'. Tidak ada baris yang hilang, tidak ada konten/gambar/komentar
--   yang tersentuh.
--
-- LATAR BELAKANG
--   Sejak versi baru, hanya Admin/Dosen/Staf yang boleh memakai kategori
--   'Akademik' — di linimasa Beranda maupun di semua grup jenjang. Aplikasi
--   sudah mencegah hal ini untuk postingan baru; skrip ini membereskan
--   postingan lama yang terlanjur tersimpan sebagai 'Akademik' oleh mahasiswa.
--
--   Kolom `category` bertipe teks biasa (bukan enum), jadi tidak perlu
--   perubahan skema — cukup UPDATE nilai.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- LANGKAH 1 — PRATINJAU (opsional tapi disarankan).
-- Lihat daftar baris yang akan berpindah, pastikan semuanya memang mahasiswa.
-- ---------------------------------------------------------------------------
select id, author_id, author_role, "group", category, left(content, 60) as cuplikan
from public.feed_posts
where lower(category) = 'akademik'
  and (
    lower(coalesce(author_role, '')) like '%mahasiswa%'
    or length(regexp_replace(coalesce(author_id, ''), '[^0-9]', '', 'g')) = 7
  )
order by created_at desc;

-- ---------------------------------------------------------------------------
-- LANGKAH 2 — EKSEKUSI. Inilah perintah pemindahannya.
-- Hanya UPDATE; tidak ada DELETE. Aman dijalankan berulang (idempoten):
-- baris yang sudah 'Kreatif' tidak lagi cocok dengan filter, jadi tidak
-- diubah dua kali.
-- ---------------------------------------------------------------------------
update public.feed_posts
set category = 'Kreatif'
where lower(category) = 'akademik'
  and (
    -- Penanda utama: peran tersimpan.
    lower(coalesce(author_role, '')) like '%mahasiswa%'
    -- Cadangan untuk baris lama yang author_role-nya kosong: aplikasi
    -- menganggap User ID 7 digit sebagai mahasiswa (lihat _resolveRole).
    or length(regexp_replace(coalesce(author_id, ''), '[^0-9]', '', 'g')) = 7
  );

-- ---------------------------------------------------------------------------
-- LANGKAH 3 — VERIFIKASI.
-- ---------------------------------------------------------------------------

-- 3a. Harus mengembalikan 0: tidak ada lagi postingan mahasiswa di Akademik.
select count(*) as sisa_akademik_mahasiswa
from public.feed_posts
where lower(category) = 'akademik'
  and (
    lower(coalesce(author_role, '')) like '%mahasiswa%'
    or length(regexp_replace(coalesce(author_id, ''), '[^0-9]', '', 'g')) = 7
  );

-- 3b. Harus mengembalikan 0: tidak ada postingan yang hilang.
--     Bandingkan dengan jumlah baris sebelum update (dari LANGKAH 1).
--     Jumlah ini akan sama sepanjang waktu — UPDATE tidak pernah menghapus.
select count(*) as total_postingan from public.feed_posts;

-- 3c. Postingan dosen/staf/admin TIDAK boleh ikut berpindah.
--     Pastikan tidak ada baris non-mahasiswa yang kini ber-kategori 'Kreatif'.
select category, count(*) as jumlah
from public.feed_posts
where lower(coalesce(author_role, '')) not like '%mahasiswa%'
  and lower(category) in ('akademik', 'kreatif')
group by category;

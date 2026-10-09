-- ============================================================================
-- PEMERIKSAAN LENGKAP: aturan kategori 'Akademik' khusus non-mahasiswa.
--
-- CARA PAKAI
--   Salin SELURUH file ini, tempel di Supabase -> SQL Editor, lalu Run.
--   Output-nya SATU tabel ringkas. Baca kolom `hasil`: LULUS / GAGAL / INFO.
--
-- AMAN
--   Skrip ini tidak mengubah atau menghapus data asli. Baris uji yang dibuat
--   untuk menguji trigger memakai penanda author_name = '__UJI_AKADEMIK__'
--   dan dihapus lagi di akhir (LANGKAH 4).
--
--   Jalankan setelah ketiga berkas ini dieksekusi:
--     - move_student_posts_to_kreatif.sql   (memindahkan data lama)
--     - enforce_akademik_non_mahasiswa.sql  (trigger penjaga)
-- ============================================================================

-- LANGKAH 0 — Bersihkan tabel bantu bila skrip ini dijalankan ulang.
drop table if exists _cek_akademik;

create temp table _cek_akademik (
  no          int,
  pemeriksaan text,
  hasil       text,
  catatan     text
);

-- ---------------------------------------------------------------------------
-- LANGKAH 1 — Pemeriksaan data (tanpa mengubah apa pun).
-- ---------------------------------------------------------------------------

-- 1. Tidak boleh ada lagi postingan mahasiswa di kategori Akademik.
insert into _cek_akademik
select 1,
       'Postingan mahasiswa di Akademik',
       case when count(*) = 0 then 'LULUS' else 'GAGAL' end,
       count(*) || ' baris tersisa (harus 0)'
from public.feed_posts
where lower(category) = 'akademik'
  and (
    lower(coalesce(author_role, '')) like '%mahasiswa%'
    or length(regexp_replace(coalesce(author_id, ''), '[^0-9]', '', 'g')) = 7
  );

-- 2. Bukti pemindahan: harus ada postingan kategori Kreatif.
insert into _cek_akademik
select 2,
       'Postingan kategori Kreatif',
       case when count(*) > 0 then 'LULUS' else 'INFO' end,
       count(*) || ' baris'
from public.feed_posts
where lower(category) = 'kreatif';

-- 3. Total postingan (bandingkan dengan sebelum migrasi — angka ini
--    seharusnya TIDAK berkurang, karena migrasi hanya UPDATE).
insert into _cek_akademik
select 3, 'Total postingan', 'INFO', count(*) || ' baris'
from public.feed_posts;

-- 4. Sisa postingan Akademik (semuanya harus milik dosen/staf/admin).
insert into _cek_akademik
select 4,
       'Sisa postingan Akademik (harus non-mahasiswa)',
       'INFO',
       count(*) || ' baris'
from public.feed_posts
where lower(category) = 'akademik';

-- ---------------------------------------------------------------------------
-- LANGKAH 2 — Pemeriksaan pemasangan trigger.
-- ---------------------------------------------------------------------------

-- 5. Fungsi penjaga ada.
insert into _cek_akademik
select 5,
       'Fungsi penjaga terpasang',
       case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
       'public.enforce_akademik_non_mahasiswa()'
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname = 'enforce_akademik_non_mahasiswa';

-- 6. Trigger terpasang dan AKTIF pada tabel feed_posts.
insert into _cek_akademik
select 6,
       'Trigger penjaga aktif di feed_posts',
       case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
       coalesce(max(case when tgenabled = 'O' then 'aktif' else 'nonaktif' end),
                'tidak terpasang')
from pg_trigger
where tgname = 'trg_feed_posts_akademik_guard'
  and tgrelid = 'public.feed_posts'::regclass;

-- ---------------------------------------------------------------------------
-- LANGKAH 3 — Uji perilaku trigger dengan baris uji (dibersihkan di LANGKAH 4).
--   Uji memakai User ID dummy 7 digit (= mahasiswa) dan 4 digit (= non-mahasiswa).
--   Bila NPM dummy itu kebetulan ada di tabel members, hasilnya mengikuti peran
--   tersimpan di members — itulah perilaku yang benar.
-- ---------------------------------------------------------------------------
do $$
begin
  -- 7. Mahasiswa + 'Akademik' -> HARUS DITOLAK.
  begin
    insert into public.feed_posts
      (author_name, author_role, author_id, "group", category, content,
       likes_count, liked_by, user_reactions, comments_count)
    values
      ('__UJI_AKADEMIK__', 'Mahasiswa', '9999999', 'Umum', 'Akademik', 'uji',
       0, '{}', '{}', 0);
    insert into _cek_akademik
    values (7, 'Mahasiswa menulis Akademik', 'GAGAL',
            'seharusnya ditolak, tetapi berhasil');
  exception when others then
    insert into _cek_akademik
    values (7, 'Mahasiswa menulis Akademik', 'LULUS', 'ditolak: ' || left(sqlerrm, 90));
  end;

  -- 8. Mahasiswa + 'Kreatif' -> HARUS DITERIMA.
  begin
    insert into public.feed_posts
      (author_name, author_role, author_id, "group", category, content,
       likes_count, liked_by, user_reactions, comments_count)
    values
      ('__UJI_AKADEMIK__', 'Mahasiswa', '9999999', 'Umum', 'Kreatif', 'uji',
       0, '{}', '{}', 0);
    insert into _cek_akademik
    values (8, 'Mahasiswa menulis Kreatif', 'LULUS', 'diterima');
  exception when others then
    insert into _cek_akademik
    values (8, 'Mahasiswa menulis Kreatif', 'GAGAL', 'ditolak: ' || left(sqlerrm, 90));
  end;

  -- 9. Non-mahasiswa + 'Akademik' -> HARUS DITERIMA.
  begin
    insert into public.feed_posts
      (author_name, author_role, author_id, "group", category, content,
       likes_count, liked_by, user_reactions, comments_count)
    values
      ('__UJI_AKADEMIK__', 'Dosen', '9999', 'Umum', 'Akademik', 'uji',
       0, '{}', '{}', 0);
    insert into _cek_akademik
    values (9, 'Dosen/Staf menulis Akademik', 'LULUS', 'diterima');
  exception when others then
    insert into _cek_akademik
    values (9, 'Dosen/Staf menulis Akademik', 'GAGAL', 'ditolak: ' || left(sqlerrm, 90));
  end;
end $$;

-- ---------------------------------------------------------------------------
-- LANGKAH 4 — Hapus baris uji (hanya yang bertanda '__UJI_AKADEMIK__').
-- ---------------------------------------------------------------------------
delete from public.feed_posts where author_name = '__UJI_AKADEMIK__';

-- ---------------------------------------------------------------------------
-- LANGKAH 5 — HASIL. Inilah satu-satunya tabel yang perlu Anda baca.
-- ---------------------------------------------------------------------------
select pemeriksaan, hasil, catatan
from _cek_akademik
order by no;

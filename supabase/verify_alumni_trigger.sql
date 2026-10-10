-- ============================================================================
-- UJI ULANG: penjaga Forum Alumni (hanya baris 8-10).
--
-- KAPAN DIPAKAI
--   Ketika forum_alumni_and_group_chat.sql sudah dijalankan dan baris 1-7
--   LULUS, tetapi baris 8-10 belum sempat teruji — mis. karena tabel
--   `members` menolak baris uji. Berkas ini TIDAK mengulang Bagian A dan B.
--
--   Berkas ini juga aman dijalankan sebagai pemeriksaan rutin kapan saja,
--   mis. setelah ada anggota yang ditandai alumni, untuk memastikan aturannya
--   masih berlaku.
--
-- AMAN
--   Tidak mengubah skema, tidak mengubah hak akses, dan tidak menyentuh data
--   siapa pun. Satu-satunya baris yang ditulis adalah dua baris uji bertanda
--   nama '__UJI_ALUMNI__' / '__UJI_PROBE__' yang DIHAPUS LAGI di bagian akhir.
--
-- CARA PAKAI
--   Salin SELURUH berkas ini, tempel di Supabase -> SQL Editor, lalu Run.
--   Baca tabel terakhir: ketiga barisnya harus LULUS.
-- ============================================================================

drop table if exists _cek_fitur;

create temp table _cek_fitur (
  no          int,
  pemeriksaan text,
  hasil       text,   -- LULUS / GAGAL / INFO
  catatan     text
);

-- ---------------------------------------------------------------------------
-- PRASYARAT
--   Berhenti lebih awal dengan pesan yang jelas kalau berkas pemasangan belum
--   dijalankan. Tanpa ini, kegagalannya hanya tampak sebagai "ditolak" di
--   baris 9 — padahal penyebabnya trigger yang belum ada, bukan aturan yang
--   bekerja.
-- ---------------------------------------------------------------------------
do $$
declare
  v_trigger int;
  v_kolom   int;
begin
  select count(*) into v_trigger
  from pg_trigger
  where tgname = 'trg_feed_posts_alumni_guard'
    and tgrelid = 'public.feed_posts'::regclass;

  select count(*) into v_kolom
  from information_schema.columns
  where table_schema = 'public' and table_name = 'members'
    and column_name = 'alumni';

  if v_trigger = 0 or v_kolom = 0 then
    raise exception
      'Prasyarat belum lengkap: jalankan supabase/forum_alumni_and_group_chat.sql lebih dulu.';
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- UJI 8-10
-- ---------------------------------------------------------------------------
do $$
declare
  v_probe_ok boolean := false;
  v_msg      text;
  v_kurang   text;
begin
  -- Kolom WAJIB pada `members` yang belum kita isi dan tidak punya nilai
  -- bawaan. Ditanyakan lebih dulu supaya bila ada kolom NOT NULL lain yang
  -- tidak diketahui, pesannya langsung MENYEBUT namanya — bukan "gagal" yang
  -- membuat pemasang harus menebak. Tambahkan kolom yang disebut di situ ke
  -- daftar kolom pada perintah insert di bawah, lalu jalankan ulang.
  select string_agg(c.column_name, ', ' order by c.column_name)
    into v_kurang
  from information_schema.columns c
  where c.table_schema = 'public' and c.table_name = 'members'
    and c.is_nullable = 'NO'
    and c.column_default is null
    and c.column_name not in ('npm', 'nama', 'role', 'alumni', 'password');

  if v_kurang is not null then
    insert into _cek_fitur values (8, 'Uji perilaku trigger alumni', 'INFO',
      'dilewati: kolom members wajib diisi tetapi belum diketahui: ' || v_kurang);
    return;
  end if;

  -- Anggota uji ber-tanda alumni.
  --
  -- `password` diisi 64 angka nol: panjangnya sah sebagai SHA-256 heksadesimal
  -- (bentuk yang dipakai kolom ini), tetapi bukan hasil hash dari sandi mana
  -- pun — jadi baris uji ini tidak bisa dipakai masuk. Barisnya dihapus lagi
  -- di bagian akhir.
  begin
    insert into public.members (npm, nama, role, alumni, password)
    values ('9999998', '__UJI_ALUMNI__', 'Alumni', true,
            '0000000000000000000000000000000000000000000000000000000000000000')
    on conflict (npm) do update set alumni = true;
  exception when others then
    insert into _cek_fitur values (8, 'Uji perilaku trigger alumni', 'INFO',
      'dilewati: anggota uji tidak bisa dibuat (' || left(sqlerrm, 70) || ')');
    return;
  end;

  -- Probe: pastikan feed_posts menerima insert biasa sebelum menguji aturan.
  -- Tanpa langkah ini, kegagalan baris 9 dan 10 tidak bisa dibedakan antara
  -- "ditolak aturan" dan "tabelnya sendiri menolak penulisan".
  begin
    insert into public.feed_posts
      (author_name, author_role, author_id, "group", category, content, created_at)
    values ('__UJI_PROBE__', 'Mahasiswa', '9999999', 'Umum', 'Kreatif', 'uji', now());
    v_probe_ok := true;
  exception when others then
    v_msg := left(sqlerrm, 70);
  end;

  if not v_probe_ok then
    insert into _cek_fitur values (8, 'Uji perilaku trigger alumni', 'INFO',
      'dilewati: feed_posts menolak insert dasar (' || v_msg || ')');
    return;
  end if;

  -- (a) Mahasiswa 7 digit menulis di Forum Alumni -> HARUS DITOLAK.
  begin
    insert into public.feed_posts
      (author_name, author_role, author_id, "group", category, content, created_at)
    values ('__UJI_PROBE__', 'Mahasiswa', '9999999', 'Forum Alumni', 'Silaturahmi', 'uji', now());
    insert into _cek_fitur values (8, 'Mahasiswa menulis di Forum Alumni', 'GAGAL',
      'seharusnya ditolak, tetapi berhasil');
  exception when others then
    insert into _cek_fitur values (8, 'Mahasiswa menulis di Forum Alumni', 'LULUS',
      'ditolak: ' || left(sqlerrm, 70));
  end;

  -- (b) Anggota ber-alumni = true -> HARUS DITERIMA.
  begin
    insert into public.feed_posts
      (author_name, author_role, author_id, "group", category, content, created_at)
    values ('__UJI_ALUMNI__', 'Alumni', '9999998', 'Forum Alumni', 'Silaturahmi', 'uji', now());
    insert into _cek_fitur values (9, 'Alumni menulis di Forum Alumni', 'LULUS',
      'diterima');
  exception when others then
    insert into _cek_fitur values (9, 'Alumni menulis di Forum Alumni', 'GAGAL',
      'ditolak: ' || left(sqlerrm, 70));
  end;

  -- (c) Grup lain tidak boleh terkena aturan -> HARUS DITERIMA.
  begin
    insert into public.feed_posts
      (author_name, author_role, author_id, "group", category, content, created_at)
    values ('__UJI_PROBE__', 'Mahasiswa', '9999999', 'Umum', 'Kreatif', 'uji', now());
    insert into _cek_fitur values (10, 'Mahasiswa menulis di grup Umum', 'LULUS',
      'diterima');
  exception when others then
    insert into _cek_fitur values (10, 'Mahasiswa menulis di grup Umum', 'GAGAL',
      'ditolak: ' || left(sqlerrm, 70));
  end;
end $$;

-- ---------------------------------------------------------------------------
-- BERSIHKAN BARIS UJI
--   Postingan lebih dulu, baru anggotanya (urutan tidak penting di sini, tetapi
--   supaya jelas tidak ada yang tertinggal).
-- ---------------------------------------------------------------------------
do $$
begin
  delete from public.feed_posts
  where author_name in ('__UJI_PROBE__', '__UJI_ALUMNI__');
exception when others then null;
end $$;

do $$
begin
  delete from public.members
  where npm = '9999998' and nama = '__UJI_ALUMNI__';
exception when others then
  insert into _cek_fitur values (90, 'Bersihkan anggota uji', 'INFO',
    'tidak terhapus: ' || left(sqlerrm, 70));
end $$;

-- Sisa baris uji — harus 0. Menampilkan angkanya, bukan hanya mengandalkan
-- penghapusan yang "seharusnya berhasil".
insert into _cek_fitur
select 91, 'Tidak ada sisa baris uji',
  case when count(*) = 0 then 'LULUS' else 'GAGAL' end,
  count(*) || ' baris tertinggal'
from public.feed_posts
where author_name in ('__UJI_PROBE__', '__UJI_ALUMNI__');

-- HASIL: ketiga baris (8, 9, 10) harus LULUS.
select no, pemeriksaan, hasil, catatan
from _cek_fitur
order by no;

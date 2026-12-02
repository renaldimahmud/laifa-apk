-- ============================================================================
-- REALTIME UNTUK KATALOG BUKU FISIK
--   Memasukkan public.physical_books ke publikasi `supabase_realtime`.
--
--   Dengan ini, layar "Tambah Peminjaman" langsung menyegarkan daftar buku
--   setiap kali baris di physical_books ditambah / diubah / dihapus — termasuk
--   bila entry dilakukan dari Dashboard Supabase, tanpa perlu menutup layar
--   atau menekan tombol segarkan.
--
-- CARA PAKAI
--   Salin SELURUH berkas ini, tempel di Supabase -> SQL Editor, lalu Run.
--   Aman dijalankan berulang (idempoten) dan tidak mengubah data apa pun.
--
-- TANPA BERKAS INI
--   Aplikasi tetap berjalan dan daftar buku tetap akurat: layar mengambil
--   ulang seluruh katalog setiap kali picker buku dibuka, dan tombol segarkan
--   di dalam picker tetap tersedia. Yang hilang hanyalah kesegeraan saat
--   layar peminjaman sedang terbuka.
-- ============================================================================

do $$
begin
  if to_regclass('public.physical_books') is null then
    raise exception 'Tabel public.physical_books tidak ditemukan. Berkas ini tidak bisa dipasang.';
  end if;

  if not exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) then
    raise exception 'Publikasi supabase_realtime tidak ada. Ini bukan Supabase standar; periksa konfigurasi server.';
  end if;

  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'physical_books'
  ) then
    execute 'alter publication supabase_realtime add table public.physical_books';
  end if;

  -- Realtime cukup memakai replica identity default. Aplikasi hanya memakai
  -- event sebagai pemicu untuk mengambil ulang data, sehingga tidak perlu
  -- (dan tidak sebaiknya) mengirim seluruh kolom lama lewat WAL.
  if exists (
    select 1
    from pg_class
    where oid = 'public.physical_books'::regclass
      and relreplident = 'f'
  ) then
    execute 'alter table public.physical_books replica identity default';
  end if;
end $$;

-- ===========================================================================
-- PEMERIKSAAN MANDIRI
--   Jalankan berkas ini, lalu baca HANYA tabel terakhir yang muncul.
-- ===========================================================================
drop table if exists _cek_fitur;

create temp table _cek_fitur (
  no          int,
  pemeriksaan text,
  hasil       text,   -- LULUS / GAGAL / INFO
  catatan     text
);

insert into _cek_fitur
select 1, 'physical_books terdaftar di publikasi supabase_realtime',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' baris publikasi (harus 1)'
from pg_publication_tables
where pubname = 'supabase_realtime'
  and schemaname = 'public'
  and tablename = 'physical_books';

insert into _cek_fitur
select 2, 'Publikasi supabase_realtime ada',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' publikasi'
from pg_publication
where pubname = 'supabase_realtime';

insert into _cek_fitur
select 3, 'wal_level = logical',
  case when current_setting('wal_level') = 'logical' then 'LULUS' else 'GAGAL' end,
  'wal_level = ' || current_setting('wal_level') || ' (harus logical)';

insert into _cek_fitur
select 4, 'replica identity physical_books BUKAN full',
  case (select relreplident from pg_class
        where oid = to_regclass('public.physical_books'))
    when 'f' then 'GAGAL'
    else 'LULUS'
  end,
  coalesce((
    select case relreplident
      when 'f' then 'full — seluruh kolom lama ikut terkirim ke pelanggan realtime'
      when 'd' then 'default (yang diinginkan)'
      when 'n' then 'nothing'
      when 'i' then 'index'
      else relreplident::text
    end
    from pg_class where oid = to_regclass('public.physical_books')
  ), 'tabel tidak ditemukan');

-- HASIL AKHIR: inilah satu-satunya tabel yang perlu Anda baca.
select no, pemeriksaan, hasil, catatan from _cek_fitur order by no;

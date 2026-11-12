-- ============================================================================
-- REALTIME UNTUK OBROLAN
--   Memasukkan public.chat_messages ke publikasi `supabase_realtime` supaya
--   pesan baru langsung sampai ke aplikasi, tanpa menunggu putaran polling.
--
-- CARA PAKAI
--   Salin SELURUH berkas ini, tempel di Supabase -> SQL Editor, lalu Run.
--   Aman dijalankan berulang (idempoten) dan tidak mengubah data apa pun.
--   Di bagian akhir ada tabel pemeriksaan: semua barisnya harus LULUS.
--
-- TANPA BERKAS INI
--   Aplikasi tetap berjalan. Pesan baru muncul lewat jaring pengaman berkala
--   yang dipasang di aplikasi: <= 15 detik di dalam ruang obrolan, <= 30 detik
--   di daftar obrolan. Yang hilang hanyalah kesegeraannya.
--
-- MENGAPA `replica identity` TIDAK DINYALAKAN — DAN DIPAKSAKAN MATI
--   Untuk menerima event UPDATE/DELETE yang disaring `room_id`, Postgres perlu
--   `replica identity full`. Tetapi dengan pengaturan itu, setiap event membawa
--   SELURUH kolom lama di `oldRecord` — termasuk isi pesan yang sudah ditarik
--   (`unsendMessage`) dan koordinat lokasi yang sengaja ditarik otomatis demi
--   privasi. Anon key tertanam di dalam APK, dan RLS tidak berlaku untuk event
--   DELETE, sehingga isi yang sengaja dihapus justru bisa dipanen siapa pun
--   yang berlangganan realtime. Selain itu, setiap UPDATE — termasuk penandaan
--   "sudah dibaca" yang paling sering terjadi — menulis seluruh baris lama ke
--   WAL.
--
--   Berkas ini karena itu MEMASTIKAN tabelnya memakai identity default:
--   pesan baru (INSERT) langsung terlihat, sedangkan sunting/tarik/hapus dari
--   perangkat lain diselesaikan oleh penyegaran berkala aplikasi. Itu
--   pertukaran yang dipilih sadar, bukan kelalaian.
--
--   Pemeriksaan baris 3 di bagian akhir akan GAGAL bila pengaturan ini kembali
--   menjadi `full` di kemudian hari.
-- ============================================================================

do $$
begin
  if to_regclass('public.chat_messages') is null then
    raise exception 'Tabel public.chat_messages tidak ditemukan. Berkas ini tidak bisa dipasang.';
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
      and tablename = 'chat_messages'
  ) then
    execute 'alter publication supabase_realtime add table public.chat_messages';
  end if;

  -- PAKSA identity default. Bila database ini pernah diatur `full` (mis. saat
  -- menyiapkan realtime lebih dulu), isi pesan yang sudah ditarik akan ikut
  -- terkirim ke setiap pelanggan. Diturunkan kembali ke default.
  if exists (
    select 1
    from pg_class
    where oid = 'public.chat_messages'::regclass
      and relreplident = 'f'
  ) then
    execute 'alter table public.chat_messages replica identity default';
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
select 1, 'chat_messages terdaftar di publikasi supabase_realtime',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' baris publikasi (harus 1)'
from pg_publication_tables
where pubname = 'supabase_realtime'
  and schemaname = 'public'
  and tablename = 'chat_messages';

insert into _cek_fitur
select 2, 'Publikasi supabase_realtime ada',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' publikasi'
from pg_publication
where pubname = 'supabase_realtime';

-- 3. replica identity WAJIB bukan `full`.
--    Dengan `full`, setiap UPDATE/DELETE membawa seluruh isi lama — termasuk
--    pesan yang sudah ditarik dan koordinat lokasi yang kedaluwarsa — ke setiap
--    pelanggan realtime. Anon key tertanam di APK dan RLS tidak berlaku untuk
--    DELETE, jadi ini bukan kekhawatiran teoretis.
insert into _cek_fitur
select 3, 'replica identity chat_messages BUKAN full',
  case (select relreplident from pg_class
        where oid = to_regclass('public.chat_messages'))
    when 'f' then 'GAGAL'
    else 'LULUS'
  end,
  coalesce((
    select case relreplident
      when 'f' then 'full — isi pesan lama ikut terkirim ke pelanggan realtime'
      when 'd' then 'default (yang diinginkan)'
      when 'n' then 'nothing'
      when 'i' then 'index'
      else relreplident::text
    end
    from pg_class where oid = to_regclass('public.chat_messages')
  ), 'tabel tidak ditemukan');

insert into _cek_fitur
select 4, 'INFO: batas yang disengaja', 'INFO',
  'INSERT (pesan baru) datang seketika. Sunting/tarik/hapus dari perangkat lain '
  'tidak dikirim realtime demi tidak membocorkan isi lama; aplikasi '
  'menyelesaikannya lewat penyegaran <= 15 detik (ruang) / <= 30 detik (daftar).';

-- 5. Tanpa `wal_level = logical`, publikasi tidak mengalirkan apa pun.
--    Di Supabase nilainya sudah logical; pemeriksaan ini menjaga pemasangan
--    lain yang mengira realtime-nya menyala padahal tidak.
insert into _cek_fitur
select 5, 'wal_level = logical',
  case when current_setting('wal_level') = 'logical' then 'LULUS' else 'GAGAL' end,
  'wal_level = ' || current_setting('wal_level') || ' (harus logical)';

-- HASIL AKHIR: inilah satu-satunya tabel yang perlu Anda baca.
select no, pemeriksaan, hasil, catatan from _cek_fitur order by no;

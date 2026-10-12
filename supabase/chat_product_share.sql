-- ===========================================================================
-- KARTU BARANG BUMK DI DALAM OBROLAN
--
-- Jalankan SEKALI di Supabase -> SQL Editor, LEBIH DULU daripada merilis
-- aplikasi yang memuat fitur ini. Aman dijalankan berulang kali.
--
-- Sifat berkas ini: HANYA MENAMBAH SATU KOLOM. Tidak ada pesan lama yang
-- tersentuh, dan aplikasi versi lama tetap bekerja tanpa perubahan — pesan
-- kartu barang dikirim dengan `content` berisi nama dan harganya, sehingga
-- versi lama menampilkannya sebagai pesan teks biasa.
--
-- Cara membaca hasilnya: jalankan seluruh berkas, lalu baca HANYA tabel
-- terakhir yang muncul. Semua baris 1-4 harus LULUS sebelum aplikasi dipakai.
-- Baris 5 boleh INFO: itu daftar hak akses untuk ditinjau, bukan uji lulus.
-- ===========================================================================


-- ===========================================================================
-- BAGIAN A — KOLOM
-- ===========================================================================

-- A1. Rujukan ke iklan BUMK Marketplace.
--
-- Menyimpan `bumk_products.id` sebagai teks, sama seperti `poll_id` pada
-- supabase/chat_polls.sql dan TIDAK memakai foreign key. Alasannya bukan
-- kelalaian: iklan boleh dihapus penjualnya kapan saja, sedangkan pesan yang
-- sudah terkirim harus tetap ada di riwayat obrolan. Dengan rujukan lunak,
-- kartunya cukup berubah menjadi keterangan "Iklan sudah tidak ada", bukan
-- menghapus percakapan yang sudah berjalan.
alter table public.chat_messages add column if not exists product_id text;

comment on column public.chat_messages.product_id is
  'Id iklan BUMK (bumk_products.id) pada pesan berbagi barang. Diisi HANYA '
  'ketika attachment_type = ''produk''. Rujukan lunak: iklan yang sudah '
  'dihapus tidak menghapus pesannya — kartunya berubah jadi keterangan '
  '"Iklan sudah tidak ada".';

-- Dipakai saat membaca kartu barang di riwayat obrolan. Hanya baris yang
-- benar-benar kartu barang yang diindeks; sebagian besar baris bernilai NULL
-- dan tidak perlu ikut masuk indeks.
create index if not exists idx_chat_messages_product
  on public.chat_messages (product_id)
  where product_id is not null;


-- ===========================================================================
-- BAGIAN B — PEMERIKSAAN MANDIRI
--   Jalankan berkas ini, lalu baca HANYA tabel terakhir yang muncul.
--   Baris 1-4 harus LULUS. Kalau ada yang GAGAL, JANGAN rilis aplikasinya.
--   Baris 5 boleh INFO: itu daftar hak akses untuk ditinjau, bukan uji lulus.
-- ===========================================================================

drop table if exists _cek_kartu_barang;

create temp table _cek_kartu_barang (
  no          int,
  pemeriksaan text,
  hasil       text,   -- LULUS / GAGAL / INFO
  catatan     text
);

-- 1. Kolomnya terpasang.
insert into _cek_kartu_barang
select 1, 'Kolom chat_messages.product_id ada',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 1 kolom'
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_messages'
  and column_name = 'product_id';

-- 2. Boleh kosong. Kalau NOT NULL, SETIAP pesan biasa (teks, foto, stiker)
--    ikut ditolak server dan obrolan mati seluruhnya.
--
--    Diringkas dengan bool_and supaya barisnya TETAP muncul walau kolomnya
--    tidak ada: hasil kosong akan terbaca sebagai "tidak ada masalah", padahal
--    justru itu masalahnya.
insert into _cek_kartu_barang
select 2, 'Kolom boleh kosong (nullable)',
  case when bool_and(is_nullable = 'YES') then 'LULUS' else 'GAGAL' end,
  coalesce(string_agg(distinct 'is_nullable = ' || is_nullable, ', '),
           'kolom tidak ditemukan')
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_messages'
  and column_name = 'product_id';

-- 3. Bertipe teks, bukan integer: id iklan diambil apa adanya dari aplikasi
--    dan dibandingkan sebagai teks di beberapa tempat.
insert into _cek_kartu_barang
select 3, 'Kolom bertipe teks',
  case when bool_and(data_type = 'text') then 'LULUS' else 'GAGAL' end,
  coalesce(string_agg(distinct 'data_type = ' || data_type, ', '),
           'kolom tidak ditemukan')
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_messages'
  and column_name = 'product_id';

-- 4. Indeksnya terpasang, supaya membaca kartu di riwayat tidak memindai
--    seluruh tabel obrolan.
insert into _cek_kartu_barang
select 4, 'Indeks idx_chat_messages_product ada',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 1 indeks'
from pg_indexes
where schemaname = 'public' and indexname = 'idx_chat_messages_product';

-- 5. INFO: siapa saja yang boleh menulis kolom ini.
insert into _cek_kartu_barang
select 5, 'Hak akses kolom (tinjau, bukan uji)',
  'INFO',
  coalesce(string_agg(distinct grantee, ', '), 'tidak ada grant eksplisit — '
    'mengikuti hak tabel chat_messages')
from information_schema.column_privileges
where table_schema = 'public' and table_name = 'chat_messages'
  and column_name = 'product_id'
  and grantee in ('anon', 'authenticated', 'PUBLIC');

select no, pemeriksaan, hasil, catatan
from _cek_kartu_barang
order by no;

drop table if exists _cek_kartu_barang;

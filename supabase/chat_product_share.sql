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
-- terakhir yang muncul. Semua baris 1-5 harus LULUS sebelum aplikasi dipakai.
-- Baris 6 boleh INFO: itu daftar hak akses untuk ditinjau, bukan uji lulus.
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
--   Baris 1-5 harus LULUS. Kalau ada yang GAGAL, JANGAN rilis aplikasinya.
--   Baris 6 boleh INFO: itu daftar hak akses untuk ditinjau, bukan uji lulus.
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

-- 4. Indeksnya terpasang DAN benar-benar menunjuk product_id.
--
--    Memeriksa keberadaannya saja tidak ada gunanya: `create index if not
--    exists` di Bagian A mengerjakan hal itu, jadi hasilnya selalu LULUS —
--    baris yang tidak pernah bisa GAGAL hanya memberi rasa aman yang kosong.
--
--    Yang TIDAK dijamin perintah itu: bila nama `idx_chat_messages_product`
--    ternyata sudah dipakai indeks lain di tabel ini, pembuatannya dilewati
--    diam-diam dan yang terpasang adalah indeks yang bukan milik kita —
--    pembacaan kartu di riwayat tetap memindai seluruh tabel obrolan, tanpa
--    satu pun tanda di layar. Karena itu definisinya ikut diperiksa.
insert into _cek_kartu_barang
select 4, 'Indeks idx_chat_messages_product ada dan menunjuk product_id',
  case when count(*) = 1 and bool_and(indexdef ilike '%(product_id)%')
       then 'LULUS' else 'GAGAL' end,
  coalesce(string_agg(indexdef, ' | '), 'tidak ada indeks bernama itu')
from pg_indexes
where schemaname = 'public' and indexname = 'idx_chat_messages_product';

-- 5. Tidak ada CHECK constraint yang menolak nilai 'produk'.
--
--    Kolom ini hanya berguna kalau nilainya boleh ditulis, dan nilai
--    `attachment_type` dipakai bergantian oleh versi aplikasi yang berbeda
--    ('image', 'sticker', 'poll', kini 'produk'). Bila tabel `chat_messages`
--    dahulu dibuat lewat dashboard Supabase dan bukan lewat berkas di folder
--    ini, bisa ada CHECK constraint yang mendaftar nilai yang diizinkan
--    secara eksplisit — di situ 'produk' ditolak server sebelum kolomnya
--    sempat terisi, dan yang terlihat di aplikasi hanyalah pengiriman yang
--    gagal tanpa sebab yang jelas.
--
--    Yang diperiksa hanya constraint yang benar-benar MENYEBUT
--    attachment_type; definisinya ditampilkan apa adanya di catatan supaya
--    bisa ditinjau. Constraint yang sudah memuat 'produk' tetap LULUS.
insert into _cek_kartu_barang
select 5, 'Tidak ada CHECK constraint yang menolak ''produk''',
  case
    when count(*) filter (
           where pg_get_constraintdef(c.oid) not ilike '%produk%'
         ) = 0 then 'LULUS'
    else 'GAGAL'
  end,
  coalesce(
    string_agg(c.conname || ': ' || pg_get_constraintdef(c.oid), ' | '),
    'tidak ada CHECK constraint yang menyebut attachment_type')
from pg_constraint c
join pg_class t on t.oid = c.conrelid
join pg_namespace n on n.oid = t.relnamespace
where n.nspname = 'public'
  and t.relname = 'chat_messages'
  and c.contype = 'c'
  and pg_get_constraintdef(c.oid) ilike '%attachment_type%';

-- 6. INFO: siapa saja yang boleh menulis kolom ini.
insert into _cek_kartu_barang
select 6, 'Hak akses kolom (tinjau, bukan uji)',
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


-- ===========================================================================
-- BAGIAN C — HANYA BILA BARIS 5 BERBUNYI "GAGAL"
--
-- Sengaja ditulis sebagai KOMENTAR, bukan kode yang ikut berjalan: `drop
-- constraint` adalah satu-satunya tindakan yang dapat merusak di berkas ini
-- (ia membuang aturan yang mungkin sengaja dipasang), dan nama serta isi
-- constraint-nya baru diketahui setelah baris 5 diperiksa. Menjalankannya
-- otomatis berarti membuang aturan yang belum pernah dibaca.
--
-- Bila baris 5 GAGAL: catatannya sudah memuat nama constraint beserta seluruh
-- definisinya. Salin daftar nilai yang ADA di definisi itu, tambahkan 'produk',
-- lalu jalankan dua perintah berikut dengan nama constraint tersebut.
--
-- Contoh — samakan daftar nilainya dengan definisi yang muncul di catatan,
-- JANGAN memakai daftar contoh ini apa adanya:
--
-- alter table public.chat_messages
--   drop constraint chat_messages_attachment_type_check;
--
-- alter table public.chat_messages
--   add constraint chat_messages_attachment_type_check
--   check (attachment_type is null or attachment_type = any (array[
--     'image', 'file', 'location', 'sticker', 'poll', 'produk'
--   ]));
--
-- Sesudah itu jalankan ulang SELURUH berkas ini: baris 5 harus berubah
-- menjadi LULUS.
-- ===========================================================================

-- ===========================================================================
-- STIKER OBROLAN
--
-- Jalankan SEKALI di Supabase -> SQL Editor, LEBIH DULU daripada merilis
-- aplikasi yang memuat fitur ini. Aman dijalankan berulang kali.
--
-- Sifat berkas ini: HANYA MENAMBAH. Tidak ada pesan lama yang tersentuh, dan
-- aplikasi versi lama tetap bekerja tanpa perubahan sedikit pun.
--
-- Cara membaca hasilnya: jalankan seluruh berkas, lalu baca HANYA tabel
-- terakhir yang muncul. Semua baris 1-6 harus LULUS sebelum aplikasi dipakai.
-- Baris 7-8 boleh INFO: keduanya daftar untuk ditinjau, bukan uji lulus/gagal.
-- ===========================================================================


-- ===========================================================================
-- BAGIAN A — TABEL
-- ===========================================================================

-- A1. Katalog stiker.
--
-- Tabel ini HANYA katalog. Stiker yang sudah terkirim TIDAK menunjuk ke sini —
-- ia baris biasa di `chat_messages` dengan attachment_type = 'sticker' dan
-- attachment_url berisi URL gambarnya, persis seperti 'image' dan 'location'.
--
-- Kenapa dipisah begitu, dan kenapa itu justru inti fiturnya:
--
--   * Mengirim stiker jadi seringan mengirim teks. Yang di-insert hanya satu
--     baris; tidak ada unggahan berkas, tidak ada baris katalog baru.
--   * Gambarnya diunggah SEKALI ke bucket `campus-media` (awalan `stickers/`),
--     lalu URL-nya dipakai ulang oleh semua orang, selamanya.
--   * Karena URL-nya dipakai ulang, MENGHAPUS BARIS DI SINI TIDAK BOLEH
--     diikuti menghapus berkasnya di storage. Berkas yang hilang akan
--     mematahkan gambar pada setiap pesan lama yang menunjuk URL itu —
--     termasuk pesan di ruang obrolan yang tidak bisa disunting lagi.
--     Aplikasi hanya menghapus barisnya; berkasnya sengaja ditinggal.
create table if not exists public.chat_stickers (
  id               uuid primary key default gen_random_uuid(),
  nama             text not null default 'Stiker',
  image_url        text not null,
  uploaded_by      text not null,
  uploaded_by_name text,
  created_at       timestamptz not null default now()
);

comment on table public.chat_stickers is
  'Katalog stiker yang boleh dikirim di obrolan. Diisi admin, dan hanya admin — '
  'lihat catatan panjang di BAGIAN C soal seberapa jauh batas itu benar-benar '
  'ditegakkan. Stiker yang terkirim tidak menunjuk ke baris di sini.';

comment on column public.chat_stickers.nama is
  'Label stiker untuk layar Admin. Tidak pernah ditampilkan di gelembung '
  'obrolan — di sana stiker hanya berupa gambarnya.';

comment on column public.chat_stickers.image_url is
  'URL publik gambar di bucket campus-media. Dipakai ulang oleh SETIAP pesan '
  'stiker, jadi berkasnya tidak boleh dihapus selama masih ada pesan lama yang '
  'menunjuk ke sini.';

comment on column public.chat_stickers.uploaded_by is
  'Npm atau id admin yang mengunggah. Hanya untuk penelusuran, bukan penjaga — '
  'tidak ada trigger yang memeriksanya.';


-- ===========================================================================
-- BAGIAN B — PELENGKAP
--   `create table if not exists` diam-diam melewati tabel yang sudah ada, jadi
--   tiap kolom ditambahkan ulang satu per satu. Tanpa blok ini, tabel yang
--   terlanjur dibuat oleh versi berkas yang lebih tua akan kekurangan kolom
--   tanpa satu pun galat muncul.
-- ===========================================================================

alter table public.chat_stickers add column if not exists nama             text default 'Stiker';
alter table public.chat_stickers add column if not exists image_url        text;
alter table public.chat_stickers add column if not exists uploaded_by      text;
alter table public.chat_stickers add column if not exists uploaded_by_name text;
alter table public.chat_stickers add column if not exists created_at       timestamptz default now();

-- Grid pemilih stiker selalu dibaca urut terbaru, jadi indeksnya mengikuti.
create index if not exists idx_chat_stickers_created
  on public.chat_stickers (created_at desc);

-- Satu gambar, satu baris katalog.
--
-- Aplikasi sudah memeriksa kembarannya sebelum mengunggah, tetapi pemeriksaan
-- itu berjalan di klien dan bisa dilewati dua admin yang menekan unggah nyaris
-- bersamaan. Tanpa indeks ini, keduanya lolos dan papannya memperlihatkan
-- stiker kembar — yang lalu tidak pernah bisa dibereskan sendiri, sebab
-- pemeriksaan berikutnya hanya menemukan salah satunya.
--
-- Aman dipasang sekarang karena kuncinya diturunkan dari ISI berkas: dua baris
-- dengan gambar yang sama persis memang tidak pernah diinginkan. Kalau tabel
-- ini terlanjur memuat kembaran, perintah ini akan GAGAL dan berkata apa
-- adanya — itu disengaja; baris kembarnya perlu dibersihkan lebih dulu, bukan
-- dibiarkan dengan indeks yang tidak jadi terpasang.
create unique index if not exists chat_stickers_image_url_key
  on public.chat_stickers (image_url);


-- ===========================================================================
-- BAGIAN C — PENJAGA SISI SERVER
-- ===========================================================================

-- JUJUR SOAL BATASNYA — dan di sini batasnya lebih lebar daripada di tempat
-- lain, jadi perlu dikatakan apa adanya:
--
-- Tidak ada trigger penjaga di tabel ini, dan itu BUKAN kelalaian.
-- `chat_polls.sql` bisa menegakkan "hanya admin grup yang boleh membuat survei"
-- karena jawabannya ADA DI DATABASE: `chat_group_members.role`. Untuk admin
-- perpustakaan, jawaban itu tidak ada di mana pun. Proyek ini tidak memakai
-- Supabase Auth; status admin hanya hidup di `shared_preferences` perangkat
-- lewat `AdminService.isAdminLoggedIn`. Trigger yang memeriksa kolom role
-- anggota akan menolak admin sungguhan dan meloloskan siapa pun yang bisa
-- menulis kolom itu — penjaga yang salah lebih buruk daripada tidak ada
-- penjaga, karena ia memberi rasa aman yang palsu.
--
-- Jadi batas "hanya admin yang boleh menambah stiker" ditegakkan DI TAMPILAN:
-- layar Admin › Stiker hanya bisa dibuka dari dasbor admin. Siapa pun yang
-- paham teknis tetap bisa mengirim permintaan langsung ke API dengan anon key
-- yang tertanam di APK. Itu batas yang sama persis dengan yang sudah dicatat di
-- `forum_alumni_and_group_chat.sql` dan `chat_polls.sql`.

-- Hak akses.
--   Sama seperti tabel obrolan lain: RLS tidak dipakai, GRANT yang mengatur.
--   UPDATE sengaja TIDAK diberikan — tidak ada satu pun jalur di aplikasi yang
--   menyunting stiker. Menambah hak yang tidak dipakai hanya memperbesar
--   permukaan yang perlu dijaga.
alter table public.chat_stickers disable row level security;

grant select, insert, delete on public.chat_stickers to anon, authenticated;


-- ===========================================================================
-- BAGIAN D — PEMERIKSAAN MANDIRI
--   Baca HANYA tabel terakhir. Baris 1-6 harus LULUS.
--   Baris 7-8 boleh INFO.
-- ===========================================================================

drop table if exists _cek_fitur;

create temp table _cek_fitur (
  no          int,
  pemeriksaan text,
  hasil       text,   -- LULUS / GAGAL / INFO
  catatan     text
);

-- 1. Tabelnya ada.
insert into _cek_fitur
select 1, 'Tabel chat_stickers ada',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 1 tabel'
from information_schema.tables
where table_schema = 'public' and table_name = 'chat_stickers';

-- 2. Seluruh kolom ada.
--    `create table if not exists` melewati tabel yang sudah ada tanpa berkata
--    apa-apa, jadi tabel dari versi berkas yang lebih tua bisa kekurangan
--    kolom tanpa satu pun galat muncul sampai aplikasi dipakai.
insert into _cek_fitur
select 2, 'Seluruh 6 kolom chat_stickers ada',
  case when count(*) = 6 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 6 kolom'
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_stickers'
  and column_name in ('id', 'nama', 'image_url', 'uploaded_by', 'uploaded_by_name', 'created_at');

-- 3. image_url wajib terisi, dan boleh kosong justru berarti stiker rusak:
--    gelembungnya akan memuat gambar yang tidak pernah bisa dimuat.
insert into _cek_fitur
select 3, 'chat_stickers.image_url NOT NULL',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 1 kolom (harus NOT NULL)'
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_stickers'
  and column_name = 'image_url' and is_nullable = 'NO';

-- 4. Indeks urutan grid ada.
insert into _cek_fitur
select 4, 'Indeks idx_chat_stickers_created ada',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 1 indeks'
from pg_indexes
where schemaname = 'public' and tablename = 'chat_stickers'
  and indexname = 'idx_chat_stickers_created';

-- 5. Klien masih boleh MENULIS pada tingkat TABEL.
--
--    Pemeriksaan ini penting, bukan formalitas: grant tingkat KOLOM akan
--    membuat `insert` dari aplikasi ditolak sementara `select` tetap jalan —
--    sehingga gejalanya menyesatkan, yaitu "stiker tidak mau ditambahkan"
--    tanpa sebab yang jelas. Pemeriksaan yang sama ada di chat_polls.sql dan
--    chat_reply.sql karena alasan yang sama persis.
insert into _cek_fitur
select 5, 'Grant SELECT, INSERT & DELETE tingkat tabel untuk anon/authenticated',
  -- AWAS: di information_schema.table_privileges kolomnya bernama
  -- `table_name`. Di pg_indexes (pemeriksaan 4) namanya `tablename`. Keduanya
  -- berbeda, dan salah menyalin hanya menghasilkan galat 42703
  -- "column does not exist" yang mematikan seluruh berkas ini.
  case when count(distinct privilege_type) = 3 then 'LULUS' else 'GAGAL' end,
  count(distinct privilege_type) || ' dari 3 hak (SELECT, INSERT, DELETE)'
from information_schema.table_privileges
where table_schema = 'public'
  and table_name = 'chat_stickers'
  and grantee in ('anon', 'authenticated', 'PUBLIC')
  and privilege_type in ('SELECT', 'INSERT', 'DELETE');

-- 6. Satu gambar satu baris ditegakkan database.
--    Ini yang menahan baris kembar saat dua admin mengunggah bersamaan —
--    pemeriksaan di aplikasi saja tidak cukup untuk keadaan itu.
insert into _cek_fitur
select 6, 'Indeks unik chat_stickers_image_url_key ada',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 1 indeks unik'
from pg_indexes
where schemaname = 'public' and tablename = 'chat_stickers'
  and indexname = 'chat_stickers_image_url_key';

-- 7-8. Daftar untuk ditinjau — INFO.
insert into _cek_fitur
select 7, 'Daftar hak tabel stiker', 'INFO',
  coalesce(string_agg(distinct grantee || ':' || privilege_type, ', '
                      order by grantee || ':' || privilege_type), 'tidak ada')
from information_schema.table_privileges
where table_schema = 'public'
  and table_name = 'chat_stickers';

insert into _cek_fitur
select 8, 'Stiker yang sudah ada', 'INFO',
  coalesce((select count(*)::text || ' stiker' from public.chat_stickers), '0 stiker');

-- HASIL AKHIR: inilah satu-satunya tabel yang perlu Anda baca.
select no, pemeriksaan, hasil, catatan
from _cek_fitur
order by no;

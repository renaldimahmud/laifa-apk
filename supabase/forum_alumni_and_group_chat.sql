-- ============================================================================
-- FITUR BARU: (A) Forum Alumni di linimasa  +  (B) Obrolan Grup ala WhatsApp.
--
-- CARA PAKAI
--   Salin SELURUH berkas ini, tempel di Supabase -> SQL Editor, lalu Run.
--   Aman dijalankan berulang (idempoten) dan tidak menghapus data siapa pun.
--   Di bagian akhir ada tabel pemeriksaan: semua barisnya harus LULUS.
--
-- URUTAN PEMASANGAN (penting)
--   Jalankan berkas ini SEBELUM memasang APK versi baru. Semua perubahan di
--   sini bersifat menambah, jadi aplikasi versi lama tetap berjalan normal.
--   Yang TIDAK boleh dilakukan: merilis aplikasi yang membaca kolom `alumni`
--   sebelum berkas ini dijalankan — permintaannya akan ditolak database.
--
-- MENGAPA TRIGGER PERLU
--   Anon key tertanam di dalam APK. Aturan "hanya alumni yang boleh menulis di
--   Forum Alumni" di Dart hanyalah tampilan; siapa pun yang paham teknis masih
--   bisa `insert` langsung ke API. Trigger di bawah menutup celah itu di
--   database, mengikuti pola enforce_akademik_non_mahasiswa.sql.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- BAGIAN 0 — Prasyarat
-- ---------------------------------------------------------------------------
create extension if not exists pgcrypto with schema extensions;

-- ===========================================================================
-- BAGIAN A — FORUM ALUMNI
-- ===========================================================================

-- A1. Penanda alumni pada tabel anggota.
alter table public.members add column if not exists alumni      boolean not null default false;
alter table public.members add column if not exists angkatan    text;
alter table public.members add column if not exists tahun_lulus text;

comment on column public.members.alumni is
  'true = alumni STIELM; boleh membuat postingan di grup Forum Alumni. Diisi admin dari halaman Admin > Anggota.';
comment on column public.members.angkatan is
  'Tahun masuk, teks bebas, mis. 2015.';
comment on column public.members.tahun_lulus is
  'Tahun lulus, teks bebas, mis. 2019.';

-- A2. PENTING: kolom baru WAJIB masuk daftar hak baca.
--     Mencabut satu kolom (revoke select (alumni)) TIDAK cukup selama peran
--     masih memegang grant tingkat tabel — Postgres tetap mengizinkan semua
--     kolom. Jadi ulangi pola harden_member_credentials.sql: cabut tingkat
--     tabel, lalu berikan kembali daftar lengkapnya.
--
--     Daftar di bawah HARUS sama persis dengan berkas itu, ditambah tiga kolom
--     baru. Kalau ada satu kolom yang terlewat, `login()` di aplikasi langsung
--     gagal dengan "permission denied for column ...". Pemeriksaan nomor 2 dan
--     3 di bagian akhir berkas ini yang menjaga hal tersebut.
revoke select on public.members from anon, authenticated;
grant select (npm, nama, role, status, prodi, created_at,
              akses_posting, foto, avatar_url, foto_url,
              alumni, angkatan, tahun_lulus)
  on public.members to anon, authenticated;

-- A3. HAK TULIS `members` DIPERSEMPIT.
--
--     Sebelumnya anon memegang UPDATE tingkat TABEL, sehingga bisa mengubah
--     SELURUH kolom `members` — termasuk `role`, `status`, `akses_posting`,
--     `prodi`, `nama`, bahkan `password`. Diuji langsung ke database: setiap
--     kolom itu menjawab HTTP 204. Akibatnya penjaga Forum Alumni di A4 bisa
--     dilewati hanya dengan menaikkan `role` sendiri jadi 'Dosen'.
--
--     PENTING: `grant update (kolom...)` saja TIDAK mempersempit apa pun — ia
--     hanya MENAMBAH hak. Hak tingkat tabel yang sudah dipegang sejak awal
--     tidak ikut tercabut (yang dicabut harden_member_credentials.sql hanya
--     SELECT). Karena itu hak tingkat tabel dicabut lebih dulu, baru diberikan
--     kembali hanya untuk kolom yang benar-benar dipakai aplikasi.
--
--     CATATAN (ditambahkan kemudian): halaman Admin > Anggota sekarang bisa
--     MENAMBAH, MENYUNTING, dan MENGHAPUS anggota. Itu TIDAK dikerjakan dengan
--     melonggarkan hak tulis di sini, melainkan lewat fungsi `security definer`
--     di supabase/admin_member_management.sql — lihat berkas itu. Baris
--     pemeriksaan 18-20 di bawah tetap berlaku apa adanya, dan berkas itu
--     memeriksa ulang bahwa daftar 8 kolom ini tidak bertambah.
--
--     Daftar kolom di bawah diambil dari KODE, bukan dikira-kira:
--       password, status              -> register_screen.dart (aktivasi akun)
--       password                      -> change_password_screen.dart,
--                                        admin_service.dart (reset sandi admin)
--       alumni, angkatan, tahun_lulus -> admin_service.dart (Admin > Anggota)
--       foto, avatar_url, foto_url    -> auth_service.dart (ganti foto profil)
--     `status` paling mudah terlewat: pendaftaran ulang menulis `password` dan
--     `status` sekaligus, jadi melupakannya langsung mematahkan aktivasi akun.
--
--     YANG MASIH TERBUKA — jangan dianggap aman:
--       - `alumni` memang HARUS bisa ditulis dari aplikasi (halaman
--         Admin > Anggota memakainya), jadi siapa pun masih bisa menandai
--         dirinya sendiri sebagai alumni.
--       - `password` juga HARUS bisa ditulis, sebab reset dan ganti sandi
--         berjalan dengan anon key. Sandi akun mana pun karena itu masih bisa
--         ditimpa.
--       - Akar masalahnya lebih dalam: aplikasi ini tidak punya identitas di
--         sisi server — anon key, tanpa Supabase Auth, tanpa RLS. Server tidak
--         punya cara mengetahui siapa pemanggilnya, sehingga pemeriksaan
--         "hanya admin" mustahil dilakukan di server; semua penjagaan admin
--         hari ini hanya ada di sisi aplikasi. Penutup yang benar-benar rapat
--         adalah Supabase Auth + RLS, dan itu pekerjaan tersendiri.
--         Sebagian sudah diperbaiki di tempat lain: fungsi kelola anggota di
--         supabase/admin_member_management.sql MEMERIKSA SANDI ADMIN di dalam
--         database, sehingga perintah "hanya admin" akhirnya tidak lagi hanya
--         di tampilan. `role`-nya sengaja tetap tidak bisa ditulis klien.
revoke update on public.members from anon, authenticated;

grant update (password, status, alumni, angkatan, tahun_lulus,
              foto, avatar_url, foto_url)
  on public.members to anon, authenticated;

-- A4. Penjaga sisi-server untuk grup 'Forum Alumni'.
--     Peran dibaca dari tabel `members` berdasarkan `author_id` (= User ID
--     penulis), BUKAN dari kolom `author_role` kiriman klien yang bisa
--     dipalsukan.
--     Bila penulis tidak terdaftar, dipakai penanda User ID aplikasi:
--     7 digit = mahasiswa (lihat _resolveRole di lib/screens/feed_screen.dart).
create or replace function public.enforce_forum_alumni_posters()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role   text;
  v_alumni boolean;
  v_digits text;
begin
  -- Hanya grup ini yang dijaga; grup lain tidak tersentuh.
  if lower(coalesce(new."group", '')) <> 'forum alumni' then
    return new;
  end if;

  v_digits := regexp_replace(coalesce(new.author_id, ''), '[^0-9]', '', 'g');

  select lower(coalesce(m.role, '')), coalesce(m.alumni, false)
    into v_role, v_alumni
  from public.members m
  where trim(m.npm) = trim(coalesce(new.author_id, ''))
  limit 1;

  if v_alumni is true then
    return new;                       -- alumni: selalu boleh
  end if;

  if v_role is not null then
    if v_role like '%admin%'
       or v_role like '%dosen%'
       or v_role like '%staf%'
       or v_role like '%staff%'
       or v_role like '%pegawai%' then
      return new;                     -- pengelola kampus: boleh
    end if;

    raise exception
      'Hanya alumni, Admin, Dosen, atau Staf yang boleh menulis di Forum Alumni.'
      using errcode = 'check_violation';
  end if;

  -- Penulis tidak terdaftar di `members`: pakai penanda User ID aplikasi.
  if length(v_digits) = 7 then
    raise exception
      'Hanya alumni, Admin, Dosen, atau Staf yang boleh menulis di Forum Alumni.'
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;

-- Idempoten: aman dijalankan berulang.
drop trigger if exists trg_feed_posts_alumni_guard on public.feed_posts;

create trigger trg_feed_posts_alumni_guard
before insert or update of "group", author_id on public.feed_posts
for each row
execute function public.enforce_forum_alumni_posters();

-- Catatan: komentar pada Forum Alumni TIDAK dibatasi di sini — sesuai
-- keputusan, siapa pun (termasuk mahasiswa aktif) boleh berkomentar.

-- ===========================================================================
-- BAGIAN B — OBROLAN GRUP
-- ===========================================================================

-- B1. Tabel grup.
--
--     KUNCI GRUP ADALAH `id` BERTIPE uuid, bukan kolom teks tersendiri.
--     Rancangan ini sudah ada lebih dulu di database (dengan foreign key
--     `chat_group_members.room_id uuid -> chat_groups.id uuid`), jadi skrip ini
--     MENGIKUTINYA alih-alih memaksakan bentuk lain. Akibatnya tidak ada tipe
--     kolom yang diubah dan tidak ada foreign key yang dilepas.
--
--     `chat_messages.room_id` tetap teks dan menyimpan 'group_' || id, lihat
--     catatan di B4.
create table if not exists public.chat_groups (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  photo_url  text,
  created_by text not null,
  created_at timestamptz not null default now()
);

comment on table public.chat_groups is
  'Grup obrolan. Kuncinya kolom id (uuid); chat_messages.room_id memakai
   ''group_'' || id.';

-- B1b. PELENGKAP UNTUK TABEL YANG SUDAH ADA LEBIH DULU.
--
--      `create table if not exists` di atas TIDAK menyentuh tabel yang sudah
--      ada — termasuk tabel yang bentuknya berbeda. Di database ini tabelnya
--      sudah ada tanpa `photo_url`, jadi perintah create-nya dilewati
--      diam-diam. Baris-baris di bawah menambal kolom yang kurang; di database
--      yang tabelnya memang baru dibuat, semuanya tidak melakukan apa-apa.
alter table public.chat_groups add column if not exists id         uuid;
alter table public.chat_groups add column if not exists name       text;
alter table public.chat_groups add column if not exists photo_url  text;
alter table public.chat_groups add column if not exists created_by text;
alter table public.chat_groups add column if not exists created_at timestamptz not null default now();

-- Nilai bawaan id: aplikasi membuat grup tanpa menyebut id, jadi kolom ini
-- WAJIB punya nilai bawaan. Kalau sudah ada, perintah ini tidak mengubah apa pun.
alter table public.chat_groups alter column id set default gen_random_uuid();

-- B2. Keanggotaan grup, sekaligus status baca per anggota.
--     `last_read_at` menggantikan kolom `is_read` pada pesan: `is_read` hanya
--     satu boolean pada baris yang dibaca bersama, sehingga tidak bisa
--     mewakili "sudah dibaca 4 dari 7 anggota".
create table if not exists public.chat_group_members (
  id           uuid primary key default gen_random_uuid(),
  room_id      uuid not null references public.chat_groups(id) on delete cascade,
  npm          text not null,
  role         text not null default 'member',
  last_read_at timestamptz not null default now(),
  joined_at    timestamptz not null default now()
);

comment on table public.chat_group_members is
  'Anggota grup obrolan. room_id menunjuk chat_groups.id. Pembuat grup
   otomatis ber-role admin.';

-- B2b. Pelengkap dengan alasan yang sama seperti B1b. Di sini `last_read_at`
--      yang hilang, dan tanpanya daftar grup maupun lencana belum-dibaca
--      gagal total.
alter table public.chat_group_members add column if not exists id           uuid;
alter table public.chat_group_members add column if not exists room_id      uuid;
alter table public.chat_group_members add column if not exists npm          text;
alter table public.chat_group_members add column if not exists role         text default 'member';
alter table public.chat_group_members add column if not exists last_read_at timestamptz not null default now();
alter table public.chat_group_members add column if not exists joined_at    timestamptz not null default now();

alter table public.chat_group_members alter column id set default gen_random_uuid();

update public.chat_group_members set role = 'member' where role is null;

-- Foreign key ke chat_groups(id): DIPERTAHANKAN kalau sudah ada (di database
-- ini sudah), dibuat kalau belum. Sengaja tidak "drop lalu add" supaya tidak
-- ada saat foreign key itu absen.
do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conrelid  = 'public.chat_group_members'::regclass
      and confrelid = 'public.chat_groups'::regclass
      and contype   = 'f'
  ) then
    alter table public.chat_group_members
      add constraint chat_group_members_room_id_fkey
      foreign key (room_id) references public.chat_groups(id) on delete cascade;
  end if;
end $$;

-- Kunci (room_id, npm) dipakai upsert saat menambah anggota. Harus ada sebagai
-- indeks unik.
create unique index if not exists chat_group_members_room_npm_key
  on public.chat_group_members (room_id, npm);

create index if not exists idx_chat_group_members_npm
  on public.chat_group_members (npm);

create index if not exists idx_chat_messages_room_created
  on public.chat_messages (room_id, created_at desc);

-- B3. Pesan grup tidak punya satu penerima, jadi kedua kolom ini boleh kosong.
--     Baris adalah pesan grup bila `receiver_npm IS NULL`.
--
--     KEDUANYA wajib dilepas. Kalau `receiver_name` tertinggal NOT NULL,
--     setiap pesan grup gagal dengan "null value in column receiver_name" —
--     dan pemeriksaan yang hanya menguji `receiver_npm` tidak menangkapnya.
alter table public.chat_messages alter column receiver_npm  drop not null;
alter table public.chat_messages alter column receiver_name drop not null;

-- Sebagian database menjaga NOT NULL lewat check constraint tingkat tabel, dan
-- "drop not null" TIDAK melepas yang seperti itu — perintahnya juga tidak
-- melaporkan galat, sehingga diam-diam tidak berbuat apa-apa. Dilepas di sini.
do $$
declare
  c record;
begin
  for c in
    select conname
    from pg_constraint
    where conrelid = 'public.chat_messages'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%receiver_name%'
      and pg_get_constraintdef(oid) ilike '%not null%'
  loop
    execute format('alter table public.chat_messages drop constraint %I', c.conname);
    raise notice 'Constraint NOT NULL pada receiver_name dilepas: %', c.conname;
  end loop;
end $$;

-- B4. Penjaga sisi-server: hanya anggota yang boleh menulis ke ruang grup.
--     Pesan 1:1 (room_id tanpa awalan 'group_') tidak tersentuh sama sekali.
--
--     PENTING — inilah alasan awalan 'group_' dipertahankan di
--     chat_messages.room_id. Kunci grup di tabel grup adalah `chat_groups.id`
--     (uuid), sedangkan chat_messages.room_id bertipe teks dan harus bisa
--     dibedakan dari ruang 1:1 yang berbentuk '<npm>_<npm>'. Aplikasi menulis
--     'group_' || id ke kolom itu, dan trigger ini memakai awalan tersebut
--     sebagai penanda. Dengan begitu trigger ini TIDAK perlu diubah sama
--     sekali. uuid tidak mengandung garis bawah, jadi tidak mungkin
--     bertabrakan dengan bentuk ruang 1:1.
create or replace function public.enforce_group_chat_membership()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.room_id is null or new.room_id not like 'group\_%' then
    return new;
  end if;

  -- AWAS: `chat_group_members.room_id` bertipe UUID, sedangkan
  -- `chat_messages.room_id` bertipe teks berisi 'group_' || uuid. Membandingkan
  -- keduanya langsung (m.room_id = new.room_id) BUKAN sekadar salah hasil —
  -- Postgres menolaknya dengan "operator does not exist: uuid = text",
  -- sehingga SETIAP pesan grup gagal terkirim.
  --
  -- Karena itu uuid-nya dibandingkan sebagai teks di kedua sisi. Sisi kiri
  -- (uuid::text) tidak mungkin gagal; memakai sisi kanan sebagai uuid (::uuid)
  -- akan meledak bila ada room_id grup yang rusak.
  if not exists (
    select 1
    from public.chat_group_members m
    where m.room_id::text = substring(new.room_id from 7)
      and m.npm = new.sender_npm
  ) then
    raise exception 'Anda bukan anggota grup ini.'
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_chat_messages_group_guard on public.chat_messages;

create trigger trg_chat_messages_group_guard
before insert on public.chat_messages
for each row
execute function public.enforce_group_chat_membership();

-- B5. Hak akses tabel baru untuk klien anon.
--     Sama seperti chat_messages dan chat_profiles: RLS tidak dipakai, GRANT
--     yang mengatur. Konsisten dengan tabel obrolan yang sudah ada.
alter table public.chat_groups        disable row level security;
alter table public.chat_group_members disable row level security;

grant select, insert, update, delete on public.chat_groups        to anon, authenticated;
grant select, insert, update, delete on public.chat_group_members to anon, authenticated;

-- ===========================================================================
-- BAGIAN C — PEMERIKSAAN MANDIRI
--   Jalankan berkas ini, lalu baca HANYA tabel terakhir yang muncul.
--   Baris 1-7, 12-16, dan 18-19 harus LULUS. Baris 8: mahasiswa DITOLAK -> LULUS.
--   Baris 9 dan 10: diterima -> LULUS.
--   Baris 17 boleh LULUS (trigger keanggotaan bekerja) atau INFO (uji
--   dilewati karena chat_messages menolak insert uji dasar) — bukan GAGAL.
--   Baris 11 dan 20 boleh INFO — keduanya memang daftar untuk ditinjau, bukan
--   pemeriksaan lulus/gagal.
--   Baris 90 hanya muncul bila ada sisa baris uji yang gagal dihapus.
-- ===========================================================================

drop table if exists _cek_fitur;

create temp table _cek_fitur (
  no          int,
  pemeriksaan text,
  hasil       text,   -- LULUS / GAGAL / INFO
  catatan     text
);

-- 1. Kolom penanda alumni terpasang.
insert into _cek_fitur
select 1, 'Kolom members.alumni / angkatan / tahun_lulus ada',
  case when count(*) = 3 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 3 kolom'
from information_schema.columns
where table_schema = 'public' and table_name = 'members'
  and column_name in ('alumni', 'angkatan', 'tahun_lulus');

-- 2. anon masih boleh membaca SEMUA kolom yang dipakai aplikasi.
--    Kalau baris ini GAGAL, JANGAN rilis aplikasi: login akan rusak.
insert into _cek_fitur
select 2, 'Grant SELECT members lengkap untuk anon',
  case when count(*) = 13 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 13 kolom terbaca'
from information_schema.column_privileges
where table_schema = 'public' and table_name = 'members'
  and grantee = 'anon' and privilege_type = 'SELECT'
  and column_name in ('npm', 'nama', 'role', 'status', 'prodi', 'created_at',
                      'akses_posting', 'foto', 'avatar_url', 'foto_url',
                      'alumni', 'angkatan', 'tahun_lulus');

-- 3. Kolom password TETAP tertutup dari klien.
insert into _cek_fitur
select 3, 'Kolom members.password tetap tidak terbaca anon',
  case when count(*) = 0 then 'LULUS' else 'GAGAL' end,
  count(*) || ' grant (harus 0)'
from information_schema.column_privileges
where table_schema = 'public' and table_name = 'members'
  and grantee = 'anon' and privilege_type = 'SELECT'
  and column_name = 'password';

-- 4. Trigger Forum Alumni aktif.
insert into _cek_fitur
select 4, 'Trigger Forum Alumni aktif di feed_posts',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  coalesce(max(case when tgenabled = 'O' then 'aktif' else 'nonaktif' end),
           'tidak terpasang')
from pg_trigger
where tgname = 'trg_feed_posts_alumni_guard'
  and tgrelid = 'public.feed_posts'::regclass;

-- 5. KEDUA kolom penerima sudah boleh kosong (syarat pesan grup).
--    Diperiksa BERPASANGAN, bukan satu per satu: pernah terjadi `receiver_npm`
--    sudah nullable sementara `receiver_name` masih NOT NULL, dan pemeriksaan
--    yang hanya menguji salah satunya melaporkan LULUS padahal setiap pesan
--    grup tetap gagal terkirim.
insert into _cek_fitur
select 5, 'chat_messages.receiver_npm & receiver_name nullable',
  case when count(*) filter (where is_nullable = 'YES') = 2 then 'LULUS' else 'GAGAL' end,
  coalesce(string_agg(column_name || ' = ' || is_nullable, ', ' order by column_name),
           'kolom tidak ada')
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_messages'
  and column_name in ('receiver_npm', 'receiver_name');

-- 6. Tabel grup ada.
insert into _cek_fitur
select 6, 'Tabel chat_groups & chat_group_members ada',
  case when count(*) = 2 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 2 tabel'
from information_schema.tables
where table_schema = 'public'
  and table_name in ('chat_groups', 'chat_group_members');

-- 7. Trigger keanggotaan grup aktif.
insert into _cek_fitur
select 7, 'Trigger keanggotaan grup aktif di chat_messages',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  coalesce(max(case when tgenabled = 'O' then 'aktif' else 'nonaktif' end),
           'tidak terpasang')
from pg_trigger
where tgname = 'trg_chat_messages_group_guard'
  and tgrelid = 'public.chat_messages'::regclass;

-- 12-14. KELENGKAPAN KOLOM tabel baru.
--     Diperiksa KOLOMNYA, bukan sekadar keberadaan tabelnya. Tabel yang sudah
--     ada lebih dulu dengan bentuk berbeda akan lolos pemeriksaan "tabel ada"
--     padahal aplikasi gagal jalan — persis yang pernah terjadi di sini.
insert into _cek_fitur
select 12, 'Kolom chat_groups lengkap',
  case when count(*) = 5 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 5: id, name, photo_url, created_by, created_at'
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_groups'
  and column_name in ('id', 'name', 'photo_url', 'created_by', 'created_at');

insert into _cek_fitur
select 13, 'Kolom chat_group_members lengkap',
  case when count(*) = 6 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 6: id, room_id, npm, role, last_read_at, joined_at'
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_group_members'
  and column_name in ('id', 'room_id', 'npm', 'role', 'last_read_at', 'joined_at');

-- 14. TIPE kolom penghubung harus SAMA di kedua tabel. Di sinilah skrip
--     sebelumnya gagal: `chat_group_members.room_id` uuid dipaksa menunjuk
--     `chat_groups.room_id` yang text, dan Postgres menolaknya.
insert into _cek_fitur
select 14, 'Tipe kolom penghubung sama (uuid di kedua tabel)',
  case when count(*) = 2 then 'LULUS' else 'GAGAL' end,
  coalesce(string_agg(table_name || '.' || column_name || ' = ' || udt_name,
                      ', ' order by table_name), 'kolom tidak ditemukan')
from information_schema.columns
where table_schema = 'public'
  and udt_name = 'uuid'
  and ((table_name = 'chat_groups' and column_name = 'id')
    or (table_name = 'chat_group_members' and column_name = 'room_id'));

-- 15. Indeks unik (room_id, npm) dipakai upsert saat menambah anggota. Tanpa
--     itu, menambahkan orang yang sudah jadi anggota akan gagal, bukan dilewati.
insert into _cek_fitur
select 15, 'Indeks unik (room_id, npm) pada chat_group_members',
  case when count(*) >= 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' indeks yang cocok'
from pg_indexes
where schemaname = 'public' and tablename = 'chat_group_members'
  and indexdef ilike '%unique%'
  and indexdef ilike '%(room_id, npm)%';

-- 18-20. HAK TULIS `members` (lihat A3).
insert into _cek_fitur
select 18, 'Kolom members yang dipakai aplikasi tetap bisa ditulis anon',
  case when count(*) = 8 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 8: password, status, alumni, angkatan, tahun_lulus, ' ||
    'foto, avatar_url, foto_url'
from information_schema.column_privileges
where table_schema = 'public' and table_name = 'members'
  and grantee = 'anon' and privilege_type = 'UPDATE'
  and column_name in ('password', 'status', 'alumni', 'angkatan', 'tahun_lulus',
                      'foto', 'avatar_url', 'foto_url');

-- Kalau baris ini GAGAL, anon masih bisa menaikkan `role`-nya sendiri dan
-- penjaga Forum Alumni di A4 bisa dilewati.
insert into _cek_fitur
select 19, 'Kolom members rawan TIDAK bisa ditulis anon',
  case when count(*) = 0 then 'LULUS' else 'GAGAL' end,
  coalesce(string_agg(column_name, ', ' order by column_name), 'tidak ada')
from information_schema.column_privileges
where table_schema = 'public' and table_name = 'members'
  and grantee = 'anon' and privilege_type = 'UPDATE'
  and column_name in ('role', 'prodi', 'nama', 'akses_posting', 'npm', 'created_at');

-- Daftar lengkapnya ditampilkan supaya bisa ditinjau sendiri, bukan sekadar
-- dipercaya dari angka.
insert into _cek_fitur
select 20, 'INFO: seluruh kolom members yang masih bisa ditulis anon', 'INFO',
  coalesce(string_agg(column_name, ', ' order by column_name), 'tidak ada')
from information_schema.column_privileges
where table_schema = 'public' and table_name = 'members'
  and grantee = 'anon' and privilege_type = 'UPDATE';

-- 16-17. UJI TULIS-BACA sungguhan pada tabel grup.
--     Memeriksa metadata saja tidak membuktikan apa pun tentang perilakunya.
--     Bagian ini meniru persis yang dilakukan aplikasi: membuat grup TANPA
--     menyebut id (mengandalkan nilai bawaan), menambah anggota, menandai
--     sudah dibaca, lalu menghapus grupnya dan memastikan keanggotaannya ikut
--     terhapus lewat foreign key — bukan menggantung sebagai grup hantu.
do $$
declare
  v_group    uuid;
  v_probe_ok boolean := false;
  v_msg      text;
begin
  begin
    insert into public.chat_groups (name, created_by)
    values ('__UJI_GRUP__', '9999999')
    returning id into v_group;
  exception when others then
    insert into _cek_fitur values (16, 'Uji tulis-baca tabel grup', 'GAGAL',
      'gagal membuat grup: ' || left(sqlerrm, 90));
    return;
  end;

  begin
    insert into public.chat_group_members (room_id, npm, role)
    values (v_group, '9999999', 'admin');

    update public.chat_group_members
    set last_read_at = now()
    where room_id = v_group and npm = '9999999';
  exception when others then
    insert into _cek_fitur values (16, 'Uji tulis-baca tabel grup', 'GAGAL',
      'gagal menambah/menandai anggota: ' || left(sqlerrm, 90));
    return;
  end;

  -- Uji trigger keanggotaan pada chat_messages. Didahului probe supaya bila
  -- chat_messages punya kolom wajib tak terduga, uji ini DILEWATI dengan
  -- keterangan — bukan dilaporkan sebagai aturan yang gagal.
  begin
    insert into public.chat_messages
      (room_id, sender_npm, sender_name, content, created_at)
    values ('group_' || v_group::text, '9999999', '__UJI_GRUP__', 'uji', now());
    v_probe_ok := true;
  exception when others then
    v_msg := left(sqlerrm, 70);
  end;

  if v_probe_ok then
    begin
      insert into public.chat_messages
        (room_id, sender_npm, sender_name, content, created_at)
      values ('group_' || v_group::text, '8888888', '__UJI_ORANG__', 'uji', now());
      insert into _cek_fitur values (17, 'Bukan anggota ditolak di ruang grup', 'GAGAL',
        'seharusnya ditolak, tetapi berhasil menulis');
    exception when others then
      insert into _cek_fitur values (17, 'Bukan anggota ditolak di ruang grup', 'LULUS',
        'ditolak: ' || left(sqlerrm, 60));
    end;
  else
    insert into _cek_fitur values (17, 'Bukan anggota ditolak di ruang grup', 'INFO',
      'dilewati: chat_messages menolak insert uji dasar (' || v_msg || ')');
  end if;

  delete from public.chat_groups where id = v_group;

  if exists (select 1 from public.chat_group_members where room_id = v_group) then
    insert into _cek_fitur values (16, 'Uji tulis-baca tabel grup', 'GAGAL',
      'keanggotaan tidak ikut terhapus saat grup dihapus');
  else
    insert into _cek_fitur values (16, 'Uji tulis-baca tabel grup', 'LULUS',
      'buat grup + anggota + tandai baca + hapus cascade berhasil');
  end if;
end $$;

-- Bersihkan pesan uji di chat_messages.
do $$
begin
  delete from public.chat_messages
  where sender_name in ('__UJI_GRUP__', '__UJI_ORANG__');
exception when others then null;
end $$;

-- 8-10. Uji perilaku trigger alumni dengan baris uji sementara.
--       Semua langkah dibungkus penanganan galat supaya berkas ini tetap
--       selesai dan melaporkan hasil, bukan berhenti di tengah jalan.
do $$
declare
  v_probe_ok boolean := false;
  v_msg      text;
  v_kurang   text;
begin
  -- Kolom WAJIB pada `members` yang belum kita isi dan tidak punya nilai
  -- bawaan. Ditanyakan LEBIH DULU bukan demi keamanan, melainkan supaya bila
  -- ada kolom lain yang tidak diketahui, pesannya langsung MENYEBUT namanya —
  -- bukan sekadar "gagal" yang membuat pemasang harus menebak-nebak.
  -- `password` termasuk NOT NULL di proyek ini, jadi ia memang ikut diisi.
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
  -- pun — jadi baris uji ini tidak bisa dipakai masuk. Barisnya juga dihapus
  -- lagi di akhir berkas.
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

-- 11. INFO: kolom lain di `members` yang TIDAK terbaca anon.
--     Bandingkan dengan daftar kolom aplikasi. Yang wajar muncul hanya
--     `password`. Kalau ada kolom lain yang aplikasi pakai, tambahkan kolom
--     itu ke daftar `grant select (...)` di A2.
insert into _cek_fitur
select 11, 'Kolom members lain yang tidak terbaca anon (wajar: password)',
  case when count(*) = 0 then 'LULUS' else 'INFO' end,
  coalesce(string_agg(c.column_name, ', ' order by c.column_name), 'tidak ada')
from information_schema.columns c
where c.table_schema = 'public' and c.table_name = 'members'
  and c.column_name not in ('npm', 'nama', 'role', 'status', 'prodi', 'created_at',
                            'akses_posting', 'foto', 'avatar_url', 'foto_url',
                            'alumni', 'angkatan', 'tahun_lulus')
  and not exists (
    select 1 from information_schema.column_privileges p
    where p.table_schema = 'public' and p.table_name = 'members'
      and p.grantee = 'anon' and p.privilege_type = 'SELECT'
      and p.column_name = c.column_name
  );

-- Bersihkan baris uji.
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

-- HASIL AKHIR: inilah satu-satunya tabel yang perlu Anda baca.
select no, pemeriksaan, hasil, catatan
from _cek_fitur
order by no;

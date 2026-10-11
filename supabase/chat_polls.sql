-- ===========================================================================
-- ALAT SURVEI DI OBROLAN GRUP
--
-- Jalankan SEKALI di Supabase -> SQL Editor, LEBIH DULU daripada merilis
-- aplikasi yang memuat fitur ini. Aman dijalankan berulang kali.
--
-- Sifat berkas ini: HANYA MENAMBAH. Tidak ada pesan lama yang tersentuh, dan
-- aplikasi versi lama tetap bekerja tanpa perubahan sedikit pun.
--
-- Cara membaca hasilnya: jalankan seluruh berkas, lalu baca HANYA tabel
-- terakhir yang muncul. Semua baris 1-8 harus LULUS sebelum aplikasi dipakai.
-- Baris 9-10 boleh INFO: keduanya daftar untuk ditinjau, bukan uji lulus/gagal.
-- ===========================================================================


-- ===========================================================================
-- BAGIAN A — TABEL
-- ===========================================================================

-- A1. Survei.
--
-- `group_id` sengaja menunjuk uuid `chat_groups.id`, BUKAN kunci ruang teks
-- 'group_<uuid>' milik chat_messages. Alasannya bukan selera:
--
--   * `chat_group_members.room_id` juga uuid, jadi penjaga "hanya admin yang
--     boleh membuat survei" cukup membandingkan uuid dengan uuid. Kalau kolom
--     ini teks, penjaganya harus mengurai awalan 'group_' dan membandingkan
--     uuid dengan teks — persis jebakan yang sudah tercatat di
--     forum_alumni_and_group_chat.sql ("operator does not exist: uuid = text").
--   * Hanya `chat_messages.room_id` yang perlu berbentuk teks, karena kolom itu
--     dipakai bersama ruang 1:1. Tabel baru tidak mewarisi alasan itu, jadi ia
--     mendapat foreign key sungguhan beserta cascade-nya.
create table if not exists public.chat_polls (
  id              uuid primary key default gen_random_uuid(),
  group_id        uuid not null references public.chat_groups(id) on delete cascade,
  message_id      text,
  question        text not null,
  options         jsonb not null default '[]'::jsonb,
  allow_text      boolean not null default false,
  created_by      text not null,
  created_by_name text not null,
  created_at      timestamptz not null default now(),
  closed_at       timestamptz,
  pinned          boolean not null default false
);

comment on table public.chat_polls is
  'Survei di obrolan grup. Setiap survei juga punya satu baris di chat_messages '
  '(attachment_type = ''poll'', poll_id menunjuk ke sini) supaya muncul di '
  'riwayat obrolan, daftar obrolan, pencarian, dan notifikasi.';

comment on column public.chat_polls.message_id is
  'Id baris chat_messages yang menampilkan survei ini. Diisi SESUDAH pesannya '
  'dibuat, jadi nilainya bisa sempat null sebentar. Survei yang message_id-nya '
  'masih null tidak pernah ditampilkan aplikasi.';

comment on column public.chat_polls.options is
  'Daftar opsi sebagai array JSON berisi teks. Array kosong berarti survei ini '
  'hanya menerima jawaban teks (allow_text wajib true).';

comment on column public.chat_polls.closed_at is
  'Diisi bila survei ditutup. Survei tertutup tetap memperlihatkan rekapan, '
  'tetapi trigger di bawah menolak suara baru.';

comment on column public.chat_polls.pinned is
  'Disematkan berarti pertanyaannya bertahan di bilah atas ruang obrolan. '
  'Indeks unik parsial di bawah menjamin satu grup hanya punya satu.';

-- A2. Suara.
--
-- Satu orang satu baris: mengganti pilihan berarti MENIMPA barisnya, bukan
-- menambah suara baru. Dijaga indeks unik (poll_id, voter_npm) di bawah, jadi
-- aturannya dipegang database — bukan hanya oleh niat baik di aplikasi.
create table if not exists public.chat_poll_votes (
  id           uuid primary key default gen_random_uuid(),
  poll_id      uuid not null references public.chat_polls(id) on delete cascade,
  voter_npm    text not null,
  voter_name   text not null,
  option_index int,
  answer_text  text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

comment on table public.chat_poll_votes is
  'Suara pada sebuah survei. option_index null berarti orang itu hanya menulis '
  'jawaban teks; answer_text null berarti hanya memilih opsi. Keduanya boleh '
  'terisi bersamaan.';

-- A3. Kolom penunjuk survei pada pesan.
--
-- Meniru chat_messages.reply_to_id: rujukan lunak sebagai teks, tanpa foreign
-- key, karena baris pesan bisa dihapus sungguhan oleh "hapus beberapa pesan"
-- dan "bersihkan obrolan".
alter table public.chat_messages add column if not exists poll_id text;

comment on column public.chat_messages.poll_id is
  'Diisi HANYA pada pesan survei (attachment_type = ''poll''). Menunjuk '
  'chat_polls.id dan dipakai kartu survei untuk menemukan pertanyaan serta '
  'suaranya. Tanpa foreign key — lihat chat_polls.message_id.';


-- ===========================================================================
-- BAGIAN B — PELENGKAP
--   `create table if not exists` diam-diam melewati tabel yang sudah ada, jadi
--   tiap kolom ditambahkan ulang satu per satu. Tanpa blok ini, tabel yang
--   terlanjur dibuat oleh versi berkas yang lebih tua akan kekurangan kolom
--   tanpa satu pun galat muncul.
-- ===========================================================================

alter table public.chat_polls add column if not exists group_id        uuid;
alter table public.chat_polls add column if not exists message_id      text;
alter table public.chat_polls add column if not exists question        text;
alter table public.chat_polls add column if not exists options         jsonb default '[]'::jsonb;
alter table public.chat_polls add column if not exists allow_text      boolean default false;
alter table public.chat_polls add column if not exists created_by      text;
alter table public.chat_polls add column if not exists created_by_name text;
alter table public.chat_polls add column if not exists created_at      timestamptz default now();
alter table public.chat_polls add column if not exists closed_at       timestamptz;
alter table public.chat_polls add column if not exists pinned          boolean default false;

alter table public.chat_poll_votes add column if not exists poll_id      uuid;
alter table public.chat_poll_votes add column if not exists voter_npm    text;
alter table public.chat_poll_votes add column if not exists voter_name   text;
alter table public.chat_poll_votes add column if not exists option_index int;
alter table public.chat_poll_votes add column if not exists answer_text  text;
alter table public.chat_poll_votes add column if not exists created_at   timestamptz default now();
alter table public.chat_poll_votes add column if not exists updated_at   timestamptz default now();

-- Foreign key dipasang lewat penjaga: `add constraint` tidak punya bentuk
-- "if not exists" sebelum Postgres 9.6, dan berkas ini harus aman dijalankan
-- berulang kali.
do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.chat_polls'::regclass
      and contype = 'f' and confrelid = 'public.chat_groups'::regclass
  ) then
    alter table public.chat_polls
      add constraint chat_polls_group_id_fkey
      foreign key (group_id) references public.chat_groups(id) on delete cascade;
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.chat_poll_votes'::regclass
      and contype = 'f' and confrelid = 'public.chat_polls'::regclass
  ) then
    alter table public.chat_poll_votes
      add constraint chat_poll_votes_poll_id_fkey
      foreign key (poll_id) references public.chat_polls(id) on delete cascade;
  end if;
end $$;

create index if not exists idx_chat_polls_group_created
  on public.chat_polls (group_id, created_at desc);

create index if not exists idx_chat_poll_votes_poll
  on public.chat_poll_votes (poll_id);

-- Satu orang satu suara. Inilah yang membuat "ganti pilihan" berarti menimpa.
create unique index if not exists chat_poll_votes_poll_voter_key
  on public.chat_poll_votes (poll_id, voter_npm);

-- Satu grup satu survei tersemat, sama seperti bilah lokasi yang juga hanya
-- menampung satu. Menyematkan yang baru WAJIB melepas yang lama lebih dulu,
-- sebab indeks ini akan menolak dua baris bertanda pinned pada grup yang sama.
create unique index if not exists chat_polls_satu_tersemat_per_grup
  on public.chat_polls (group_id) where pinned;


-- ===========================================================================
-- BAGIAN C — PENJAGA SISI SERVER
-- ===========================================================================

-- C1. Hanya admin grup yang boleh membuat survei.
--
-- JUJUR SOAL BATASNYA: ini BUKAN pengaman sungguhan. Proyek ini tidak memakai
-- Supabase Auth, dan anon key ikut terpasang di dalam APK — siapa pun yang
-- paham teknis bisa mengirim permintaan langsung dengan created_by berisi nama
-- admin mana pun. Sama persis dengan batas yang sudah dicatat di
-- forum_alumni_and_group_chat.sql. Gunanya menahan salah pakai dari dalam
-- aplikasi, bukan menahan penyerang.
create or replace function public.enforce_chat_poll_creator()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- group_id uuid = chat_group_members.room_id uuid: tidak ada cast, jadi
  -- jebakan "operator does not exist: uuid = text" tidak mungkin terjadi.
  if not exists (
    select 1
    from public.chat_group_members m
    where m.room_id = new.group_id
      and m.npm     = new.created_by
      and lower(coalesce(m.role, '')) = 'admin'
  ) then
    raise exception 'Hanya admin grup yang boleh membuat survei.'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

-- `update of group_id, created_by` — bukan setiap update. Aplikasi mengisi
-- message_id sesaat setelah pesannya dibuat, dan penjagaan ini tidak perlu
-- ikut berjalan (apalagi gagal) pada langkah itu.
drop trigger if exists trg_chat_polls_admin_guard on public.chat_polls;

create trigger trg_chat_polls_admin_guard
before insert or update of group_id, created_by on public.chat_polls
for each row
execute function public.enforce_chat_poll_creator();

-- C2. Survei yang sudah ditutup tidak menerima suara baru.
--
-- Ini yang membuat tombol "Tutup" benar-benar berarti. Tanpa penjaga ini,
-- menutup survei hanya menyembunyikan tombol di layar satu orang, sementara
-- aplikasi yang belum diperbarui tetap bisa mengirim suara.
create or replace function public.enforce_chat_poll_vote_open()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (
    select 1 from public.chat_polls p
    where p.id = new.poll_id
      and p.closed_at is not null
  ) then
    raise exception 'Survei sudah ditutup.'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_chat_poll_votes_closed_guard on public.chat_poll_votes;

create trigger trg_chat_poll_votes_closed_guard
before insert or update on public.chat_poll_votes
for each row
execute function public.enforce_chat_poll_vote_open();

-- C3. Hak akses.
--     Sama seperti tabel obrolan lain: RLS tidak dipakai, GRANT yang mengatur.
alter table public.chat_polls      disable row level security;
alter table public.chat_poll_votes disable row level security;

grant select, insert, update, delete on public.chat_polls      to anon, authenticated;
grant select, insert, update, delete on public.chat_poll_votes to anon, authenticated;


-- ===========================================================================
-- BAGIAN D — PEMERIKSAAN MANDIRI
--   Baca HANYA tabel terakhir. Baris 1-8 harus LULUS.
--   Baris 9-10 boleh INFO.
-- ===========================================================================

drop table if exists _cek_fitur;

create temp table _cek_fitur (
  no          int,
  pemeriksaan text,
  hasil       text,   -- LULUS / GAGAL / INFO
  catatan     text
);

-- 1. Kedua tabel ada.
insert into _cek_fitur
select 1, 'Tabel chat_polls & chat_poll_votes ada',
  case when count(*) = 2 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 2 tabel'
from information_schema.tables
where table_schema = 'public'
  and table_name in ('chat_polls', 'chat_poll_votes');

-- 2. Kolom penunjuk survei di chat_messages ada dan boleh kosong.
--    Kalau NOT NULL, SEMUA pesan biasa akan gagal terkirim.
insert into _cek_fitur
select 2, 'Kolom chat_messages.poll_id ada & boleh kosong',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 1 kolom (harus nullable)'
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_messages'
  and column_name = 'poll_id' and is_nullable = 'YES';

-- 3. group_id bertipe uuid, bukan teks.
--    Kalau ini teks, penjaga admin akan membandingkan uuid dengan teks dan
--    SETIAP pembuatan survei gagal dengan galat Postgres.
insert into _cek_fitur
select 3, 'chat_polls.group_id bertipe uuid',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  coalesce(max(data_type), 'kolom tidak ada') || ' (harus uuid)'
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_polls'
  and column_name = 'group_id' and data_type = 'uuid';

-- 4. Foreign key ke chat_groups ada.
insert into _cek_fitur
select 4, 'chat_polls.group_id -> chat_groups(id)',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 1 foreign key'
from pg_constraint
where conrelid = 'public.chat_polls'::regclass
  and contype = 'f' and confrelid = 'public.chat_groups'::regclass;

-- 5. Satu orang satu suara ditegakkan database.
insert into _cek_fitur
select 5, 'Indeks unik (poll_id, voter_npm) ada',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 1 indeks unik'
from pg_indexes
where schemaname = 'public' and tablename = 'chat_poll_votes'
  and indexname = 'chat_poll_votes_poll_voter_key';

-- 6. Satu grup satu survei tersemat.
insert into _cek_fitur
select 6, 'Indeks unik parsial satu tersemat per grup ada',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 1 indeks'
from pg_indexes
where schemaname = 'public' and tablename = 'chat_polls'
  and indexname = 'chat_polls_satu_tersemat_per_grup';

-- 7. Kedua penjaga terpasang.
insert into _cek_fitur
select 7, 'Trigger penjaga admin & survei tertutup terpasang',
  case when count(*) = 2 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 2 trigger'
from pg_trigger
where tgrelid in ('public.chat_polls'::regclass, 'public.chat_poll_votes'::regclass)
  and not tgisinternal
  and tgname in ('trg_chat_polls_admin_guard', 'trg_chat_poll_votes_closed_guard');

-- 8. Klien masih boleh MENULIS pada tingkat TABEL.
--
--    Pemeriksaan ini penting, bukan formalitas: grant tingkat KOLOM akan
--    membuat `chat_messages.poll_id` tidak bisa ditulis sementara pesan biasa
--    tetap terkirim — sehingga gejalanya menyesatkan. Pemeriksaan yang sama ada
--    di chat_reply.sql karena alasan yang sama persis.
insert into _cek_fitur
select 8, 'Grant INSERT & UPDATE tingkat tabel untuk anon/authenticated',
  -- AWAS: di information_schema.table_privileges kolomnya bernama
  -- `table_name`. Di pg_indexes (pemeriksaan 5 dan 6) namanya `tablename`.
  -- Keduanya berbeda, dan salah menyalin hanya menghasilkan galat 42703
  -- "column does not exist" yang mematikan seluruh berkas ini.
  case when count(distinct table_name || ':' || privilege_type) >= 4
       then 'LULUS' else 'GAGAL' end,
  count(distinct table_name || ':' || privilege_type)
    || ' dari 4 hak (2 tabel x INSERT, UPDATE) pada tingkat tabel'
from information_schema.table_privileges
where table_schema = 'public'
  and table_name in ('chat_polls', 'chat_poll_votes')
  and grantee in ('anon', 'authenticated', 'PUBLIC')
  and privilege_type in ('INSERT', 'UPDATE');

-- 9-10. Daftar untuk ditinjau — INFO.
insert into _cek_fitur
select 9, 'Daftar hak tulis tabel survei', 'INFO',
  coalesce(string_agg(distinct grantee || ':' || privilege_type, ', '
                      order by grantee || ':' || privilege_type), 'tidak ada')
from information_schema.table_privileges
where table_schema = 'public'
  and table_name in ('chat_polls', 'chat_poll_votes')
  and privilege_type in ('INSERT', 'UPDATE');

insert into _cek_fitur
select 10, 'Survei yang sudah ada', 'INFO',
  coalesce((select count(*)::text || ' survei, '
            || (select count(*) from public.chat_poll_votes)::text || ' suara'
            from public.chat_polls), '0 survei');

-- HASIL AKHIR: inilah satu-satunya tabel yang perlu Anda baca.
select no, pemeriksaan, hasil, catatan
from _cek_fitur
order by no;

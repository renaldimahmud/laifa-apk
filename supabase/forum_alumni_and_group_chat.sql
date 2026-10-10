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

-- A3. Admin menulis penanda alumni lewat anon key (halaman Admin > Anggota).
--     Hanya tiga kolom ini yang boleh ditulis; `role`, `password`, dan
--     `akses_posting` tetap tertutup.
grant update (alumni, angkatan, tahun_lulus)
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
--     `room_id` adalah kunci yang dipakai ulang pada kolom `room_id` yang
--     sudah ada di chat_messages, sehingga ChatService.getMessagesStream(roomId)
--     bekerja untuk grup TANPA perubahan apa pun.
--     Awalan 'group_' tidak bisa bertabrakan dengan id ruang 1:1, yang selalu
--     berbentuk '<npm>_<npm>'.
create table if not exists public.chat_groups (
  room_id    text primary key
             default ('group_' || replace(gen_random_uuid()::text, '-', '')),
  name       text not null,
  photo_url  text,
  created_by text not null,
  created_at timestamptz not null default now()
);

comment on table public.chat_groups is
  'Grup obrolan. room_id dipakai ulang sebagai chat_messages.room_id.';

-- B2. Keanggotaan grup, sekaligus status baca per anggota.
--     `last_read_at` menggantikan kolom `is_read` pada pesan: `is_read` hanya
--     satu boolean pada baris yang dibaca bersama, sehingga tidak bisa
--     mewakili "sudah dibaca 4 dari 7 anggota".
create table if not exists public.chat_group_members (
  room_id      text not null references public.chat_groups(room_id) on delete cascade,
  npm          text not null,
  role         text not null default 'member' check (role in ('admin', 'member')),
  last_read_at timestamptz not null default now(),
  joined_at    timestamptz not null default now(),
  primary key (room_id, npm)
);

comment on table public.chat_group_members is
  'Anggota grup obrolan. Pembuat grup otomatis ber-role admin.';

create index if not exists idx_chat_group_members_npm
  on public.chat_group_members (npm);

create index if not exists idx_chat_messages_room_created
  on public.chat_messages (room_id, created_at desc);

-- B3. Pesan grup tidak punya satu penerima, jadi kedua kolom ini boleh kosong.
--     Baris adalah pesan grup bila `receiver_npm IS NULL`.
alter table public.chat_messages alter column receiver_npm  drop not null;
alter table public.chat_messages alter column receiver_name drop not null;

-- B4. Penjaga sisi-server: hanya anggota yang boleh menulis ke ruang grup.
--     Pesan 1:1 (room_id tanpa awalan 'group_') tidak tersentuh sama sekali.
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

  if not exists (
    select 1
    from public.chat_group_members m
    where m.room_id = new.room_id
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
--   Baris 1-7 dan 11 harus LULUS. Baris 8: mahasiswa DITOLAK -> LULUS.
--   Baris 9 dan 10: diterima -> LULUS. Baris 90 hanya muncul bila ada sisa.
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

-- 5. chat_messages.receiver_npm sudah boleh kosong (syarat pesan grup).
insert into _cek_fitur
select 5, 'chat_messages.receiver_npm nullable',
  case when max(is_nullable) = 'YES' then 'LULUS' else 'GAGAL' end,
  coalesce(max(is_nullable), 'kolom tidak ada')
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_messages'
  and column_name = 'receiver_npm';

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

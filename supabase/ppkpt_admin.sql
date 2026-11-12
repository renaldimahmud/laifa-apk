-- ============================================================================
-- PANTAU LAPORAN PPKPT HOTLINE DARI DASHBOARD ADMIN
--   Menyediakan satu fungsi baca untuk daftar pengaduan `ppkpt_reports`,
--   sekaligus MENUTUP hak baca langsung tabel itu dari klien.
--
-- CARA PAKAI
--   Salin SELURUH berkas ini, tempel di Supabase -> SQL Editor, lalu Run.
--   Aman dijalankan berulang. Di bagian akhir ada tabel pemeriksaan: semua
--   barisnya harus LULUS (kecuali yang ditandai INFO).
--
-- PRASYARAT
--   supabase/admin_member_management.sql sudah dijalankan — berkas ini memakai
--   `public.is_admin_member(npm, sandi)` untuk memeriksa admin DI DALAM
--   database. Bila belum ada, berkas ini berhenti dengan pesan yang jelas.
--
-- MENGAPA LEWAT FUNGSI, BUKAN BACA TABEL LANGSUNG
--   Laporan pengaduan adalah data paling sensitif di aplikasi ini. Dengan anon
--   key yang tertanam di APK, memberi klien hak SELECT atas `ppkpt_reports`
--   berarti siapa pun yang mengekstrak key itu bisa membaca SELURUH pengaduan —
--   bertentangan dengan janji di layar PPKPT Hotline ("hanya bisa diakses oleh
--   Admin").
--
--   Karena itu:
--     * hak SELECT/UPDATE/DELETE tabel DICABUT dari anon & authenticated;
--     * INSERT TIDAK disentuh — formulir pengaduan membutuhkannya;
--     * membaca hanya lewat `admin_ppkpt_reports`, yang memeriksa sandi admin
--       lebih dulu (security definer, pola yang sama dengan
--       admin_member_management.sql).
--
--   Yang masih terbuka, ditulis apa adanya: sandi admin/sandi akun yang bocor
--   tetap membuka laporan. Penutup yang benar-benar rapat adalah Supabase Auth
--   + RLS — pekerjaan tersendiri, seperti dicatat di berkas SQL lain.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- BAGIAN 0 — Prasyarat & pra-periksa
-- ---------------------------------------------------------------------------
-- Sama seperti admin_member_management.sql: di Supabase baris-baris ini tidak
-- mengubah apa pun yang penting, tetapi tanpa mereka blok uji di bawah tidak
-- bisa memanggil digest() saat berkas dijalankan di Postgres biasa.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
set search_path = public, extensions;

do $$
declare
  v_kurang text;
begin
  if to_regprocedure('public.is_admin_member(text,text)') is null then
    raise exception 'Fungsi public.is_admin_member tidak ditemukan. Jalankan supabase/admin_member_management.sql lebih dulu.';
  end if;

  if to_regclass('public.ppkpt_reports') is null then
    raise exception 'Tabel public.ppkpt_reports tidak ditemukan. Berkas ini tidak bisa dipasang.';
  end if;

  select string_agg(t.kolom, ', ' order by t.kolom) into v_kurang
  from (values ('id'), ('reporter_npm'), ('reporter_nama'), ('kategori_kasus'),
               ('kronologi'), ('bukti_url'), ('status'), ('created_at')) as t(kolom)
  where not exists (
    select 1 from information_schema.columns c
    where c.table_schema = 'public'
      and c.table_name = 'ppkpt_reports'
      and c.column_name = t.kolom
  );

  if v_kurang is not null then
    raise exception 'Kolom berikut tidak ada di public.ppkpt_reports: %. Sesuaikan dulu berkas ini dengan bentuk tabel yang sebenarnya.', v_kurang;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- BAGIAN A — Tutup baca langsung, sisakan INSERT untuk formulir pengaduan
-- ---------------------------------------------------------------------------
revoke select, update, delete on public.ppkpt_reports from anon, authenticated;

-- ---------------------------------------------------------------------------
-- BAGIAN B — Fungsi baca untuk admin
-- ---------------------------------------------------------------------------
-- `id` dikirim sebagai teks: jenis kolomnya tidak diketahui (uuid maupun
-- bigint sama-sama aman), dan aplikasi hanya memakainya sebagai penanda.
-- `p_limit` dibatasi 1..500 supaya satu permintaan tidak bisa menarik seluruh
-- riwayat pengaduan.
create or replace function public.admin_ppkpt_reports(
  p_admin_npm      text,
  p_admin_password text,
  p_limit          int default 100
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_batas   int := greatest(1, least(coalesce(p_limit, 100), 500));
  v_total   bigint;
  v_laporan jsonb;
begin
  if not public.is_admin_member(p_admin_npm, p_admin_password) then
    raise exception 'Sandi admin tidak sah. Halaman ini hanya untuk administrator.'
      using errcode = '42501';
  end if;

  select count(*) into v_total from public.ppkpt_reports;

  select coalesce(jsonb_agg(x.isi), '[]'::jsonb) into v_laporan
  from (
    select jsonb_build_object(
             'id',            r.id::text,
             'reporter_npm',  r.reporter_npm,
             'reporter_nama', r.reporter_nama,
             'kategori_kasus', r.kategori_kasus,
             'kronologi',     r.kronologi,
             'bukti_url',     r.bukti_url,
             'status',        r.status,
             'created_at',    r.created_at
           ) as isi
    from public.ppkpt_reports r
    order by r.created_at desc nulls last, r.id desc
    limit v_batas
  ) x;

  return jsonb_build_object('total', v_total, 'laporan', v_laporan);
end;
$$;

revoke all on function public.admin_ppkpt_reports(text, text, int) from public;
grant execute on function public.admin_ppkpt_reports(text, text, int) to anon, authenticated;

-- ===========================================================================
-- BAGIAN C — PEMERIKSAAN MANDIRI
--   Jalankan berkas ini, lalu baca HANYA tabel terakhir yang muncul.
--   Baris 1-3 metadata, baris 4-5 yang paling penting (batas privasi),
--   baris 6-7 uji perilaku sebagai peran `anon` sungguhan.
-- ===========================================================================
drop table if exists _cek_fitur;

create temp table _cek_fitur (
  no          int,
  pemeriksaan text,
  hasil       text,   -- LULUS / GAGAL / INFO
  catatan     text
);

insert into _cek_fitur
select 1, 'Fungsi is_admin_member tersedia (prasyarat)',
  case when to_regprocedure('public.is_admin_member(text,text)') is not null
       then 'LULUS' else 'GAGAL' end,
  'dari admin_member_management.sql';

insert into _cek_fitur
select 2, 'Fungsi admin_ppkpt_reports ada dengan tanda tangan benar',
  case when count(*) = 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 1 fungsi'
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname = 'admin_ppkpt_reports'
  and pg_get_function_identity_arguments(p.oid) =
      'p_admin_npm text, p_admin_password text, p_limit integer';

insert into _cek_fitur
select 3, 'Seluruh kolom yang dibaca tersedia',
  case when count(*) = 8 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 8 kolom: id, reporter_npm, reporter_nama, kategori_kasus, ' ||
  'kronologi, bukti_url, status, created_at'
from information_schema.columns
where table_schema = 'public' and table_name = 'ppkpt_reports'
  and column_name in ('id', 'reporter_npm', 'reporter_nama', 'kategori_kasus',
                      'kronologi', 'bukti_url', 'status', 'created_at');

-- Baris 4 & 5 memeriksa BATAS PRIVASI. Kalau baris 4 GAGAL, laporan pengaduan
-- bisa dibaca siapa pun yang memegang anon key.
insert into _cek_fitur
select 4, 'anon TIDAK bisa membaca ppkpt_reports langsung',
  case when has_table_privilege('anon', 'public.ppkpt_reports', 'SELECT')
       then 'GAGAL' else 'LULUS' end,
  case when has_table_privilege('anon', 'public.ppkpt_reports', 'SELECT')
       then 'anon masih memegang SELECT — laporan bisa dibaca siapa pun'
       else 'ditolak database' end;

-- Formulir pengaduan memakai INSERT. Kalau baris ini GAGAL, layar PPKPT
-- Hotline tidak bisa mengirim aduan sama sekali.
insert into _cek_fitur
select 5, 'anon masih bisa MENAMBAH pengaduan (INSERT)',
  case when (
    exists (
      select 1 from information_schema.table_privileges
      where table_schema = 'public' and table_name = 'ppkpt_reports'
        and grantee = 'anon' and privilege_type = 'INSERT'
    ) or (
      select count(distinct column_name) from information_schema.column_privileges
      where table_schema = 'public' and table_name = 'ppkpt_reports'
        and grantee = 'anon' and privilege_type = 'INSERT'
        and column_name in ('reporter_npm', 'reporter_nama', 'kategori_kasus',
                            'kronologi', 'bukti_url', 'status')
    ) = 6
  ) then 'LULUS' else 'GAGAL' end,
  'diperiksa tingkat tabel maupun kolom';

-- ---------------------------------------------------------------------------
-- 6-7. UJI PERILAKU sebagai peran `anon` sungguhan.
-- ---------------------------------------------------------------------------
do $$
declare
  v_sandi        text := 'sandi_uji_admin_ppkpt';
  v_admin        text := '9999990';
  v_select_tembus boolean := false;
  v_salah_ditolak boolean := false;
  v_ok           boolean := false;
  v_hasil        jsonb;
  v_total        int := -1;
  v_jumlah       int := -1;
  v_catatan      text := '';
begin
  perform set_config('role', 'none', true);

  begin
    insert into public.members (npm, nama, password, role, status, prodi)
    values (v_admin, '__UJI_ADMIN__',
            encode(digest(v_sandi, 'sha256'), 'hex'), 'Admin', 'Aktif', 'Karyawan')
    on conflict (npm) do update
      set password = excluded.password, role = 'Admin', status = 'Aktif';
  exception when others then
    v_catatan := 'akun admin uji tidak bisa dibuat: ' || left(sqlerrm, 70);
  end;

  if v_catatan = '' then
    begin
      perform set_config('role', 'anon', true);
    exception when others then
      v_catatan := 'peran anon tidak bisa dipakai di sesi ini';
    end;
  end if;

  if v_catatan = '' then
    -- 6a. SELECT langsung harus ditolak (dan tetap ditolak walau tabel kosong).
    begin
      perform 1 from public.ppkpt_reports limit 1;
      v_select_tembus := true;
    exception when others then
      v_select_tembus := false;
    end;

    -- 6b. Sandi salah harus ditolak.
    begin
      perform public.admin_ppkpt_reports(v_admin, 'sandi-ngawur', 10);
      v_salah_ditolak := false;
    exception when others then
      v_salah_ditolak := true;
    end;

    -- 7. Sandi benar: berhasil, dan batas jumlah dihormati.
    begin
      v_hasil := public.admin_ppkpt_reports(v_admin, v_sandi, 1);
      v_ok := true;
    exception when others then
      v_ok := false;
      v_catatan := 'admin_ppkpt_reports gagal: ' || left(sqlerrm, 90);
    end;

    perform set_config('role', 'none', true);

    if v_ok then
      v_total := coalesce((v_hasil ->> 'total')::int, -1);
      v_jumlah := jsonb_array_length(coalesce(v_hasil -> 'laporan', '[]'::jsonb));
    end if;
  end if;

  perform set_config('role', 'none', true);

  if v_catatan like 'akun admin uji%' or v_catatan like 'peran anon%' then
    insert into _cek_fitur values (6, 'Uji perilaku baca laporan', 'INFO',
      'dilewati: ' || v_catatan);
  else
    insert into _cek_fitur values (6, 'anon ditolak saat membaca tabel langsung & sandi salah',
      case when v_select_tembus then 'GAGAL'
           when not v_salah_ditolak then 'GAGAL'
           else 'LULUS' end,
      'SELECT langsung: ' || case when v_select_tembus then 'TEMBUS' else 'ditolak' end ||
      ' · sandi salah: ' || case when v_salah_ditolak then 'ditolak' else 'DITERIMA' end);

    insert into _cek_fitur values (7, 'Sandi benar mengembalikan total + laporan, batas dihormati',
      case when v_ok and v_total >= 0 and v_jumlah <= 1 then 'LULUS' else 'GAGAL' end,
      coalesce(nullif(v_catatan, ''),
               'total=' || v_total || ' · dikirim=' || v_jumlah || ' (limit 1)'));
  end if;

  -- Bersihkan akun uji, sebanyak apa pun yang berhasil dibuat.
  begin
    delete from public.members where npm = v_admin;
  exception when others then
    null;
  end;
end $$;

-- 8. Sisa baris uji.
insert into _cek_fitur
select 8, 'Tidak ada sisa akun uji',
  case when count(*) = 0 then 'LULUS' else 'GAGAL' end,
  count(*) || ' baris sisa'
from public.members
where nama like '\_\_UJI\_%' escape '\';

-- INFO: jumlah laporan saat ini, untuk ditinjau sendiri.
insert into _cek_fitur
select 9, 'INFO: jumlah laporan pengaduan saat ini', 'INFO',
  (select count(*) || ' laporan' from public.ppkpt_reports);

-- HASIL AKHIR: inilah satu-satunya tabel yang perlu Anda baca.
select no, pemeriksaan, hasil, catatan from _cek_fitur order by no;

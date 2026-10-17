-- ============================================================================
-- KELOLA ANGGOTA DARI APLIKASI
--   Menambah anggota satu-satu, mengimpor borongan dari CSV, memperbaiki data
--   (nama / program studi / status), dan menghapus anggota — semuanya dari
--   halaman Admin > Anggota, tanpa membuka SQL Editor.
--
-- CARA PAKAI
--   Salin SELURUH berkas ini, tempel di Supabase -> SQL Editor, lalu Run.
--   Aman dijalankan berulang (idempoten) dan tidak menghapus data siapa pun
--   kecuali baris uji sementara yang dibuatnya sendiri (selalu dibersihkan).
--   Di bagian akhir ada tabel pemeriksaan: semua barisnya harus LULUS.
--
-- URUTAN PEMASANGAN (penting)
--   Jalankan SEBELUM memasang versi aplikasi yang memakainya. Aplikasi versi
--   lama tidak terpengaruh. Selama berkas ini belum dijalankan, tombol
--   Tambah/Ubah/Hapus akan menjawab PGRST202 ("fungsi tidak ditemukan") dan
--   aplikasi menerjemahkannya menjadi "berkas SQL belum dijalankan".
--
-- MENGAPA FUNGSI, BUKAN GRANT KOLOM
--   forum_alumni_and_group_chat.sql (A3) sengaja mencabut hak tulis `members`
--   dan hanya mengembalikan 8 kolom; `nama`, `prodi`, `npm`, dan `role` tidak
--   bisa ditulis klien, dan `insert` tidak diberikan sama sekali. Berkas ini
--   TIDAK mengubah keadaan itu. Ia menempuh jalan yang sudah ditulis di
--   komentar A3 itu sendiri: operasi istimewa dipindahkan ke fungsi
--   `security definer`. Dengan begitu:
--     * `role` tetap mustahil diubah dari klien — termasuk oleh berkas ini;
--     * tidak ada grant `insert`/`delete` baru untuk tabel `members`;
--     * `password` anggota baru ditulis sebagai hash User ID, sama seperti
--       Reset Password, sehingga anggota baru WAJIB melewati layar Daftar
--       untuk mengaktifkan akunnya seperti anggota lain.
--
-- YANG MASIH TERBUKA — jangan dianggap aman
--   Karena anon key tertanam di dalam APK, fungsi di bawah ini bisa dipanggil
--   siapa pun yang memegang key tersebut. Itulah sebabnya SETIAP fungsi
--   memeriksa sandi admin DI DALAM DATABASE lebih dulu (p_admin_npm +
--   p_admin_password). Ini pemeriksaan "hanya admin" pertama di proyek ini
--   yang benar-benar terjadi di sisi server, bukan hanya di tampilan. Tetap
--   saja bukan penutup yang rapat: sandi admin yang bocor sama dengan kunci
--   yang bocor, dan kolom `password` anggota masih bisa ditimpa lewat grant
--   lama (lihat A3). Penutup yang benar-benar rapat tetap Supabase Auth + RLS,
--   dan itu pekerjaan tersendiri.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- BAGIAN 0 — Prasyarat
-- ---------------------------------------------------------------------------
-- Baris pertama tidak diperlukan di Supabase (schema itu sudah ada di sana),
-- tetapi tanpa itu berkas ini menolak dipasang di Postgres biasa — termasuk
-- Postgres sekali pakai untuk menguji berkas ini sendiri, yang memang
-- diperlakukan sebagai cara memeriksanya.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- Dipakai oleh pernyataan dan blok uji di BERKAS INI (fungsi-fungsinya punya
-- pengaturan search_path sendiri). Di Supabase baris ini tidak mengubah apa
-- pun yang penting; di Postgres biasa ia yang membuat digest() bisa ditemukan.
set search_path = public, extensions;

-- ---------------------------------------------------------------------------
-- BAGIAN A — Pemeriksa sandi admin (dipakai internal, TIDAK untuk klien)
-- ---------------------------------------------------------------------------
-- Menerima SHA-256 dari input ATAU teks biasa, persis seperti
-- verify_member_password, supaya baris lama yang sandinya belum di-hash tetap
-- bisa dipakai admin masuk.
--
-- `like '%admin%'` (bukan `= 'admin'`) meniru penjaga yang sudah ada di
-- forum_alumni_and_group_chat.sql: 'Admin', 'admin', 'SUPER_ADMIN', dan
-- 'super admin' semuanya ikut tertangkap.
--
-- Syarat `p_password <> ''` bukan hiasan: tanpa itu, akun admin yang kolom
-- sandinya kebetulan kosong akan menerima sandi kosong apa pun. Itu satu-satunya
-- perbandingan di sini yang bisa cocok tanpa sandi yang benar-benar diketahui.
create or replace function public.is_admin_member(p_npm text, p_password text)
returns boolean
language sql
security definer
set search_path = public, extensions
as $$
  select exists (
    select 1
    from public.members m
    where trim(m.npm) = trim(coalesce(p_npm, ''))
      and lower(trim(coalesce(m.role, ''))) like '%admin%'
      and trim(coalesce(p_password, '')) <> ''
      and (
        trim(coalesce(m.password, '')) =
          encode(digest(trim(p_password), 'sha256'), 'hex')
        or trim(coalesce(m.password, '')) = trim(p_password)
      )
  );
$$;

-- Sengaja TIDAK diberikan kepada anon/authenticated: fungsi ini hanya dipakai
-- dari dalam fungsi lain yang sudah berjalan sebagai pemiliknya. Kalau ia
-- terbuka, ia menjadi alat penduga sandi admin dari luar — siapa pun bisa
-- menebak-nebak sandi dan tahu kapan tebakannya benar.
--
-- `from public` SAJA TIDAK CUKUP, dan itu terbukti saat berkas ini pertama kali
-- dipasang di Supabase: baris pemeriksaan 5 melaporkan GAGAL. Sebabnya Supabase
-- memasang ALTER DEFAULT PRIVILEGES pada schema public, sehingga setiap fungsi
-- baru LANGSUNG diberi hak panggil kepada anon/authenticated secara eksplisit —
-- dan mencabut hak dari PUBLIC tidak menyentuh grant eksplisit itu.
revoke all on function public.is_admin_member(text, text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- BAGIAN B — Empat fungsi utama
-- ---------------------------------------------------------------------------

-- B1. Tambah SATU anggota.
--
--     `role` dipatok 'Mahasiswa' DI DALAM FUNGSI, bukan dikirim aplikasi —
--     jadi jalur ini tidak bisa dipakai menaikkan peran siapa pun. Untuk
--     memasukkan dosen/staf, ubah `role`-nya manual di SQL Editor.
create or replace function public.admin_create_member(
  p_admin_npm      text,
  p_admin_password text,
  p_npm            text,
  p_nama           text,
  p_prodi          text,
  p_angkatan       text,
  p_tahun_lulus    text,
  p_alumni         boolean,
  p_status         text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_npm     text := trim(coalesce(p_npm, ''));
  v_nama    text := trim(coalesce(p_nama, ''));
  v_alumni  boolean := coalesce(p_alumni, false);
  v_dibuat  text;
begin
  if not public.is_admin_member(p_admin_npm, p_admin_password) then
    raise exception 'Sandi admin tidak sah. Tindakan ini hanya untuk administrator.'
      using errcode = '42501';
  end if;

  if v_npm = '' then
    raise exception 'User ID tidak boleh kosong.' using errcode = 'P0001';
  end if;
  if v_nama = '' then
    raise exception 'Nama tidak boleh kosong.' using errcode = 'P0001';
  end if;

  -- Dibandingkan setelah di-trim, sebab pemeriksa sandi di
  -- harden_member_credentials.sql juga memakai trim. Kalau di sini tidak,
  -- ' 2101001 ' akan lolos pemeriksaan ini lalu membuat baris kedua yang
  -- ditemukan berbeda oleh login.
  if exists (select 1 from public.members m where trim(m.npm) = v_npm) then
    raise exception 'User ID % sudah terdaftar.', v_npm using errcode = '23505';
  end if;

  insert into public.members
    (npm, nama, password, role, status, prodi, alumni, angkatan, tahun_lulus)
  values
    (v_npm,
     v_nama,
     -- Hash User ID = "belum diaktifkan", keadaan yang sama dengan hasil
     -- Reset Password. Anggotanya tetap harus lewat layar Daftar.
     encode(digest(v_npm, 'sha256'), 'hex'),
     'Mahasiswa',
     coalesce(nullif(trim(coalesce(p_status, '')), ''), 'Aktif'),
     nullif(trim(coalesce(p_prodi, '')), ''),
     v_alumni,
     nullif(trim(coalesce(p_angkatan, '')), ''),
     -- Dikosongkan bila bukan alumni, supaya tidak ada tahun lulus yang
     -- menggantung tanpa penandanya (sama dengan AdminService.updateMemberAlumni).
     case when v_alumni then nullif(trim(coalesce(p_tahun_lulus, '')), '') end)
  on conflict (npm) do nothing
  returning npm into v_dibuat;

  -- Jaring pengaman balapan: dua perangkat menambah User ID yang sama pada
  -- saat yang hampir bersamaan. Yang kalah dilaporkan sebagai "sudah ada",
  -- bukan diklaim berhasil.
  if v_dibuat is null then
    raise exception 'User ID % sudah terdaftar.', v_npm using errcode = '23505';
  end if;

  return jsonb_build_object('status', 'dibuat', 'npm', v_npm);
end;
$$;

-- B2. Perbaiki data SATU anggota.
--
--     Hanya empat kolom ini. `role`, `password`, dan `npm` TIDAK PERNAH
--     disentuh; alumni/angkatan/tahun_lulus juga tidak, sebab kolom-kolom itu
--     sudah punya satu penulis di layar anggota (bagian "Status Alumni") dan
--     menggandakan penulisnya berarti dua aturan yang bisa saling bertabrakan.
create or replace function public.admin_update_member(
  p_admin_npm      text,
  p_admin_password text,
  p_npm            text,
  p_nama           text,
  p_prodi          text,
  p_status         text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_npm  text := trim(coalesce(p_npm, ''));
  v_nama text := trim(coalesce(p_nama, ''));
  v_kena int;
begin
  if not public.is_admin_member(p_admin_npm, p_admin_password) then
    raise exception 'Sandi admin tidak sah. Tindakan ini hanya untuk administrator.'
      using errcode = '42501';
  end if;

  if v_npm = '' then
    raise exception 'User ID tidak boleh kosong.' using errcode = 'P0001';
  end if;
  if v_nama = '' then
    raise exception 'Nama tidak boleh kosong.' using errcode = 'P0001';
  end if;

  update public.members
     set nama   = v_nama,
         prodi  = nullif(trim(coalesce(p_prodi, '')), ''),
         status = coalesce(nullif(trim(coalesce(p_status, '')), ''), 'Aktif')
   where trim(npm) = v_npm;
  get diagnostics v_kena = row_count;

  if v_kena = 0 then
    raise exception 'User ID % tidak ditemukan.', v_npm using errcode = 'P0001';
  end if;

  return jsonb_build_object('status', 'diperbarui', 'npm', v_npm, 'baris', v_kena);
end;
$$;

-- B3. Impor BORONGAN (dari berkas CSV).
--
--     Satu perjalanan ke server untuk seluruh berkas, bukan satu permintaan
--     per baris: 300 baris berarti 300 perjalanan bolak-balik di jaringan
--     seluler, dan setiap perjalanan adalah kesempatan gagal separuh jalan.
--
--     `p_perbarui`:
--       false (bawaan) -> User ID yang sudah ada DILEWATI, tidak disentuh;
--       true           -> nama/prodi/status-nya ikut diperbarui.
--     Hanya dua nilai itu yang bisa diperbarui; `role` dan `password` tetap
--     tidak tersentuh, walau apa pun isi berkasnya.
create or replace function public.admin_import_members(
  p_admin_npm      text,
  p_admin_password text,
  p_rows           jsonb,
  p_perbarui       boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_perbarui boolean := coalesce(p_perbarui, false);
  v_sah      int := 0;
  v_ada      int := 0;
  v_kena     int := 0;
  v_dibuat   int := 0;
  v_diubah   int := 0;
  v_dilewati int := 0;
begin
  if not public.is_admin_member(p_admin_npm, p_admin_password) then
    raise exception 'Sandi admin tidak sah. Tindakan ini hanya untuk administrator.'
      using errcode = '42501';
  end if;

  -- `distinct on (npm)` + `order by ..., ord`: User ID yang muncul dua kali di
  -- dalam satu berkas hanya diproses sekali (yang teratas), sebab
  -- "ON CONFLICT DO UPDATE tidak boleh menyentuh satu baris dua kali" akan
  -- menggagalkan SELURUH impor. Baris gandanya sudah dilaporkan aplikasi
  -- sebagai masalah sebelum sampai ke sini.
  with masukan as (
    select distinct on (trim(coalesce(r ->> 'npm', '')))
           trim(coalesce(r ->> 'npm', ''))                       as npm,
           trim(coalesce(r ->> 'nama', ''))                      as nama,
           nullif(trim(coalesce(r ->> 'prodi', '')), '')          as prodi,
           coalesce(nullif(trim(coalesce(r ->> 'status', '')), ''), 'Aktif') as status,
           coalesce((r ->> 'alumni')::boolean, false)            as alumni,
           nullif(trim(coalesce(r ->> 'angkatan', '')), '')       as angkatan,
           nullif(trim(coalesce(r ->> 'tahun_lulus', '')), '')    as tahun_lulus,
           ord
      from jsonb_array_elements(coalesce(p_rows, '[]'::jsonb))
           with ordinality as t(r, ord)
     order by trim(coalesce(r ->> 'npm', '')), ord
  ),
  sah as (
    select * from masukan where npm <> '' and nama <> ''
  ),
  sebelum as (
    select count(*) as ada
      from sah s
      join public.members m on trim(m.npm) = s.npm
  ),
  hasil as (
    insert into public.members
      (npm, nama, password, role, status, prodi, alumni, angkatan, tahun_lulus)
    select s.npm,
           s.nama,
           encode(digest(s.npm, 'sha256'), 'hex'),
           'Mahasiswa',
           s.status,
           s.prodi,
           s.alumni,
           s.angkatan,
           case when s.alumni then s.tahun_lulus end
      from sah s
    on conflict (npm) do update
      set nama   = excluded.nama,
          prodi  = excluded.prodi,
          status = excluded.status
      where v_perbarui
    returning 1
  )
  select (select count(*) from sah),
         (select ada from sebelum),
         (select count(*) from hasil)
    into v_sah, v_ada, v_kena;

  if v_perbarui then
    -- Baris yang "kena" mencakup yang baru dibuat DAN yang diperbarui; jumlah
    -- yang sudah ada sebelumnya memberi selisihnya.
    v_dibuat   := v_kena - v_ada;
    v_diubah   := v_ada;
    v_dilewati := 0;
  else
    v_dibuat   := v_kena;
    v_diubah   := 0;
    v_dilewati := v_ada;
  end if;

  return jsonb_build_object(
    'dibuat',   v_dibuat,
    'diubah',   v_diubah,
    'dilewati', v_dilewati,
    'sah',      v_sah
  );
end;
$$;

-- B4. Hapus SATU anggota.
--
--     Akun ber-role admin DITOLAK: kalau tidak, satu ketukan salah bisa
--     mencabut akses pengelola dari aplikasinya sendiri.
--
--     Yang dibersihkan: baris `members` dan keanggotaan grup obrolannya —
--     anggota yang sudah tidak ada tetapi masih terdaftar di sebuah grup akan
--     tampil sebagai peserta hantu yang tidak bisa dibuka.
--
--     Yang SENGAJA dibiarkan: riwayat peminjaman, kiriman linimasa, dan pesan
--     lama. Semuanya menunjuk orang ini lewat teks, bukan foreign key, jadi
--     namanya berubah menjadi "Tanpa Nama" — persis seperti yang diperingatkan
--     di dialog konfirmasi aplikasi.
create or replace function public.admin_delete_member(
  p_admin_npm      text,
  p_admin_password text,
  p_npm            text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_npm      text := trim(coalesce(p_npm, ''));
  v_role     text;
  v_hilang   int := 0;
  v_pinjam   int := 0;
  v_kena     int;
begin
  if not public.is_admin_member(p_admin_npm, p_admin_password) then
    raise exception 'Sandi admin tidak sah. Tindakan ini hanya untuk administrator.'
      using errcode = '42501';
  end if;

  if v_npm = '' then
    raise exception 'User ID tidak boleh kosong.' using errcode = 'P0001';
  end if;

  select lower(trim(coalesce(m.role, ''))) into v_role
    from public.members m where trim(m.npm) = v_npm;

  if v_role is null then
    raise exception 'User ID % tidak ditemukan.', v_npm using errcode = 'P0001';
  end if;

  if v_role like '%admin%' then
    raise exception 'Akun administrator tidak bisa dihapus dari aplikasi.'
      using errcode = '42501';
  end if;

  -- Peminjaman yang belum dikembalikan menahan penghapusan. Kalau tidak, buku
  -- perpustakaan hilang bersama pemiliknya, dan tidak ada lagi yang tahu siapa
  -- yang harus ditagih.
  if to_regclass('public.borrowings') is not null then
    -- Status "sudah kembali" di seluruh aplikasi adalah 'returned' (lihat
    -- AdminService.returnBook). Selain itu dianggap masih di tangan anggota.
    execute 'select count(*) from public.borrowings
              where trim(coalesce(student_npm, '''')) = $1
                and lower(trim(coalesce(status, ''''))) <> ''returned'''
            into v_pinjam using v_npm;

    if v_pinjam > 0 then
      raise exception 'Masih ada % peminjaman yang belum dikembalikan. Kembalikan dulu bukunya, atau nonaktifkan akunnya saja.',
        v_pinjam using errcode = 'P0001';
    end if;
  end if;

  if to_regclass('public.chat_group_members') is not null then
    execute 'delete from public.chat_group_members where trim(coalesce(npm, '''')) = $1'
      using v_npm;
    get diagnostics v_hilang = row_count;
  end if;

  delete from public.members where trim(npm) = v_npm;
  get diagnostics v_kena = row_count;

  return jsonb_build_object(
    'status', 'dihapus',
    'npm', v_npm,
    'keanggotaan_grup_dibersihkan', v_hilang
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- BAGIAN B5 — Hak panggil
-- ---------------------------------------------------------------------------
-- `revoke ... from public` lebih dulu, lalu `grant` hanya kepada dua peran yang
-- benar-benar memakainya. Pola yang sama dipakai admin_moderation_suite.sql.
revoke all on function public.admin_create_member(text, text, text, text, text, text, text, boolean, text) from public;
revoke all on function public.admin_update_member(text, text, text, text, text, text) from public;
revoke all on function public.admin_import_members(text, text, jsonb, boolean) from public;
revoke all on function public.admin_delete_member(text, text, text) from public;

grant execute on function public.admin_create_member(text, text, text, text, text, text, text, boolean, text) to anon, authenticated;
grant execute on function public.admin_update_member(text, text, text, text, text, text) to anon, authenticated;
grant execute on function public.admin_import_members(text, text, jsonb, boolean) to anon, authenticated;
grant execute on function public.admin_delete_member(text, text, text) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- BAGIAN B5b — Menutup hak tulis LANGSUNG ke tabel `members`
-- ---------------------------------------------------------------------------
-- Ditemukan saat berkas ini pertama kali dipasang di Supabase, lewat baris
-- pemeriksaan 8 dan 10: anon ternyata MASIH memegang INSERT dan DELETE tingkat
-- TABEL pada `members`. Dua hak itu bukan berasal dari berkas ini — ia sisa
-- pemasangan awal, dan tidak pernah tercabut karena pemeriksaan sebelumnya
-- hanya menyisir UPDATE (lihat A3 forum_alumni_and_group_chat.sql).
--
-- Akibatnya nyata dan tidak kecil: siapa pun yang memegang anon key bisa
-- menambah dan menghapus anggota langsung ke API, melewati SELURUH pemeriksaan
-- sandi admin di berkas ini. Selama dua hak itu terbuka, pemeriksaan sandi di
-- B1-B4 hanya menjaga jalan yang rapi — bukan satu-satunya jalan.
--
-- Aman dicabut: aplikasi tidak membutuhkannya. `grep` atas seluruh lib/ tidak
-- menemukan satu pun `insert`/`delete` pada tabel `members`; satu-satunya yang
-- pernah ada (AuthService.register) sudah dihapus, dan jalur baru berjalan
-- lewat fungsi B1-B4 sebagai pemilik tabel.
revoke insert, delete on public.members from anon, authenticated;

-- Pemilik fungsi = pemilik haknya saat `security definer` berjalan. Usahakan
-- peran yang sama dengan pemilik tabel; kalau tidak bisa (dijalankan oleh
-- peran lain), itu dilaporkan di tabel pemeriksaan, bukan disembunyikan.
do $$
begin
  execute 'alter function public.is_admin_member(text, text) owner to postgres';
  execute 'alter function public.admin_create_member(text, text, text, text, text, text, text, boolean, text) owner to postgres';
  execute 'alter function public.admin_update_member(text, text, text, text, text, text) owner to postgres';
  execute 'alter function public.admin_import_members(text, text, jsonb, boolean) owner to postgres';
  execute 'alter function public.admin_delete_member(text, text, text) owner to postgres';
exception when others then
  raise notice 'Peran postgres tidak tersedia untuk dijadikan pemilik fungsi: %. Fungsi tetap berjalan, tetapi pemiliknya adalah peran yang menjalankan berkas ini.', sqlerrm;
end $$;

-- ---------------------------------------------------------------------------
-- BAGIAN B6 — Jaring pengaman untuk `on conflict (npm)`
-- ---------------------------------------------------------------------------
-- Seluruh berkas ini bertumpu pada satu indeks unik `npm` (sama seperti
-- `on conflict (npm)` yang sudah dipakai di forum_alumni_and_group_chat.sql).
-- Kalau indeksnya belum ada, dibuat di sini. Kalau GAGAL karena sudah ada
-- baris User ID ganda, kegagalannya diberitahukan di sini dan di tabel
-- pemeriksaan — bukan dibiarkan muncul sebagai galat misterius saat admin
-- menekan tombol Impor.
do $$
begin
  if not exists (
    select 1
    from pg_index i
    where i.indrelid = 'public.members'::regclass
      and i.indisunique
      and i.indpred is null
      and (select array_agg(a.attname::text order by a.attname)
             from unnest(i.indkey) as k(attnum)
             join pg_attribute a
               on a.attrelid = i.indrelid and a.attnum = k.attnum) = array['npm']
  ) then
    execute 'create unique index if not exists members_npm_key on public.members (npm)';
  end if;
exception when others then
  raise notice 'Indeks unik npm tidak bisa dipastikan: %', sqlerrm;
end $$;

-- ===========================================================================
-- BAGIAN C — PEMERIKSAAN MANDIRI
--   Jalankan berkas ini, lalu baca HANYA tabel terakhir yang muncul.
--
--   Baris 1-9 memeriksa PASANGANNYA (metadata): fungsi ada beserta nama
--   parameternya, definer, hak panggil, indeks unik npm, dan yang terpenting —
--   berkas ini TIDAK menambah hak tabel apa pun.
--   Baris 10-20 adalah UJI PERILAKU: benar-benar membuat, mengubah, menolak,
--   dan menghapus baris sebagai peran `anon`. Baris inilah yang berbobot; baris
--   metadata bisa LULUS seluruhnya sementara fiturnya tetap rusak.
--
--   Baris 21-23 boleh INFO — ketiganya daftar untuk ditinjau, bukan
--   pemeriksaan lulus/gagal. Baris 24 hanya muncul bila ada sisa baris uji.
--
--   KALAU ADA YANG GAGAL, ubah dulu keadaannya, lalu jalankan ulang berkas ini
--   sebelum menyalahkan aplikasi.
-- ===========================================================================

drop table if exists _cek_fitur;

create temp table _cek_fitur (
  no          int,
  pemeriksaan text,
  hasil       text,   -- LULUS / GAGAL / INFO
  catatan     text
);

-- 1. Keempat fungsi terpasang dengan tanda tangan yang benar.
--    NAMA PARAMETERNYA ikut diperiksa, bukan hanya jenisnya: PostgREST memilih
--    fungsi berdasarkan nama parameter di badan permintaan, sehingga satu nama
--    yang berubah membuat seluruh fitur ini menjawab PGRST202 ("fungsi tidak
--    ditemukan") walau fungsinya jelas-jelas ada di database.
insert into _cek_fitur
select 1, 'Empat fungsi kelola anggota ada dengan tanda tangan benar',
  case when count(*) = 4 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 4 fungsi'
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and (p.proname, pg_get_function_identity_arguments(p.oid)) in (
    ('admin_create_member',
     'p_admin_npm text, p_admin_password text, p_npm text, p_nama text, p_prodi text, p_angkatan text, p_tahun_lulus text, p_alumni boolean, p_status text'),
    ('admin_update_member',
     'p_admin_npm text, p_admin_password text, p_npm text, p_nama text, p_prodi text, p_status text'),
    ('admin_import_members',
     'p_admin_npm text, p_admin_password text, p_rows jsonb, p_perbarui boolean'),
    ('admin_delete_member',
     'p_admin_npm text, p_admin_password text, p_npm text')
  );

-- 2. Semuanya SECURITY DEFINER. Tanpa itu, fungsi tidak bisa membaca kolom
--    `password` (hak bacanya sudah dicabut) dan seluruh fitur ini mati.
--    `bool_and(p.prosecdef)` bukan hiasan: tanpa ia, baris ini hanya menghitung
--    bahwa fungsinya ADA, dan keadaan yang seharusnya ditangkapnya justru lolos.
insert into _cek_fitur
select 2, 'Keempat fungsi berjalan sebagai SECURITY DEFINER',
  case when count(*) = 4 and bool_and(p.prosecdef) then 'LULUS' else 'GAGAL' end,
  coalesce(string_agg(p.proname || '=' || p.prosecdef::text, ', ' order by p.proname),
           'fungsi tidak ditemukan')
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname like 'admin\_%\_member%';

-- 3. search_path tiap fungsi menyebut `extensions` — tempat pgcrypto dipasang.
--    Tanpa itu, digest() tidak ditemukan saat fungsi dipanggil.
insert into _cek_fitur
select 3, 'search_path tiap fungsi menyebut extensions',
  case when count(*) = 4 then 'LULUS' else 'GAGAL' end,
  coalesce(string_agg(p.proname || ': ' || coalesce(array_to_string(p.proconfig, ' '), 'kosong'),
                      ' | ' order by p.proname), 'fungsi tidak ditemukan')
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('admin_create_member', 'admin_update_member',
                    'admin_import_members', 'admin_delete_member')
  and array_to_string(p.proconfig, ' ') ilike '%search_path%extensions%';

-- 4. pgcrypto terjangkau DAN database ber-encoding UTF8.
--    Encoding penting: hash di sini harus sama persis dengan HashHelper
--    (sha256 atas byte UTF-8) di aplikasi. Database non-UTF8 menghasilkan hash
--    yang berbeda untuk nama/User ID bertanda diakritik, dan gejalanya adalah
--    "sandi benar tapi ditolak".
insert into _cek_fitur
select 4, 'pgcrypto terjangkau, sha256 cocok dengan aplikasi, database UTF8',
  case when to_regprocedure('digest(text,text)') is not null
        -- Diuji dengan JAWABAN YANG SUDAH DIKETAHUI, bukan sekadar "fungsinya
        -- ada": encode(digest('abc','sha256'),'hex') HARUS sama dengan
        -- sha256("abc") yang dihitung HashHelper.hashPassword di aplikasi.
        -- Kalau algoritmanya bergeser, sandi yang benar akan ditolak dan
        -- gejalanya tidak menunjuk ke sini.
        and encode(digest('abc', 'sha256'), 'hex') =
            'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
        and (select pg_encoding_to_char(encoding) = 'UTF8'
               from pg_database where datname = current_database())
       then 'LULUS' else 'GAGAL' end,
  'digest: ' || case when to_regprocedure('digest(text,text)') is not null
                     then 'ada' else 'TIDAK ADA' end ||
  ' · sha256("abc"): ' || left(coalesce(encode(digest('abc', 'sha256'), 'hex'), 'gagal'), 16) || '…' ||
  ' · encoding: ' ||
  (select pg_encoding_to_char(encoding) from pg_database where datname = current_database());

-- 5. Kunci utama fungsi: `is_admin_member` TIDAK boleh bisa dipanggil klien,
--    sedangkan keempat fungsi utama harus bisa.
insert into _cek_fitur
select 5, 'is_admin_member tertutup bagi anon',
  case when has_function_privilege('anon', 'public.is_admin_member(text,text)', 'execute')
       then 'GAGAL' else 'LULUS' end,
  case when has_function_privilege('anon', 'public.is_admin_member(text,text)', 'execute')
       then 'anon BISA memanggilnya — alat penduga sandi admin terbuka'
       else 'anon tidak bisa memanggilnya' end;

insert into _cek_fitur
select 6, 'Keempat fungsi bisa dipanggil anon & authenticated',
  case when count(*) = 8 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 8 (4 fungsi x 2 peran)'
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
cross join (values ('anon'), ('authenticated')) as r(peran)
where n.nspname = 'public'
  and p.proname in ('admin_create_member', 'admin_update_member',
                    'admin_import_members', 'admin_delete_member')
  and has_function_privilege(r.peran, p.oid, 'execute');

-- 7-8. BERKAS INI TIDAK MELEBARKAN HAK TABEL.
--      Baris 7 mengunci keadaan yang berlaku sekarang (8 kolom tulis dari
--      forum_alumni_and_group_chat.sql:514-515) — kalau ada yang menambah grant
--      di kemudian hari, baris ini ikut GAGAL dan itu memang tujuannya.
--      Baris 8 memastikan insert/delete tingkat tabel tidak ada. Ia GAGAL pada
--      pemasangan pertama di Supabase — bukan karena berkas ini menambah grant,
--      melainkan karena grant LAMA yang belum pernah tercabut. Itulah gunanya:
--      lihat B5b.
insert into _cek_fitur
select 7, 'Hak UPDATE kolom members tidak berubah (tetap 8 kolom)',
  case when count(*) = 8 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 8: password, status, alumni, angkatan, tahun_lulus, foto, avatar_url, foto_url'
from information_schema.column_privileges
where table_schema = 'public' and table_name = 'members'
  and grantee = 'anon' and privilege_type = 'UPDATE'
  and column_name in ('password', 'status', 'alumni', 'angkatan', 'tahun_lulus',
                      'foto', 'avatar_url', 'foto_url');

insert into _cek_fitur
select 8, 'Tidak ada INSERT/DELETE tingkat tabel untuk anon',
  case when count(*) = 0 then 'LULUS' else 'GAGAL' end,
  coalesce(string_agg(privilege_type, ', ' order by privilege_type), 'tidak ada')
from information_schema.table_privileges
where table_schema = 'public' and table_name = 'members'
  and grantee = 'anon' and privilege_type in ('INSERT', 'DELETE');

-- 9. Indeks unik npm ada — syarat mutlak `on conflict (npm)`.
insert into _cek_fitur
select 9, 'Indeks unik npm pada tabel members',
  case when count(*) >= 1 then 'LULUS' else 'GAGAL' end,
  case when count(*) >= 1 then 'ada' else 'TIDAK ADA — impor & tambah anggota akan gagal' end
from pg_index i
where i.indrelid = 'public.members'::regclass
  and i.indisunique
  and (select array_agg(a.attname::text order by a.attname)
         from unnest(i.indkey) as k(attnum)
         join pg_attribute a on a.attrelid = i.indrelid and a.attnum = k.attnum) = array['npm'];

-- ===========================================================================
-- 10-20. UJI PERILAKU sebagai peran `anon` sungguhan.
--   `set local`/`set_config(..., true)` hanya berlaku sampai akhir blok DO ini,
--   jadi peran kembali sendiri setelahnya. Meski begitu, perannya DIKEMBALIKAN
--   secara eksplisit di tiap jalan keluar: kalau tidak, baris pemeriksaan di
--   bawah akan ditulis sebagai `anon` dan ditolak.
-- ===========================================================================
do $$
declare
  v_sandi        text := 'sandi_uji_admin_stm';
  v_admin        text := '9999990';
  v_baru         text := '9999991';
  v_hapus        text := '9999992';
  v_impor_npm    text := '3499997';
  v_pinjam       text := '3499999';
  v_tembus_ins   boolean := false;
  v_tembus_upd   boolean := false;
  v_salah_sandi  boolean := false;
  v_anon_bisa    boolean := true;
  v_role_hasil   text;
  v_sandi_hasil  text;
  v_aktif        boolean;
  v_nama_sesudah text;
  v_role_sesudah text;
  v_sandi_sesus  text;
  v_nama_setelah_impor text;
  v_nama_baru    text := 'Anggota Uji Diubah';
  v_hapus_ada    boolean := false;
  v_pinjam_ada   boolean := false;
  v_grup_ada     boolean := false;
  v_admin_hapus  boolean := false;
  v_pinjam_tahan boolean := false;
  v_hapus_ok     boolean := false;
  v_grup_sisa    int := 0;
  v_impor        jsonb;
  v_kurang       text;

  -- Satu variabel per langkah. Dipakai bersama-sama, pesan gagal satu langkah
  -- akan muncul di baris pemeriksaan langkah lain — dan baris yang menunjuk
  -- langkah yang salah lebih buruk daripada tidak ada baris sama sekali.
  v_catatan      text := '';
  v_catatan_buat text := '';
  v_catatan_ubah text := '';
  v_catatan_hapus text := '';
begin
  -- Seluruh blok ini berjalan sebagai PEMILIK kecuali pada bagian yang ditandai
  -- `anon`. Peran berpindah di tingkat blok INI — bukan di dalam blok penangkap
  -- galat — supaya peran saat masuk dan keluar setiap blok selalu sama, dan
  -- blok terakhir tidak pernah selesai sebagai `anon`.
  perform set_config('role', 'none', true);

  -- Kolom wajib yang belum diketahui: lebih jujur melewati uji perilaku sambil
  -- menyebut namanya daripada gagal dengan pesan yang harus ditebak.
  select string_agg(c.column_name, ', ' order by c.column_name) into v_kurang
  from information_schema.columns c
  where c.table_schema = 'public' and c.table_name = 'members'
    and c.is_nullable = 'NO' and c.column_default is null
    and c.column_name not in ('npm', 'nama', 'role', 'alumni', 'password');

  -- --- Persiapan: akun admin uji (dibuat sebagai pemilik).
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

    -- ======================================================================
    -- Bagian A — tulisan LANGSUNG ke tabel harus ditolak
    -- ======================================================================

    -- 10. Ini baris yang berubah jadi GAGAL kalau ada yang kelak menambahkan
    --     `grant insert` pada tabel members — dan ia memang GAGAL pada
    --     pemasangan pertama di Supabase, karena grant lama yang belum
    --     tercabut. Perbaikannya ada di B5b.
    begin
      insert into public.members (npm, nama, password, role, status)
      values (v_pinjam, '__UJI_TEMBUS__', 'x', 'Mahasiswa', 'Aktif');
      v_tembus_ins := true;   -- tembus: seharusnya tidak sampai ke sini
    exception when others then
      v_tembus_ins := false;
    end;

    -- 11. Jalur lama hanya membuka 8 kolom, dan `nama` bukan salah satunya.
    begin
      update public.members set nama = '__UJI_TEMBUS__' where npm = v_admin;
      v_tembus_upd := true;
    exception when others then
      v_tembus_upd := false;
    end;

    -- ======================================================================
    -- Bagian B — panggilan fungsi lewat peran anon
    -- ======================================================================

    -- 12. Sandi admin salah -> DITOLAK.
    begin
      perform public.admin_create_member('admin', 'sandi-ngawur',
        '3499998', 'Uji', 'Umum', null, null, false, 'Aktif');
      v_salah_sandi := false;
    exception when others then
      v_salah_sandi := true;
    end;

    -- 13. Sandi benar + User ID berspasi di kiri-kanan (diuji trim-nya).
    begin
      perform public.admin_create_member(v_admin, v_sandi,
        ' ' || v_baru || ' ', 'Anggota Uji', 'Manajemen (S1)', '2024', null, false, 'Aktif');
      v_anon_bisa := true;
    exception when others then
      v_anon_bisa := false;
      v_catatan_buat := 'admin_create_member gagal: ' || left(sqlerrm, 90);
    end;

    -- 14. Bentuk barisnya diperiksa sebagai pemilik: kolom `password` memang
    --     tidak bisa dibaca peran anon (itu justru yang dijaga).
    perform set_config('role', 'none', true);
    select m.role, m.password into v_role_hasil, v_sandi_hasil
    from public.members m where trim(m.npm) = v_baru;

    if to_regprocedure('public.member_registration_state(text)') is not null then
      select r.is_activated into v_aktif
      from public.member_registration_state(v_baru) r;
    end if;

    -- 15. Perbaiki data (sebagai anon), lalu baca hasilnya sebagai pemilik.
    perform set_config('role', 'anon', true);
    begin
      perform public.admin_update_member(v_admin, v_sandi, v_baru,
        v_nama_baru, 'KP (D3)', 'Nonaktif');
    exception when others then
      v_catatan_ubah := 'admin_update_member gagal: ' || left(sqlerrm, 90);
    end;

    perform set_config('role', 'none', true);
    select m.nama, m.role, m.password
      into v_nama_sesudah, v_role_sesudah, v_sandi_sesus
    from public.members m where trim(m.npm) = v_baru;

    -- 16. Impor borongan: satu User ID baru + satu yang sudah ada.
    perform set_config('role', 'anon', true);
    begin
      v_impor := public.admin_import_members(v_admin, v_sandi,
        jsonb_build_array(
          jsonb_build_object('npm', v_impor_npm, 'nama', 'Anggota Impor',
                             'prodi', 'Manajemen (S2)', 'status', 'Aktif'),
          jsonb_build_object('npm', v_baru, 'nama', 'Nama Dari Impor',
                             'prodi', 'Manajemen (S1)', 'status', 'Aktif')),
        false);
    exception when others then
      v_catatan_buat := 'admin_import_members gagal: ' || left(sqlerrm, 90);
    end;

    -- Nama baris yang sudah ada TIDAK boleh ikut berubah: p_perbarui = false
    -- berarti "lewati", bukan "timpa".
    perform set_config('role', 'none', true);
    select m.nama into v_nama_setelah_impor
    from public.members m where trim(m.npm) = v_baru;

    -- ======================================================================
    -- Bagian C — penghapusan
    -- ======================================================================

    -- 17. Akun admin ditolak.
    perform set_config('role', 'anon', true);
    begin
      perform public.admin_delete_member(v_admin, v_sandi, v_admin);
      v_admin_hapus := false;
    exception when others then
      v_admin_hapus := true;
    end;

    -- 18. Siapkan dulu keadaan "anggota yang masih meminjam dan tergabung di
    --     sebuah grup", sebagai pemilik — peran anon memang tidak boleh
    --     menulis ke tabel-tabel itu.
    perform set_config('role', 'none', true);
    begin
      insert into public.members (npm, nama, password, role, status, prodi)
      values (v_hapus, '__UJI_DIHAPUS__', encode(digest(v_hapus, 'sha256'), 'hex'),
              'Mahasiswa', 'Aktif', 'Manajemen (S1)')
      on conflict (npm) do nothing;
      v_hapus_ada := true;
    exception when others then
      v_hapus_ada := false;
    end;

    if to_regclass('public.borrowings') is not null and v_hapus_ada then
      begin
        insert into public.borrowings (student_npm, student_name, book_title,
                                       borrow_date, due_date, status)
        values (v_hapus, '__UJI_PINJAM__', '__UJI_BUKU__',
                current_date, current_date + 7, 'borrowed');
        v_pinjam_ada := true;
      exception when others then
        v_pinjam_ada := false;
      end;
    end if;

    if to_regclass('public.chat_group_members') is not null and v_hapus_ada then
      begin
        execute 'insert into public.chat_group_members (room_id, npm)
                 select id, $1 from public.chat_groups limit 1' using v_hapus;
        v_grup_ada := true;
      exception when others then
        v_grup_ada := false;   -- belum ada grup sama sekali -> tidak ada yang bisa diuji
      end;
    end if;

    -- 19. Hapus selagi ada pinjaman aktif -> harus DITOLAK.
    perform set_config('role', 'anon', true);
    if v_pinjam_ada then
      begin
        perform public.admin_delete_member(v_admin, v_sandi, v_hapus);
        v_pinjam_tahan := false;
      exception when others then
        v_pinjam_tahan := true;
      end;
    end if;

    -- 20. Pinjamannya dibalikkan (sebagai pemilik), lalu hapus lagi.
    perform set_config('role', 'none', true);
    if v_pinjam_ada then
      delete from public.borrowings where student_npm = v_hapus;
    end if;

    perform set_config('role', 'anon', true);
    begin
      perform public.admin_delete_member(v_admin, v_sandi, v_hapus);
      v_hapus_ok := true;
    exception when others then
      v_hapus_ok := false;
      v_catatan_hapus := 'admin_delete_member gagal: ' || left(sqlerrm, 90);
    end;

    perform set_config('role', 'none', true);
    if to_regclass('public.chat_group_members') is not null then
      select count(*) into v_grup_sisa from public.chat_group_members
      where trim(coalesce(npm, '')) = v_hapus;
    end if;

    -- Sekali lagi: pastikan perannya benar-benar kembali sebelum menulis hasil.
    perform set_config('role', 'none', true);
  end if;

  -- ========================================================================
  -- Penulisan hasil, sebagai pemilik
  -- ========================================================================

  if v_catatan like 'akun admin uji%' then
    insert into _cek_fitur values (10, 'Uji perilaku kelola anggota', 'INFO',
      'dilewati: ' || v_catatan);
  elsif v_catatan like 'peran anon%' then
    insert into _cek_fitur values (10, 'Uji perilaku kelola anggota', 'INFO',
      'dilewati: ' || v_catatan || ' (jalankan di SQL Editor Supabase untuk uji penuh)');
  elsif v_kurang is not null then
    insert into _cek_fitur values (10, 'Uji perilaku kelola anggota', 'INFO',
      'dilewati: kolom members wajib diisi tetapi belum diketahui: ' || v_kurang);
  else
    insert into _cek_fitur values (10, 'anon tidak bisa INSERT langsung ke members',
      case when v_tembus_ins then 'GAGAL' else 'LULUS' end,
      case when v_tembus_ins then 'anon berhasil menembus insert langsung'
           else 'ditolak database' end);

    insert into _cek_fitur values (11, 'anon tidak bisa mengubah nama langsung',
      case when v_tembus_upd then 'GAGAL' else 'LULUS' end,
      case when v_tembus_upd then 'anon berhasil menembus update langsung'
           else 'ditolak database' end);

    insert into _cek_fitur values (12, 'Sandi admin salah ditolak',
      case when v_salah_sandi then 'LULUS' else 'GAGAL' end,
      case when v_salah_sandi then 'ditolak'
           else 'DITERIMA — pemeriksaan sandi admin bocor' end);

    insert into _cek_fitur values (13, 'admin_create_member menambah anggota (dipanggil sebagai anon)',
      case when v_anon_bisa then 'LULUS' else 'GAGAL' end,
      coalesce(nullif(v_catatan_buat, ''), 'berhasil, User ID disimpan tanpa spasi'));

    insert into _cek_fitur values (14, 'Anggota baru ber-role Mahasiswa & sandinya hash User ID',
      case when v_role_hasil = 'Mahasiswa'
             and v_sandi_hasil = encode(digest(v_baru, 'sha256'), 'hex')
             and v_sandi_hasil <> v_baru
           then 'LULUS' else 'GAGAL' end,
      'role=' || coalesce(v_role_hasil, 'kosong') || ' · sandi: ' ||
      case when v_sandi_hasil = encode(digest(v_baru, 'sha256'), 'hex')
           then 'hash User ID (bukan teks biasa)'
           else 'BUKAN hash User ID' end);

    insert into _cek_fitur values (15, 'Anggota baru berstatus belum diaktifkan',
      case when v_aktif is null then 'INFO'
           when v_aktif = false then 'LULUS' else 'GAGAL' end,
      case when v_aktif is null then 'member_registration_state tidak ada — dilewati'
           when v_aktif then 'is_activated = true — anggota baru langsung bisa masuk'
           else 'is_activated = false (harus lewat layar Daftar)' end);

    insert into _cek_fitur values (16, 'admin_update_member mengubah nama, bukan role/sandi',
      case when v_nama_sesudah = v_nama_baru
             and v_role_sesudah = 'Mahasiswa'
             and v_sandi_sesus = encode(digest(v_baru, 'sha256'), 'hex')
           then 'LULUS' else 'GAGAL' end,
      'nama=' || coalesce(v_nama_sesudah, 'kosong') ||
      ' · role=' || coalesce(v_role_sesudah, 'kosong') ||
      ' · sandi utuh: ' || case when v_sandi_sesus = encode(digest(v_baru, 'sha256'), 'hex')
                                then 'ya' else 'TIDAK' end ||
      case when v_catatan_ubah = '' then '' else ' · ' || v_catatan_ubah end);

    insert into _cek_fitur values (17, 'Impor borongan melewati User ID yang sudah ada',
      case when v_impor is not null
             and (v_impor ->> 'dibuat') = '1'
             and (v_impor ->> 'dilewati') = '1'
             and v_nama_setelah_impor = v_nama_baru
           then 'LULUS' else 'GAGAL' end,
      coalesce(v_impor::text, 'tidak dijalankan') ||
      ' · nama baris lama: ' || coalesce(v_nama_setelah_impor, 'kosong'));

    insert into _cek_fitur values (18, 'Akun admin tidak bisa dihapus dari aplikasi',
      case when v_admin_hapus then 'LULUS' else 'GAGAL' end,
      case when v_admin_hapus then 'ditolak'
           else 'DITERIMA — pengelola bisa menghapus dirinya sendiri' end);

    insert into _cek_fitur values (19, 'Anggota yang masih meminjam tidak bisa dihapus',
      case when not v_pinjam_ada then 'INFO'
           when v_pinjam_tahan then 'LULUS' else 'GAGAL' end,
      case when not v_pinjam_ada then 'baris pinjaman uji tidak bisa disiapkan'
           when v_pinjam_tahan then 'ditolak selama bukunya belum kembali'
           else 'DITERIMA — buku bisa hilang bersama pemiliknya' end);

    insert into _cek_fitur values (20, 'Hapus anggota membersihkan keanggotaan grupnya',
      case when not v_hapus_ada then 'INFO'
           when v_hapus_ok and (not v_grup_ada or v_grup_sisa = 0) then 'LULUS'
           else 'GAGAL' end,
      case when not v_hapus_ada then 'anggota uji tidak bisa disiapkan'
           when not v_hapus_ok then coalesce(nullif(v_catatan_hapus, ''),
                                             'penghapusan anggota gagal')
           when not v_grup_ada then 'dihapus; keanggotaan grup tidak bisa disiapkan'
           else 'dihapus · ' || v_grup_sisa || ' baris sisa di chat_group_members' end);
  end if;

  -- Sisa baris uji dibersihkan, sebanyak apa pun yang berhasil dibuat.
  begin
    delete from public.members
     where trim(npm) in (v_admin, v_baru, v_hapus, v_pinjam, v_impor_npm, '3499998');
    if to_regclass('public.borrowings') is not null then
      execute 'delete from public.borrowings where student_npm in ($1, $2)'
        using v_hapus, v_pinjam;
    end if;
    if to_regclass('public.chat_group_members') is not null then
      execute 'delete from public.chat_group_members
                where trim(coalesce(npm, '''')) in ($1, $2, $3)'
        using v_hapus, v_pinjam, v_baru;
    end if;
  exception when others then
    null;
  end;
end $$;

-- 21-23. Daftar untuk ditinjau, bukan lulus/gagal.
insert into _cek_fitur
select 21, 'INFO: seluruh kolom members yang masih bisa ditulis anon', 'INFO',
  coalesce(string_agg(column_name, ', ' order by column_name), 'tidak ada')
from information_schema.column_privileges
where table_schema = 'public' and table_name = 'members'
  and grantee = 'anon' and privilege_type = 'UPDATE';

insert into _cek_fitur
select 22, 'INFO: pemilik fungsi (menentukan hak saat security definer)', 'INFO',
  coalesce(string_agg(p.proname || ' -> ' || pg_get_userbyid(p.proowner), ', ' order by p.proname),
           'fungsi tidak ditemukan')
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('is_admin_member', 'admin_create_member', 'admin_update_member',
                    'admin_import_members', 'admin_delete_member');

insert into _cek_fitur
select 23, 'INFO: tabel yang menunjuk anggota lewat teks (riwayat TIDAK ikut terhapus)', 'INFO',
  'borrowings.student_npm, feed_posts.author_id, chat_messages.sender_npm, ' ||
  'chat_group_members.npm, reading_stats.npm — semuanya tanpa foreign key, ' ||
  'jadi namanya berubah menjadi "Tanpa Nama" setelah penghapusan';

-- 24. Hanya muncul bila ada sisa baris uji yang gagal dibersihkan.
insert into _cek_fitur
select 24, 'Tidak ada sisa baris uji di members',
  case when count(*) = 0 then 'LULUS' else 'GAGAL' end,
  count(*) || ' baris sisa'
from public.members
where nama like '\_\_UJI\_%' escape '\';

-- HASIL AKHIR: inilah satu-satunya tabel yang perlu Anda baca.
select no, pemeriksaan, hasil, catatan from _cek_fitur order by no;

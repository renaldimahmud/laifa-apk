-- ============================================================================
-- Keamanan: tutup akses baca kolom `members.password` dari klien.
--
-- CARA PAKAI
--   Jalankan seluruh file ini SEKALI di Supabase -> SQL Editor.
--   Jalankan SEBELUM merilis aplikasi versi baru, karena `login()` versi baru
--   memanggil fungsi verify_member_password di bawah.
--
-- LATAR BELAKANG
--   Anon key tertanam di dalam APK. Sebelum perbaikan ini, siapa pun yang
--   mengekstrak key tersebut bisa membaca kolom `password` SELURUH anggota
--   (sebagian baris bahkan masih menyimpan sandi dalam bentuk teks biasa,
--   mis. sama dengan User ID-nya sendiri).
-- ============================================================================

-- 1. pgcrypto untuk digest() SHA-256
create extension if not exists pgcrypto with schema extensions;

-- 2. Verifikasi kata sandi di sisi server.
--    Menerima SHA-256 dari input ATAU teks biasa (baris lama yang belum
--    di-hash), sehingga tidak ada user yang terpaksa mengganti sandi.
create or replace function public.verify_member_password(
  p_npm text,
  p_password text
)
returns boolean
language sql
security definer
set search_path = public, extensions
as $$
  select exists (
    select 1
    from public.members m
    where m.npm = trim(p_npm)
      and (
        trim(coalesce(m.password, '')) = encode(digest(trim(p_password), 'sha256'), 'hex')
        or trim(coalesce(m.password, '')) = trim(p_password)
      )
  );
$$;

-- 3. Status pendaftaran, tanpa pernah mengembalikan sandi.
--    Dipakai layar Daftar untuk mengetahui apakah akun masih memakai sandi
--    default (kosong atau sama dengan User ID, baik teks maupun hash).
create or replace function public.member_registration_state(p_npm text)
returns table (nama text, is_activated boolean)
language sql
security definer
set search_path = public, extensions
as $$
  select
    coalesce(m.nama, '')::text as nama,
    not (
      trim(coalesce(m.password, '')) = ''
      or trim(m.password) = trim(m.npm)
      or trim(m.password) = encode(digest(trim(m.npm), 'sha256'), 'hex')
    ) as is_activated
  from public.members m
  where m.npm = trim(p_npm);
$$;

-- 4. Cabut hak baca kolom password.
--    PENTING: mencabut satu kolom saja (revoke select (password)) TIDAK cukup
--    selama peran masih memegang grant tingkat tabel — Postgres tetap
--    mengizinkan akses ke semua kolom. Jadi cabut tingkat tabel, lalu
--    berikan kembali hanya kolom yang tidak sensitif.
revoke select on public.members from anon, authenticated;
grant select (npm, nama, role, status, prodi, created_at,
              akses_posting, foto, avatar_url, foto_url)
  on public.members to anon, authenticated;

-- Catatan: bila nanti ada kolom baru di `members` yang perlu dibaca aplikasi,
-- tambahkan kolom itu ke daftar `grant select (...)` di atas.

-- 5. Izinkan klien memanggil kedua fungsi tersebut.
grant execute on function public.verify_member_password(text, text) to anon, authenticated;
grant execute on function public.member_registration_state(text) to anon, authenticated;

-- ============================================================================
-- VERIFIKASI (opsional, jalankan setelahnya)
-- ----------------------------------------------------------------------------
-- Harus GAGAL (permission denied):
--   select password from public.members limit 1;
--
-- Harus tetap berhasil:
--   select npm, nama, foto from public.members limit 1;
--
-- Harus mengembalikan true (akun lama yang sandinya masih teks biasa).
-- Ganti dengan NPM dan sandi akun uji Anda (jangan tulis kredensial asli di sini):
--   select public.verify_member_password('<NPM>', '<sandi-lama>');
-- ============================================================================

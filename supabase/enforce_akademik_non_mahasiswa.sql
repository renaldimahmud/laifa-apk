-- ============================================================================
-- Penjaga sisi-server: kategori 'Akademik' hanya boleh diisi non-mahasiswa.
--
-- CARA PAKAI
--   Jalankan seluruh file ini SEKALI di Supabase -> SQL Editor.
--   Jalankan SETELAH move_student_posts_to_kreatif.sql (agar data lama sudah
--   bersih sebelum aturan ini aktif).
--
-- MENGAPA PERLU
--   Pembatasan di aplikasi (lib/screens/feed_screen.dart) hanya mengatur UI —
--   anon key tertanam di APK, sehingga mahasiswa yang paham teknis masih bisa
--   `insert` langsung lewat API dengan category='Akademik'. Trigger ini
--   menutup celah itu di database.
--
--   Peran TIDAK diambil dari kolom `author_role` yang dikirim klien (bisa
--   dipalsukan), melainkan dari tabel `members` berdasarkan `author_id`
--   (= npm penulis). Bila penulis tidak ada di `members`, dipakai penanda
--   User ID aplikasi: 7 digit = mahasiswa (lihat _resolveRole di
--   feed_screen.dart).
-- ============================================================================

create or replace function public.enforce_akademik_non_mahasiswa()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role text;
  v_digits text;
begin
  -- Hanya aturan ini yang dijaga; kategori lain bebas.
  if lower(coalesce(new.category, '')) <> 'akademik' then
    return new;
  end if;

  v_digits := regexp_replace(coalesce(new.author_id, ''), '[^0-9]', '', 'g');

  select lower(coalesce(m.role, '')) into v_role
  from public.members m
  where trim(m.npm) = trim(coalesce(new.author_id, ''))
  limit 1;

  if v_role is null then
    -- Penulis tidak terdaftar di `members`: pakai penanda User ID aplikasi.
    if length(v_digits) = 7 then
      raise exception 'Kategori Akademik hanya untuk dosen, staf, atau admin.'
        using errcode = 'check_violation';
    end if;
    return new;
  end if;

  if v_role like '%mahasiswa%' then
    raise exception 'Kategori Akademik hanya untuk dosen, staf, atau admin.'
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;

-- Idempoten: aman dijalankan berulang.
drop trigger if exists trg_feed_posts_akademik_guard on public.feed_posts;

create trigger trg_feed_posts_akademik_guard
before insert or update of category, author_id on public.feed_posts
for each row
execute function public.enforce_akademik_non_mahasiswa();

-- Catatan: trigger hanya menyala saat kolom category/author_id ikut diubah.
-- Aksi lain (reaksi, jumlah komentar, edit isi) tidak terpengaruh.

-- ---------------------------------------------------------------------------
-- VERIFIKASI (opsional). Jalankan dalam satu transaksi lalu ROLLBACK, agar
-- tidak meninggalkan data uji.
-- ---------------------------------------------------------------------------
-- begin;
--
--   -- Harus GAGAL dengan 'Kategori Akademik hanya untuk dosen, staf, atau admin.'
--   insert into public.feed_posts
--     (author_name, author_role, author_id, "group", category, content)
--   values
--     ('Uji Mahasiswa', 'Mahasiswa', '1234567', 'Umum', 'Akademik', 'uji');
--
--   -- Harus BERHASIL: mahasiswa memakai kategori Kreatif.
--   insert into public.feed_posts
--     (author_name, author_role, author_id, "group", category, content)
--   values
--     ('Uji Mahasiswa', 'Mahasiswa', '1234567', 'Umum', 'Kreatif', 'uji');
--
-- rollback;
--
-- Ganti '1234567' dengan NPM mahasiswa uji, dan ulangi dengan NPM dosen/staf
-- (author_id dosen) untuk memastikan kategori 'Akademik' tetap DIIZINKAN.

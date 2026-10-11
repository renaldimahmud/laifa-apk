-- ===========================================================================
-- FITUR BALAS PESAN (REPLY) DI OBROLAN PRIBADI & GRUP
--
-- Jalankan SEKALI di Supabase -> SQL Editor, LEBIH DULU daripada merilis
-- aplikasi yang memuat fitur ini. Aman dijalankan berulang kali.
--
-- Sifat berkas ini: HANYA MENAMBAH kolom yang boleh kosong. Tidak ada pesan
-- lama yang tersentuh, tidak ada trigger baru, dan aplikasi versi lama tetap
-- bekerja tanpa perubahan sedikit pun.
--
-- Cara membaca hasilnya: jalankan seluruh berkas, lalu baca HANYA tabel
-- terakhir yang muncul. Semua barisnya harus LULUS sebelum aplikasi dipakai.
-- ===========================================================================


-- ===========================================================================
-- BAGIAN A — KOLOM KUTIPAN
-- ===========================================================================

-- Kutipan disimpan sebagai SALINAN isi pesan asal, bukan rujukan yang harus
-- dicari ulang saat menggambar layar. Dua alasan:
--
--   1. Ruang obrolan hanya memuat 100 pesan terakhir (lihat `limit(100)` di
--      ChatService.getMessagesStream). Pesan asal yang lebih tua dari itu tidak
--      ada di memori, sehingga kutipan yang dirujuk lewat id akan tampil KOSONG.
--   2. Pesan asli bisa DITARIK (unsend) kapan saja. Kutipan yang dirujuk lewat
--      id akan ikut hilang tanpa jejak, padahal yang benar adalah menampilkan
--      keterangan bahwa pesannya sudah ditarik.
--
-- Karena itu juga TIDAK ada foreign key ke chat_messages.id: baris pesan
-- memang dihapus oleh fitur "hapus beberapa pesan" dan "bersihkan obrolan",
-- dan salinan inilah pengganti yang tahan terhadap penghapusan itu.
--
-- PERBEDAAN YANG DISENGAJA, dan perlu dikatakan supaya tidak terbaca sebagai
-- kelalaian: "TARIK" mengosongkan kutipan, "HAPUS" tidak.
--
--   * Tarik = pengirim menarik ucapannya. Niatnya jelas: isinya jangan
--     terbaca lagi di mana pun, termasuk di balasan orang lain yang sudah
--     terlanjur mengutipnya. Karena itu ChatService.unsendMessage ikut
--     menulis 'Pesan ini telah ditarik' ke semua baris ber-reply_to_id sama.
--   * Hapus (tandai beberapa pesan, lalu hapus) = membereskan DAFTAR PESAN,
--     bukan menarik ucapan. Yang dihapus barisnya; kutipan di balasan orang
--     lain sengaja dibiarkan utuh, sebab itu satu-satunya jejak yang tersisa
--     dari pesan yang dibalas — dan menghapusnya berarti balasan orang lain
--     tampil mengutip kekosongan.
--
-- Kalau suatu saat yang diinginkan adalah sebaliknya, ubahnya di
-- ChatService.deleteMultipleMessages: jalankan pembaruan pengosongan yang sama
-- untuk setiap id sebelum barisnya dihapus.
alter table public.chat_messages add column if not exists reply_to_id      text;
alter table public.chat_messages add column if not exists reply_to_sender  text;
alter table public.chat_messages add column if not exists reply_to_preview text;
alter table public.chat_messages add column if not exists reply_to_type    text;

comment on column public.chat_messages.reply_to_id is
  'Id pesan yang dibalas. Disimpan sebagai teks dan TIDAK dirujuk lewat foreign '
  'key: hanya dipakai untuk mencocokkan dengan pesan yang termuat di layar dan '
  'untuk menarik kutipan ketika pesan aslinya di-unsend.';

comment on column public.chat_messages.reply_to_sender is
  'LABEL TAMPILAN pengirim pesan asal — sudah jadi, berupa "Anda" atau nama '
  'orangnya. BUKAN npm. Sengaja disimpan apa adanya supaya tampilan kutipan '
  'tidak bergantung pada pencarian ulang, dan tetap benar walau nama berubah.';

comment on column public.chat_messages.reply_to_preview is
  'Potongan isi pesan asal, sudah dipotong satu baris maksimal 120 huruf. '
  'PENTING: untuk berbagi lokasi isinya HARUS "Lokasi" dan tidak boleh memuat '
  'koordinat maupun tautan peta — fitur tarik-otomatis lokasi 2 jam ada demi '
  'privasi, dan koordinat yang tersalin ke kutipan akan bertahan selamanya.';

comment on column public.chat_messages.reply_to_type is
  'Jenis pesan asal: text | image | file | location | poll | sticker | '
  'deleted. Nilai "deleted" dipasang oleh ChatService.unsendMessage pada semua '
  'balasan yang mengutip pesan yang baru saja ditarik.';

-- Dipakai oleh langkah tarik-kutipan di atas (`... where reply_to_id = ...`).
-- Hanya baris yang benar-benar balasan yang diindeks; sebagian besar baris
-- bernilai NULL dan tidak perlu ikut masuk indeks.
create index if not exists idx_chat_messages_reply_to
  on public.chat_messages (reply_to_id)
  where reply_to_id is not null;


-- ===========================================================================
-- BAGIAN B — PEMERIKSAAN MANDIRI
--   Jalankan berkas ini, lalu baca HANYA tabel terakhir yang muncul.
--   Baris 1-4 harus LULUS. Kalau ada yang GAGAL, JANGAN rilis aplikasinya.
--   Baris 5 boleh INFO: itu daftar hak akses untuk ditinjau, bukan uji lulus.
-- ===========================================================================

drop table if exists _cek_fitur;

create temp table _cek_fitur (
  no          int,
  pemeriksaan text,
  hasil       text,   -- LULUS / GAGAL / INFO
  catatan     text
);

-- 1. Keempat kolom kutipan terpasang.
insert into _cek_fitur
select 1, 'Kolom chat_messages.reply_to_* ada (4 kolom)',
  case when count(*) = 4 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 4 kolom'
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_messages'
  and column_name in ('reply_to_id', 'reply_to_sender',
                      'reply_to_preview', 'reply_to_type');

-- 2. Semuanya boleh kosong. Kalau ada yang NOT NULL, setiap pesan BIASA
--    (yang bukan balasan) akan gagal terkirim — persis kegagalan yang dulu
--    terjadi pada receiver_name saat obrolan grup dipasang.
insert into _cek_fitur
select 2, 'Keempat kolom kutipan boleh kosong (nullable)',
  case when count(*) = 4 then 'LULUS' else 'GAGAL' end,
  count(*) || ' dari 4 kolom nullable — sisanya NOT NULL, pesan biasa akan gagal'
from information_schema.columns
where table_schema = 'public' and table_name = 'chat_messages'
  and column_name in ('reply_to_id', 'reply_to_sender',
                      'reply_to_preview', 'reply_to_type')
  and is_nullable = 'YES';

-- 3. Indeks penarik kutipan ada.
insert into _cek_fitur
select 3, 'Indeks idx_chat_messages_reply_to ada',
  case when count(*) >= 1 then 'LULUS' else 'GAGAL' end,
  count(*) || ' indeks'
from pg_indexes
where schemaname = 'public' and tablename = 'chat_messages'
  and indexname = 'idx_chat_messages_reply_to';

-- 4. Klien masih boleh MENULIS ke chat_messages pada tingkat TABEL.
--
--    Pemeriksaan ini penting dan bukan sekadar formalitas: hak INSERT/UPDATE
--    tingkat KOLOM akan membuat kolom baru di atas TIDAK bisa ditulis, dan
--    setiap balasan gagal dengan galat izin — sementara pesan biasa tetap
--    terkirim, sehingga gejalanya menyesatkan.
insert into _cek_fitur
select 4, 'Grant INSERT & UPDATE tingkat tabel untuk anon/authenticated',
  case when count(distinct privilege_type) = 2 then 'LULUS' else 'GAGAL' end,
  count(distinct privilege_type) || ' dari 2 hak (INSERT, UPDATE) pada tingkat tabel'
from information_schema.table_privileges
where table_schema = 'public' and table_name = 'chat_messages'
  and grantee in ('anon', 'authenticated', 'PUBLIC')
  and privilege_type in ('INSERT', 'UPDATE');

-- 5. Daftar hak akses untuk ditinjau — INFO, bukan lulus/gagal.
insert into _cek_fitur
select 5, 'Daftar hak tulis chat_messages',
  'INFO',
  string_agg(distinct grantee || ':' || privilege_type, ', ' order by grantee || ':' || privilege_type)
from information_schema.table_privileges
where table_schema = 'public' and table_name = 'chat_messages'
  and privilege_type in ('INSERT', 'UPDATE');

-- HASIL AKHIR: inilah satu-satunya tabel yang perlu Anda baca.
select no, pemeriksaan, hasil, catatan
from _cek_fitur
order by no;

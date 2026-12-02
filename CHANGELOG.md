# Catatan Rilis

## [LAIFA 1.0.1+1] — 2026-12-02

Rilis pertama dengan nama **LAIFA**, dipisahkan dari Perpus STIELM.

### Perubahan

- **Rebrand penuh ke LAIFA.** Nama aplikasi Android/iOS/PWA, splash, layar
  login, beranda, pengaturan, notifikasi, dan seluruh teks antarmuka tidak lagi
  memuat nama Perpus STIELM/STIE Latifah Mubarokiyah. `applicationId` dan
  `namespace` Android menjadi `id.laifa.app`; paket Dart menjadi `laifa`.
- **Notifikasi pembaruan otomatis.** Aplikasi memeriksa GitHub Releases
  (`renaldimahmud/laifa-apk`) saat dibuka, lalu menampilkan notifikasi Android
  dan dialog unduh bila ada versi lebih baru. Tombol **Periksa Pembaruan**
  tersedia di Pengaturan dan layar Warta & Notifikasi.
- **Rilis bertag `laifa-v…`.** Pemeriksa hanya menghitung rilis LAIFA, sehingga
  rilis lama Perpus STIELM (v1.0.0–v1.0.14) tidak pernah dianggap lebih baru.
- Firebase/google-services dilepas dari build Android karena aplikasi memakai
  Supabase dan notifikasi lokal.

### Fitur yang ikut dirilis

Seluruh pekerjaan 1.0.15 (poin softskill, verifikasi dosen, pemantauan PPKPT,
dan perbaikan linimasa) ikut masuk ke rilis LAIFA 1.0.1 ini.

## [1.0.15] — termasuk dalam LAIFA 1.0.1

### Fitur Baru

- **Poin softskill mengikuti Parameter Soft Skills STIE Latifah Mubarokiyah.**
  Dropdown kegiatan kini memuat **52 kegiatan resmi** lengkap dengan bobot MAK:
  Tridarma (27), Organisasi Kemahasiswaan (20), dan Pendidikan Tasawuf (5).
  Setiap tingkat ditulis di nama kegiatan — mis. *Penyaji Makalah dalam
  Pertemuan Ilmiah — Internasional (9)* — karena satu kategori hanya punya satu
  dropdown. Poin tetap diambil dari master di server, bukan dari klien.

- **Syarat kelulusan berbeda per prodi: S1 minimal 60 poin, KP/D3 45 poin.**
  Batas tiap kategori tetap 10/15/20, sehingga kelebihan 15 poin S1 bebas
  berasal dari kategori mana pun. Dashboard mahasiswa dan dashboard verifikator
  memakai syarat prodi mahasiswa yang dibuka, bukan syarat bawaan 45. Nilai
  `Syarat` di backend yang lebih rendah dinaikkan ke lantai tersebut.

- **Super admin softskill.** Dosen **Bambang Kurnia Nugraha** mendapat hak
  prerogatif untuk mengubah bobot MAK seluruh kegiatan. Pintu masuknya muncul
  di layar Verifikasi Softskill, dan perubahan hanya berlaku untuk pengajuan
  berikutnya — riwayat yang sudah diputus tidak berubah. Pemeriksaan dilakukan
  di aplikasi **dan** di server GAS (`SOFTSKILL_SUPER_ADMIN`).

- **Tidak ada lagi nilai di atas MAK resmi.** Batas bobot dikunci **1–10** di
  aplikasi maupun server (nilai tertinggi pada parameter adalah 10). Migrasi
  katalog membuang seed lama yang berbobot 15/20 dari master; transaksi lama
  tetap utuh karena menyimpan nama dan poin finalnya sendiri. Pengajuan baru
  dengan bobot di luar batas ditolak server.

- **Hasil review softskill masuk ke notifikasi mahasiswa.** Saat dosen
  menyetujui, meminta revisi, atau menolak, pesan/catatan yang ditulis
  verifikator disimpan ke tabel `notifications` milik mahasiswa. Notifikasi itu
  muncul di lonceng beranda, daftar Warta & Notifikasi, dan balon notifikasi
  Android. Ketukannya langsung membuka dashboard Poin Softskill.

- **Poin terakumulasi otomatis setelah disetujui.** Aplikasi mahasiswa
  mendengarkan notifikasi hasil review; begitu muncul, riwayat softskill
  diambil ulang sehingga total poin bertambah dalam beberapa detik tanpa perlu
  menutup layar. Timer 30 detik menjadi jaring pengaman bila notifikasi gagal
  terkirim.

- **Pemantauan softskill dengan dock ala Apple.** Layar **Pemantauan &
  Pengingat** (dari Verifikasi Softskill) menampilkan seluruh mahasiswa aktif
  beserta total poin, target prodi, dan poin yang masih menunggu. Dock kaca
  buram di bawah membesar saat disentuh kursor dan menyaring **Semua / Belum
  ada / Belum lulus / Lulus**; ikon kelima mengirim pengingat. Admin dapat
  memilih beberapa mahasiswa sekaligus, mengirim pengingat massal, dan melihat
  penanda "Diingatkan" pada baris yang sudah dikirimi.

- **Dock ala Apple di dashboard softskill mahasiswa.** Kartu total, rincian
  kategori, dan riwayat dijangkau lewat dock kaca di dasar layar — **Ringkasan
  / Kategori / Riwayat / Tambah / Segarkan**. Ikon membesar saat disentuh
  kursor, label muncul di atasnya, dan ketukan melompat ke bagian terkait.
  Badge oranye pada ikon Riwayat menunjukkan pengajuan yang masih menunggu
  verifikasi.

- **Pengingat softskill sampai ke notifikasi mahasiswa.** Pengingat ditulis
  dengan nama, poin saat ini, sisa target, dan catatan tambahan. Isinya masuk
  ke tabel `notifications` sebagai `softskill_pengingat`, muncul di lonceng,
  Warta & Notifikasi, dan balon Android, lalu membuka dashboard softskill saat
  diketuk.

- **Percakapan softskill tidak pernah masuk chat privat.** Audit ulang:
  notifikasi `softskill_*` selalu diarahkan ke dashboard Poin Softskill, bukan
  `ChatRoomScreen`. Chat privat tetap hanya bisa dimulai dari daftar obrolan di
  beranda; layar softskill dan pemantauan tidak punya pintu ke sana.

- **Admin akhirnya bisa MENAMBAH anggota, bukan hanya melihatnya.** Halaman
  **Admin > Anggota** kini punya tombol **Tambah Anggota** (satu-satu) dan
  **Impor CSV** (borongan dari berkas). Sebelumnya tidak ada satu pun jalan
  menambah anggota dari aplikasi: layar Daftar hanya *mengaktifkan* User ID yang
  sudah ada di database, dan kalau belum ada jawabannya "User ID tidak ditemukan
  di database kampus" — tanpa jalan keluar selain membuka SQL Editor.

- **Impor CSV yang memperlihatkan berkasnya lebih dulu.** Berkas dari Excel
  sering benar isinya tetapi salah bentuknya, jadi isinya dibaca di perangkat,
  lalu **diperiksa sebelum satu baris pun dikirim**: berapa yang akan
  ditambahkan, berapa User ID yang sudah ada (dilewati), dan baris mana saja yang
  bermasalah beserta alasannya. Yang ditangani, dan masing-masing pernah menjadi
  penyebab data masuk dengan bentuk yang salah tanpa satu pun galat muncul:
  - pemisah `;` dan baris `sep=;` khas Excel Indonesia, koma di dalam tanda
    petik, baris baru di dalam satu sel, BOM, dan akhir baris CRLF;
  - CSV Windows-1252 (bawaan Excel di Windows) dibaca apa adanya, sementara
    berkas "Unicode Text" (UTF-16) **ditolak dengan pesan sebabnya** — kalau
    tidak, ia terbaca sebagai teks ber-NUL dan seluruh berkas tampak kosong;
  - User ID yang berubah jadi notasi ilmiah (`2,10101E+06`) dan angka nol di
    depan yang dimakan Excel **ditolak per baris**, bukan diimpor diam-diam;
  - judul kolom boleh ditulis bebas (`NIM`, `User ID`, `Nama Lengkap`,
    `Jurusan`, `Angkatan`, `Tahun Lulus`, …);
  - program studi dan angkatan yang kosong **diisi dari bentuk NIM**, dan
    tulisan seperti "manajemen s1" diseragamkan menjadi `Manajemen (S1)` —
    nilainya menentukan tab semester di daftar kontak obrolan, dan satu anggota
    dengan ejaan berbeda akan muncul di tab yang salah tanpa ada yang tahu.
  - Sakelar **"Perbarui data yang sudah ada"** (mati secara bawaan) dipakai bila
    berkasnya dimaksudkan untuk *merapikan* data, bukan menambah yang baru.

- **Data anggota bisa diperbaiki**, bukan hanya ditampilkan: nama, program studi,
  dan status akun (Aktif/Nonaktif) kini bisa diubah dari lembar detail anggota.
  Nama yang salah ketik atau program studi yang keliru tidak lagi menuntut
  SQL Editor.

- **Anggota bisa dihapus**, dengan peringatan tegas: jumlah riwayat yang akan
  kehilangan nama pemiliknya dihitung lebih dulu dan disebutkan, dan
  penghapusannya harus dikonfirmasi dengan **mengetik User ID** anggotanya.
  Akun administrator tidak bisa dihapus dari aplikasi, dan anggota yang masih
  memegang buku ditolak sampai bukunya kembali. Riwayat peminjaman, kiriman
  linimasa, dan pesan lama **tidak** ikut terhapus — namanya berubah menjadi
  "Tanpa Nama" — sedangkan keanggotaan grup obrolannya ikut dibersihkan.

### Keamanan & Catatan Pemasangan

- **Jalankan `supabase/admin_member_management.sql` LEBIH DULU daripada merilis
  versi ini.** Selama berkas itu belum dijalankan, tombol Tambah/Ubah/Hapus akan
  menjawab "Fungsi kelola anggota belum ada di database".
- Berkas itu **tidak melonggarkan satu pun hak tulis tabel `members`**. `nama`,
  `prodi`, `npm`, dan `role` tetap tidak bisa ditulis klien; `insert` dan
  `delete` tingkat tabel tetap tidak ada. Semua pekerjaan itu lewat fungsi
  `security definer`, dan **setiap fungsi memeriksa sandi admin di dalam
  database** — inilah pemeriksaan "hanya admin" pertama di proyek ini yang
  benar-benar terjadi di sisi server, bukan hanya di tampilan. Sandinya disimpan
  **hanya di memori** sesi, tidak pernah ditulis ke perangkat, dan diminta sekali
  bila aplikasi sempat ditutup.
- **Dua lubang ditemukan saat pemasangan pertama di Supabase (16 Okt 2026) —
  dan sudah ditambal.** Keduanya tertangkap oleh baris pemeriksaan mandiri
  berkas itu (5, 8, dan 10), bukan oleh pembacaan kode:
  - `anon` ternyata **masih memegang `INSERT`/`DELETE` tingkat tabel pada
    `members`** — sisa pemasangan awal yang tidak pernah tercabut, sebab
    pemeriksaan sebelumnya hanya menyisir `UPDATE`. Selama dua hak itu terbuka,
    siapa pun pemegang anon key bisa menambah/menghapus anggota **langsung ke
    API**, melewati seluruh pemeriksaan sandi admin. Sekarang dicabut (B5b).
    Aman: `grep` atas seluruh `lib/` tidak menemukan satu pun `insert`/`delete`
    pada tabel `members`.
  - **Supabase memasang `ALTER DEFAULT PRIVILEGES`** di schema `public`,
    sehingga setiap fungsi baru langsung diberi hak panggil kepada
    `anon`/`authenticated` secara eksplisit — jadi `revoke … from public` tidak
    menutup `is_admin_member`, dan fungsi itu bisa dipakai menebak-nebak sandi
    admin. Sekarang dicabut eksplisit dari `anon, authenticated` (BAGIAN A).
  - Dibuktikan dua arah di Postgres lokal yang menirukan keadaan produksi:
    versi lama mereproduksi ketiga GAGAL itu kata-per-kata, versi bertambal
    menghasilkan 0 GAGAL dan tetap idempoten.

- **Peran (role) sengaja tidak bisa diubah dari aplikasi.** Anggota baru selalu
  dibuat sebagai `Mahasiswa`, sehingga jalur ini tidak bisa dipakai menaikkan
  peran siapa pun dan penjagaan Forum Alumni utuh. Dosen/staf yang diimpor perlu
  diubah `role`-nya di database — hal itu disebut apa adanya di layar impor dan
  di layar Tambah Anggota.
- **Yang masih terbuka, ditulis terus terang:** siapa pun yang memegang anon key
  dari dalam APK masih bisa mengubah `alumni` dan `password` anggota lewat grant
  lama (A3 `forum_alumni_and_group_chat.sql`). Fitur baru ini tidak menambah
  kebocoran baru, tetapi juga tidak menutup yang itu — penutup yang benar-benar
  rapat tetap Supabase Auth + RLS.
- Berkas pemeriksaan mandiri ikut disertakan di dalam berkas SQL itu (24 baris
  LULUS/GAGAL/INFO), termasuk uji perilaku **sebagai peran `anon` sungguhan**:
  menambah, mengubah, dan menghapus anggota; menolak sandi admin yang salah;
  menolak akun admin; menolak anggota yang masih meminjam. Keadaannya diuji dua
  arah di Postgres sekali pakai: seluruh baris LULUS pada keadaan yang benar, dan
  baris yang tepat berubah menjadi **GAGAL** ketika grant-nya sengaja dihilangkan.

### Perbaikan

- **PWA: foto kiriman lain tidak lagi hilang setelah menutup foto layar penuh.**
  Ketuk salah satu foto pada sebuah kiriman, lalu tekan kembali: foto-foto lain
  di linimasa tampil kosong, sementara foto yang barusan dibuka tetap ada.
  - Sebabnya ada di `cached_network_image` 4.0.4. Saat jalur layar penuh
    ditutup, daftar linimasa dibangun ulang, dan pendengar gambar tiap foto
    dipasang kembali. Paket itu **mendekode ulang** gambar statis pada setiap
    pemasangan pendengar; hasil dekode ulang itulah yang tampil kosong di web —
    paling jelas di Firefox dan Safari, termasuk PWA yang dipasang di iPhone dan
    iPad. Foto yang barusan dibuka lolos karena sudah didekode segar oleh layar
    penuh.
  - `cached_network_image` dinaikkan ke **4.0.6** (batas minimal, bukan sekadar
    versi terkunci). Sejak 4.0.5 gambar statis tidak lagi didekode ulang saat
    pendengar dipasang kembali; 4.0.6 menutup kebocoran frame animasi yang
    tersisa. Tidak ada perubahan API, jadi pemanggil `NetImage` tidak tersentuh.
  - Catatan ini ditambahkan ke kepala `lib/widgets/net_image.dart` supaya batas
    versi itu tidak diturunkan lagi tanpa sengaja: jalur `HttpGet` di berkas itu
    **tidak cukup sendirian** untuk kasus ini.

### Beres-beres

- `AuthService.register()` dihapus: tidak dipanggil siapa pun, dan `insert`-nya
  memang tidak punya hak di database. Dua jalan membuat anggota — salah satunya
  rusak — lebih buruk daripada satu.
- Aturan penamaan program studi dipindahkan ke `lib/utils/prodi_rules.dart`,
  supaya layar admin, daftar kontak obrolan, dan pengurai CSV memakai daftar yang
  sama persis.

### Perubahan sisi server (Supabase — jalankan manual)

- `supabase/softskill_notifications.sql` — memastikan tabel `notifications`
  bisa menampung hasil review softskill: `post_id` boleh kosong (notifikasi
  softskill tidak punya kiriman linimasa), CHECK lama pada `type` dilepas bila
  ada, index polling `(recipient_id, is_read, created_at)` dibuat, dan tabel
  didaftarkan ke publikasi `supabase_realtime` bila tersedia. Berkas ini
  idempoten, tidak mengubah/menghapus data, dan menyertakan pemeriksaan mandiri
  LULUS/GAGAL di bagian akhir.

  Tanpa berkas ini aplikasi tetap berjalan: insert mencoba tanpa `post_id`
  lebih dulu, lalu memakai UUID kosong, lalu teks kosong; penyegaran poin juga
  punya jaring pengaman 30 detik. Yang hilang hanyalah jaminan bentuk tabel dan
  kesegeraan tampilan lonceng.

## [1.0.14+15] — 2026-10-12

### Fitur Baru

- **Kartu barang BUMK di dalam obrolan.** Menekan "Kirim pesan ke penjual" di
  BUMK Marketplace kini membuka ruang obrolan dengan **pertanyaan pembukanya
  sudah tertulis** di kotak ketik — beserta nama dan harga barangnya — disertai
  satu **kartu barang yang terkirim di awal**, supaya penjual tahu barang mana
  yang dimaksud sejak pesan pertama. Sebelumnya obrolannya terbuka kosong dan
  penjual hanya menerima "Halo" tanpa keterangan, padahal satu penjual bisa
  memasang beberapa iklan sekaligus.
  - Drafnya **tidak terkirim sendiri**: yang terkirim harus tetap pesan yang
    dilihat dan disetujui pengirimnya. Ia menghemat pengetikan, bukan
    menggantikan keputusan.
  - Kartunya kecil — foto, nama, dan harga saja. Ia **penanda** barang yang
    sedang dibicarakan, bukan salinan layar produk; keterangan lengkapnya sudah
    ikut terkirim sebagai pesan teks di bawahnya. Mengetuknya membuka rincian
    iklannya, dan rinciannya **diambil ulang dari database**, bukan disalin dari
    ringkasan yang menempel di pesannya — harganya bisa sudah berubah.
  - Iklan yang dihapus penjualnya **tidak menghapus percakapannya**: pesannya
    menunjuk iklan itu lewat rujukan lunak, dan kartunya berubah menjadi
    keterangan "Iklan sudah tidak ada".
  - Pesan kartu **tetap terbaca sebagai pesan teks biasa** oleh aplikasi versi
    lama, oleh daftar obrolan, notifikasi, dan kutipan balasan — yang
    menggemukannya menjadi kartu hanyalah versi aplikasi yang sudah mengenalnya.

- **Daftar kontak obrolan kini bertab.** Tab **Terbaru** berisi seluruh
  percakapan yang benar-benar sudah ada pesannya, berurut waktu, seperti di
  WhatsApp; lalu tab **Grup**; lalu satu tab per semester yang di dalamnya
  dipisah lagi per program studi.
  - Tab yang sedang dibuka diingat sebagai **kunci** tab, bukan nomor urutnya.
    Nomor urut bergeser begitu ada angkatan baru terdaftar, dan tanpa ini
    pilihan pemakainya ikut bergeser tanpa ia minta.
  - Pemisahan Manajemen (S1) / KP (D3) / Manajemen (S2) memakai kolom `prodi`
    di tabel anggota, dan **ditebak dari bentuk NIM** selama kolom itu belum
    terbaca. NIM saja tidak cukup: angkatan 24 dan 25 berisi mahasiswa S1
    maupun S2, sehingga tanpa kolom itu pemisahannya salah tanpa terlihat.
  - Kontak yang program studinya belum diketahui **tetap muncul** di daftar —
    tidak hilang, dan tidak berpindah tab di depan mata pemakainya begitu
    datanya tiba.

- **Mengetuk notifikasi kini membuka tujuannya**, bukan sekadar membuka
  aplikasi di layar terakhir. Balon pesan pribadi membuka ruang obrolannya,
  balon grup membuka grupnya — dan judulnya menyebut **nama grupnya**, sebab
  "di grup" saja tidak menerangkan ruang mana yang harus dibuka — sedangkan
  balon komentar membuka kolom komentar kiriman yang dimaksud.

### Perbaikan

- **Tombol Segarkan di beranda akhirnya benar-benar menyegarkan.** Tombol itu
  dulu hanya memuat ulang daftar buku dan pengumuman, sedangkan halaman
  linimasa — halaman yang sedang dilihat pemakainya — tidak tersentuh sama
  sekali, sehingga terasa mati. Selama bekerja, ikonnya berganti tanda putar,
  ketukan beruntun diabaikan, dan hasilnya diberitahukan lewat pesan singkat,
  supaya "tidak ada kiriman baru" tidak disangka gagal.
- **Ketukan notifikasi saat aplikasi masih mati tidak lagi hilang.** Aplikasi
  yang diluncurkan oleh sebuah ketukan notifikasi tidak melewati jalur yang
  sama dengan ketukan biasa: balasannya tersimpan sebagai maksud peluncuran,
  dan itulah yang kini diperiksa.
- **Notifikasi obrolan dan komentar tidak lagi datang tanpa keterangan.**
  `payload` ternyata diterima tetapi tidak pernah diteruskan ke plugin
  notifikasi, jadi ketukannya memang tidak membawa keterangan apa pun — bukan
  sekadar belum dibaca.
- **Nama grup diambil satu kali untuk semua notifikasi**, bukan satu kueri per
  pesan pada setiap putaran pemeriksaan.
- **Ikon dock diperbesar tanpa menambah tinggi pil.** Ikon tab naik dari 52 ke
  58 px, dan pertambahannya dibayar dengan menurunkan padding di dalam pil,
  sehingga **tinggi pil tidak berubah sedikit pun** dan tidak ada layar yang
  kehilangan ruang. Jarak tepi kiri-kanannya dilebarkan supaya ikonnya merapat
  seperti dock macOS.
- **Foto profil tidak lagi ikut mati bila kolom `prodi` belum terbaca.**
  Permintaan yang menyertakan kolom tanpa hak baca ditolak server SELURUHNYA;
  permintaannya kini mundur ke daftar kolom lama.
- Seluruh ikon laci dan tab **digambar ulang dalam ukuran berkas yang lebih
  kecil**, dan ikon katalog koleksi dibuang bersama menunya yang sudah dihapus.

### Catatan Pemasangan

- **`supabase/chat_product_share.sql` perlu dijalankan lebih dulu** daripada
  merilis aplikasi ini. Berkas itu menambah satu kolom (`product_id`) beserta
  indeks parsialnya; tidak ada pesan lama yang tersentuh, dan aplikasi versi
  lama tetap bekerja tanpa perubahan. Aman dijalankan berulang kali.
  - Tanpa berkas itu, aplikasi **tetap bisa dipakai seperti biasa**: yang gagal
    hanyalah pengiriman kartu barang, dan pemakainya diberi petunjuk ke berkas
    SQL-nya di layar — bukan obrolan yang rusak.
  - Berkas itu sekaligus memeriksa apakah tabel obrolan punya CHECK constraint
    yang menolak nilai `attachment_type = 'produk'`. Bila ada, ia berkata
    **GAGAL** dan mencetak definisi constraint-nya apa adanya untuk ditinjau —
    inilah satu-satunya hal yang bisa membuat kartu barang ditolak server tanpa
    sebab yang jelas di layar.

## [1.0.14+14] — 2026-10-11

### Fitur Baru
- **Forum Alumni di tab Grup.**
  - Grup kelima di daftar partisi linimasa. Isinya kiriman bertema
    **Berita STIELM**, **Silaturahmi**, **Info Bisnis**, dan **Lowongan Kerja**;
    pil kategorinya berbaris seperti grup prodi yang sudah ada — tidak ada
    mekanisme tab baru yang perlu dipelajari.
  - **Semua orang boleh membaca dan berkomentar** di Forum Alumni, tetapi
    hanya alumni — serta Admin, Dosen, dan Staf — yang boleh membuat
    postingan. Mahasiswa aktif yang menekan tombol tulis mendapat keterangan
    bahwa mereka tetap bisa membaca dan berkomentar, bukan pesan "akses
    terbatas" milik grup prodi.
  - Penanda alumni adalah **kolom baru di tabel anggota**, diatur dari
    **Admin › Anggota**: satu sakelar plus isian angkatan dan tahun lulus.
    Anggota yang ber-tanda alumni memperlihatkan lencana kecil di kartu dan
    barisnya di halaman itu.
  - Aturan "hanya alumni yang boleh menulis" **dikunci di database**, bukan
    hanya di tampilan. Anon key tertanam di APK, jadi siapa pun yang paham
    teknis bisa menembak API langsung; sebuah trigger menolak kiriman ke grup
    Forum Alumni yang penulisnya bukan alumni dan bukan pengelola kampus.
  - **Perbaikan bug penyaring grup.** Sebelumnya nama grup diterjemahkan ke
    satu kunci pembanding yang tidak mengenal alumni, sehingga "Forum Alumni"
    dan "Umum" menghasilkan kunci yang sama persis. Akibatnya membuka Forum
    Alumni juga menampilkan seluruh kiriman grup Umum, dan sebaliknya.
    Kesalahan seperti ini tidak muncul sebagai galat — hanya sebagai daftar
    kiriman yang salah. Kini dikunci `test/forum_alumni_rules_test.dart`.
- **Obrolan grup, seperti di WhatsApp.**
  - Siapa pun dapat membuat grup dari tab Obrolan, menjadi **admin grup** itu,
    dan **mengganti nama serta foto grup** kapan saja.
  - Grup muncul **bercampur dengan obrolan pribadi dalam satu daftar** yang
    diurutkan waktu, bukan di bagian terpisah. Barisnya memperlihatkan foto
    grup, nama, jumlah anggota, siapa yang terakhir bicara
    (`Uci: besok kumpul jam 9`), dan lencana merah yang sama dengan obrolan
    pribadi. Pembuat grup ditandai lencana **Admin**.
  - Lembar **Info Grup** memuat foto, jumlah anggota, dan daftar anggotanya.
    Admin bisa menambah anggota, mengeluarkan anggota, dan mengangkat anggota
    lain menjadi admin. Siapa pun bisa keluar dari grup.
  - Pesan grup memakai **seluruh kemampuan ruang obrolan yang sudah ada** —
    teks, foto, berkas, dan lokasi — dan menyebut **nama pengirim** di atas
    gelembungnya.
  - **Status "sudah dibaca" per anggota.** Di grup, status baca tidak lagi
    ditandai pada pesannya (satu penanda pada baris yang dibaca bersama tidak
    bisa mewakili "dibaca 4 dari 7 orang"), melainkan pada keanggotaan
    masing-masing. Karena itu, membuka grup menghapus lencananya hanya untuk
    Anda, tanpa menyentuh anggota lain.
  - Di grup, anggota hanya dapat menyunting, menarik, dan menandai **pesannya
    sendiri**, dan menu "Bersihkan pesan" tidak ditawarkan — perintah itu
    menghapus seluruh riwayat untuk semua anggota, bukan hanya di layar yang
    menekannya.
  - **Obrolan pribadi tidak berubah.** Ruang 1:1 tetap dihitung dari dua User
    ID seperti semula, dan seluruh perilakunya diuji ulang. Kunci ruang grup
    selalu berawalan `group_`, yang tidak mungkin bertabrakan dengan bentuk
    ruang 1:1.
  - Pesan grup kini juga memunculkan balon notifikasi, dibatasi pada pesan
    beberapa menit terakhir agar riwayat lama tidak membanjiri layar saat
    aplikasi dibuka.
- **Balas pesan tertentu, seperti di WhatsApp** — berlaku sama di obrolan
  pribadi maupun grup.
  - **Geser gelembung ke kanan** untuk membalasnya, atau tekan lama lalu pilih
    **Balas** lewat tombol balas di bilah atas (tombol yang sama juga masuk ke
    menu titik-tiga bersama Salin, Edit, dan Tarik). Di web, geseran dengan
    **mouse sengaja diabaikan** supaya menyeret untuk menyeleksi teks tetap
    berfungsi; di PWA sentuh geserannya jalan seperti di ponsel. Tekan lama
    tetap membuka mode tandai pesan seperti semula — tidak ada kebiasaan lama
    yang berpindah tempat.
  - Selama membalas, **panel "Membalas <nama>"** tampil di atas kotak ketik
    dengan potongan isi pesan asal dan tombol ✕ untuk membatalkan. Kursor
    langsung pindah ke kotak ketik begitu Balas ditekan.
  - Pesan yang terkirim **membawa kutipan di dalam gelembungnya** — bilah
    aksen, nama pengirim, dan potongan isinya. Balas pesan sendiri tertulis
    **Anda**; balas pesan orang lain memakai namanya.
  - **Mengetuk kutipan menggulir ke pesan aslinya** dan mengedipkannya
    sekejap. Kalau pesan aslinya sudah di luar 100 pesan terakhir yang dimuat,
    muncul keterangan singkat — bukan diam tanpa penjelasan.
  - **Kutipan tidak pernah membocorkan lokasi.** Berbagi lokasi punya
    tarik-otomatis 2 jam demi privasi; koordinat yang ikut tersalin ke kutipan
    akan bertahan selamanya dan membatalkan fitur itu diam-diam. Karena itu
    kutipan lokasi berbunyi harfiah "Lokasi", dan kutipan gambar tidak pernah
    memuat tautan berkasnya. Dikunci `test/chat_reply_test.dart`.
  - **Menarik pesan ikut menarik kutipannya.** Kutipan pada semua balasan yang
    mengutip pesan itu berubah menjadi "Pesan ini telah ditarik". Tanpa ini,
    mengutip jadi celah untuk mengawetkan isi yang seharusnya sudah hilang.
  - **Balasan yang diketik tepat sebelum pesannya ditarik tidak ikut
    mengawetkannya.** Keadaan pesan asal dibaca ulang saat balasan dikirim,
    bukan dari salinan yang tertangkap ketika tombol Balas ditekan — sebab
    pembersihan kutipan hanya berjalan sekali, persis saat penarikan terjadi.
    Balasan yang pesan asalnya sudah ditarik terkirim **tanpa kutipan**,
    disertai keterangan singkat supaya tidak terbaca seperti aplikasi yang
    mengabaikannya.
  - Kutipan disimpan sebagai **salinan** isi pesan asal, bukan rujukan yang
    dicari ulang. Alasannya: ruang obrolan hanya memuat 100 pesan terakhir dan
    pesan asli bisa ditarik — kutipan yang dirujuk lewat id akan tampil kosong
    justru pada dua keadaan itu.
- **Survei di obrolan grup.** Pertanyaan seperti "setuju masuk kelas jam
  berapa?" tidak lagi harus diketik sebagai pesan biasa lalu tenggelam.
  - **Hanya admin grup** yang melihat ikon survei di bilah lampiran, di
    samping foto dan lokasi. Admin yang membuat **pertanyaan**, daftar **opsi**,
    dan boleh menyalakan **"boleh menulis jawaban sendiri"** — opsi saja,
    tulisan saja, atau keduanya.
  - Survei tampil sebagai **kartu di dalam riwayat obrolan**, dan pertanyaannya
    ikut muncul di **daftar obrolan**, pencarian di dalam ruang, serta balon
    notifikasi — tanpa satu pun perubahan di ketiga tempat itu, karena
    pertanyaannya sekaligus menjadi isi pesannya.
  - **Anggota mengisi** dengan menekan salah satu opsi, dan/atau menulis
    jawabannya sendiri. **Satu orang satu suara**, dan memilih opsi lain
    menggantikan pilihan sebelumnya. Bisa diubah selama survei belum ditutup.
  - **Semua anggota melihat rekapan** — jumlah per opsi beserta bilah
    proporsinya, nama yang memilih tiap opsi, jawaban tertulis beserta nama
    penulisnya, dan catatan "n dari m anggota menjawab".
  - **Admin menyematkan** survei; bilah pertanyaannya bertahan di atas ruang
    obrolan. Mengetuknya membuka lembar berisi kartu yang sama — bukan
    menggulir ke pesannya, sebab menyematkan gunanya menahan survei
    berhari-hari, dan selama itu kartunya pasti sudah tergeser keluar dari 100
    pesan yang dimuat. Tombol "Lihat di riwayat obrolan" tetap ada bila
    pesannya kebetulan masih termuat. Satu grup punya satu survei tersemat.
  - **Admin menutup survei**; rekapan tetap terbaca, tetapi tidak ada lagi yang
    bisa mengisi. Menarik pesan surveinya, atau menghapusnya lewat hapus
    massal, **ikut menutup surveinya**.
  - Aturan hitungannya dikunci `test/poll_tally_test.dart` — termasuk dua
    keadaan yang membuat angkanya berbeda tanpa ada yang sadar: satu orang yang
    memilih opsi **sekaligus** menulis jawaban tetap dihitung satu penjawab,
    dan suara yang menunjuk opsi di luar jangkauan diabaikan, bukan membuat
    kartunya mati. Tata letak kartunya dikunci `test/chat_poll_card_test.dart`,
    termasuk bahwa **ketikan jawaban tidak hilang** saat daftar pesan menyegar
    sendiri tiap 2 detik — kegagalan yang paling mudah lolos karena hanya
    terlihat oleh orang yang sedang mengetik.
  - Penjagaan "hanya admin yang boleh membuat survei" juga **dipasang di
    database**, bersama penolakan suara pada survei yang sudah ditutup. Batas
    keduanya jujur dicatat di `supabase/chat_polls.sql`: anon key ikut
    terpasang di APK, jadi keduanya menahan salah pakai dari dalam aplikasi,
    bukan menahan penyerang.
  - **Satu orang satu suara ditegakkan database**, bukan hanya oleh kode
    aplikasi, lewat indeks unik (survei, pemilih).
- **Bilah ketik obrolan dirapikan: kolom mengetik jadi dua kali lebih lega.**
  - Sebelumnya gambar, lokasi, dan survei masing-masing punya ikon sendiri di
    sebelah kolom ketik. Tiap ikon memakan tepat 48 px, dan di **grup milik
    admin** ketiganya muncul sekaligus — kolom ketiknya tinggal **104 px** di
    layar 360 px, sekitar sepuluh huruf sebelum teksnya bergulir. Tidak ada
    peringatan apa pun; yang terasa hanya kotak ketik yang sesak.
  - Sekarang ikon-ikon itu berkumpul di **satu tombol `+`** yang membuka lembar
    lampiran: **Gambar**, **Lokasi**, dan **Survei** — masing-masing dengan
    label dan keterangan singkatnya. Label sengaja dipakai menggantikan deretan
    ikon telanjang: "Bagikan Lokasi" langsung terbaca, sedangkan ikon peta harus
    ditebak lebih dulu. **Survei hanya muncul untuk admin grup**, karena
    menawarkan pilihan yang pasti ditolak hanya membuat bingung.
  - **Tombol stiker menyatu di dalam kotak ketik**, di tepi kanan — tempat yang
    sama dengan tombol serupa di aplikasi pesan lain. Karena berada di dalam
    kotak, ia tidak lagi mempersempit bilahnya.
  - Hasilnya kolom ketiknya **203 px di layar 360 px** (dari 104 px), dan yang
    lebih penting: **menambah jenis lampiran baru tidak lagi mempersempitnya** —
    cukup menambah satu baris di lembar lampiran. Dikunci
    `test/chat_composer_test.dart` dengan ambang lebar minimum, supaya ikon
    yang menumpuk kembali di luar kolom ketik tertangkap lebih dulu.
- **Stiker di obrolan pribadi dan grup.** Tombol wajah di dalam kotak ketik
  membuka lembar berisi papan stiker; sekali ketuk, stikernya terkirim.
  - **Mengirim stiker sama ringannya dengan mengirim teks** — tanpa unggahan
    berkas, tanpa jeda menunggu. Gambarnya diunggah **sekali** oleh admin, lalu
    setiap pengiriman hanya menuliskan satu baris berisi tautannya. Papan
    stikernya juga hanya dibaca saat lembarnya dibuka, jadi tidak ada tambahan
    lalu lintas data selama orang mengobrol.
  - **Stiker tampil tanpa balon warna**, dengan latar transparannya sendiri —
    bukan gambar yang ditempel di atas kotak biru/putih. Ukurannya mengecil di
    layar sempit supaya tidak menabrak nama pengirim di obrolan grup.
  - **Mengetuk stiker tidak membuka tampilan penuh layar.** Ini sengaja
    berbeda dari lampiran gambar: stiker dibuat untuk dibaca sekilas di dalam
    percakapan, dan memperbesarnya hanya menambah langkah untuk hal yang tidak
    perlu. Menekan lama tetap membuka menu pesan (Balas, Tarik, Hapus), dan
    menggeser gelembung tetap membalas — dua kebiasaan obrolan yang tidak
    berubah. Dikunci `test/chat_sticker_bubble_test.dart` supaya `onTap` tidak
    ditambahkan kembali tanpa sengaja.
  - Stiker **ikut bekerja dengan seluruh fitur obrolan yang sudah ada**: bisa
    dibalas (kutipannya berbunyi "Stiker" berikon), bisa ditarik, ikut muncul di
    daftar obrolan dan notifikasi, dan ikut terhitung sebagai pesan belum
    dibaca. Menu Edit dan Salin Teks sengaja tidak ditawarkan pada stiker.
  - **Hanya admin yang mengunggah stiker** — lewat **Admin › Stiker**. Tidak ada
    unggahan dari mahasiswa, jadi papan stiker tidak bisa dipakai menaruh
    gambar sembarangan. Yang boleh mengirim stiker tentu saja siapa pun.
  - Hanya berkas **WebP, PNG, JPG, atau GIF sampai 512 KB**. Berkas yang
    ditolak diberi tahu sebabnya apa adanya: bukan gambar, terlalu besar, atau
    berkasnya kosong. Format WebP didukung penuh, jadi stiker yang biasa
    dipakai di WhatsApp bisa langsung dipakai di sini.
  - Berkasnya **tidak dihapus** saat stiker dicoret dari papan. Tautan itu
    dipakai ulang oleh semua pesan yang pernah memakai stiker tersebut, dan
    pesan lama tidak bisa disunting lagi — menghapus berkasnya berarti
    mematahkan riwayat obrolan orang lain. Barisnya saja yang hilang.
  - Jenis gambar ditebak dari **isi berkasnya**, bukan dari namanya, dan nama
    berkas dari pengguna **tidak pernah masuk ke jalur penyimpanan**. Dikunci
    `test/sticker_rules_test.dart` — termasuk berkas bernama `.webp` yang
    isinya PDF, yang tanpa aturan ini akan lolos dan tampil sebagai kotak
    kosong di semua orang.
  - Batas siapa yang boleh mengunggah **hanya ditegakkan di tampilan**, bukan
    di database, dan itu dicatat jujur di `supabase/chat_stickers.sql`: proyek
    ini tidak memakai Supabase Auth, jadi status admin tidak ada di sisi server
    untuk diperiksa. Sama persis dengan batas yang sudah dicatat pada survei.
  - Aplikasi versi lama yang belum diperbarui tetap aman: pesan stiker
    tampil sebagai balon bertuliskan "Stiker", bukan kosong dan bukan galat.

### Perbaikan
- **Koordinat lokasi tidak lagi bocor lewat pratinjau dan notifikasi.** Berbagi
  lokasi punya tarik-otomatis 2 jam demi privasi, tetapi teks pesan lokasi
  berisi `"lat,lng"` — dan teks itulah yang dipakai apa adanya di tiga tempat
  yang tidak ikut terkena tarikan:
  - **Daftar obrolan**, baik untuk obrolan pribadi maupun grup, menampilkan
    barisnya sebagai `Anda: -6.912345,107.609876`. Sekarang berbunyi
    `[Lokasi]`.
  - **Notifikasi** — yang terbaca di layar kunci, dan salinannya tetap ada di
    riwayat notifikasi, tempat tarik-otomatis itu tidak menjangkau apa pun.
    Sekarang badan notifikasinya juga berbunyi `[Lokasi]`.
  - Ketiganya memakai aturan yang sama dengan kutipan balasan di
    `lib/utils/chat_reply.dart`: jenis lampiran yang teksnya rahasia disebut
    namanya, bukan isinya.
- **Gambar jaringan yang memakai `Image.network` diganti `NetImage`** di lima
  tempat: gelembung foto obrolan, penampil gambar penuh layar, sampul buku di
  beranda, foto profil di laci beranda, dan pratinjau foto profil di dialog
  foto aman.
  - Di PWA, `Image.network` bergantung pada elemen `<img>` milik mesin Flutter
    yang dikosongkan begitu handle gambarnya dilepas. Akibatnya gambar yang
    masih ditahan `RepaintBoundary` — dan linimasa memang menahannya — tercetak
    **hitam atau hilang** begitu layar dibuka ulang. `NetImage` mengambil
    byte-nya lalu mendekode di Dart, jadi tidak bergantung pada elemen itu.
  - Ini aturan yang sudah lama ditulis di kepala `lib/widgets/net_image.dart`
    sebagai "pintu masuk tunggal untuk seluruh aplikasi". Keempat tempat ini
    adalah sisa yang belum mengikutinya. Setelah perbaikan ini **tidak ada lagi
    `Image.network` di seluruh `lib/`**.
  - Efek sampingan yang menguntungkan: `memCacheWidth`/`memCacheHeight` kini
    benar-benar berlaku, sehingga sampul buku dan foto profil tidak lagi naik
    ke GPU seukuran berkas aslinya.

### Catatan Pemasangan
- Fitur ini **butuh empat berkas SQL dijalankan lebih dulu** di Supabase →
  SQL Editor: `supabase/forum_alumni_and_group_chat.sql`,
  `supabase/chat_reply.sql`, `supabase/chat_polls.sql`, dan
  `supabase/chat_stickers.sql`. Masing-masing menambah kolomnya sendiri dan
  diakhiri dengan **tabel pemeriksaan** — semua barisnya harus `LULUS` sebelum
  rilis.
- `supabase/chat_reply.sql` hanya menambah kolom yang boleh kosong. Tidak ada
  pesan lama yang tersentuh, dan aplikasi versi lama tetap bekerja tanpa
  perubahan. Aman dijalankan berulang kali.
- Begitu pula `supabase/chat_stickers.sql`: tabelnya baru, tidak ada pesan lama
  yang tersentuh. Bila belum dijalankan, obrolan tetap normal — lembar pemilih
  stiker hanya mengatakan belum ada stiker, tanpa galat berkala di ruang
  obrolan. Yang tidak bisa hanyalah menambah stiker dari layar Admin.
  - Berkas ini **perlu dijalankan ulang** bila versinya sudah pernah dipasang:
    sekarang ia juga memasang indeks unik `chat_stickers_image_url_key`, yang
    menahan dua baris menunjuk gambar yang sama saat dua admin mengunggah
    nyaris bersamaan. Aman dijalankan berulang kali. Kalau papannya terlanjur
    memuat stiker kembar, perintah indeksnya akan GAGAL dan berkata apa adanya —
    baris kembarnya perlu dibersihkan lebih dulu.
- Aplikasi sengaja tetap bisa **mengirim pesan biasa walaupun berkas itu belum
  dijalankan**: kolom kutipan hanya ikut dikirim saat memang membalas, jadi
  yang gagal hanyalah balasan — bukan seluruh obrolan. Balasan yang gagal
  menyebutkan kolom `reply_to_` apa adanya, disertai penunjuk ke berkas SQL-nya.
- Aplikasi sengaja tetap bisa **login walaupun berkas itu belum dijalankan**:
  bila kolom `alumni` belum ada, permintaan profil diulang tanpa kolom itu.
  Yang terjadi hanyalah Forum Alumni belum muncul dan menu Buat Grup gagal —
  bukan halaman login yang rusak.
- **Jangan** merilis aplikasi ini lebih dulu daripada SQL-nya, karena
  halaman Admin › Anggota akan meminta kolom yang belum ada.

## [1.0.13+13] — 2026-10-10

### Tampilan
- **Layar linimasa mengikuti mode terang/gelap aplikasi.**
  - Dulu linimasa selalu gelap — warnanya dipatok di
    `lib/theme/feed_palette.dart` — sehingga sakelar mode gelap tidak
    berpengaruh di sana. Paletnya kini punya dua versi: kanvas putih keabu-abuan
    dengan kartu putih di mode terang, kanvas abu tua kebiruan di mode gelap.
    Kartu kiriman tetap bidang mengambang 12 px dari tepi di kedua mode; yang
    berbalik hanya arah kontrasnya — di mode terang pemisahnya bayangan tipis,
    bukan latar yang lebih gelap.
  - Mode gelapnya dilembutkan. Kanvas `0xFF0B0F14` terasa terlalu pekat dan
    menyatu dengan bezel; sekarang `0xFF1B2430`, kartu kiriman `0xFF171E27` jadi
    `0xFF232E3C`, dan tiap lapisan ikut naik satu tingkat. Kontras tiap pasangan
    teks/latar dihitung ulang dan dikunci `test/feed_palette_test.dart`.
  - Sifat `const` pada literal warna di `feed_screen.dart` dilepas (± 140 baris)
    sebab warna baru diketahui saat aplikasi jalan. Yang dikorbankan hanya
    pembangunan ulang objek warna saat widget dibuat — tata letak dan gulirnya
    tidak berubah.
  - Tema per mode disusun dari mode yang diminta, bukan dari palet yang
    kebetulan sedang berlaku. Sebelum diperbaiki, cache `ThemeData` per mode
    bisa terlanjur menyimpan tema terang berisi warna gelap lalu terkunci
    begitu selamanya. Dikunci `test/feed_palette_test.dart`.
  - **Bottom bar (dock kaca) tidak diubah.** Kacanya memang putih dengan
    tulisan gelap, jadi justru paling pas di mode terang, dan di mode gelap
    tetap seperti semula — persis dock macOS.
  - Tab BUMK tetap layar terang tersendiri: `bumk_marketplace_screen.dart`
    memakai warnanya sendiri.
- **Menu titik tiga di Beranda Linimasa punya pintasan "Pengaturan Tampilan".**
  - Isinya sama dengan menu di laci: mode gelap/terang dan bahasa antarmuka.
    Keduanya tersimpan di perangkat, dan pilihannya langsung berlaku ke seluruh
    layar — termasuk linimasa, yang sebelumnya kebal terhadapnya.
  - Layar pengaturannya ikut mode gelap; sebelumnya kartunya selalu putih
    sehingga tampak terbelah saat mode gelap menyala.
  - Ikon menu titik tiga tidak lagi dipatok hitam transparan agar terbaca di
    kedua mode.
- **Font aplikasi menjadi Inter — satu-satunya font teks, tanpa pengecualian.**
  - Enam bobot statis (400–900) di-instance dari berkas variabel resmi Google
    Fonts (`Inter[opsz,wght].ttf`) pada opsz=14, lalu di-subset ke Latin + tanda
    baca + mata uang + panah. Ukurannya ± 60 KB per bobot — Inter memang lebih
    besar daripada Poppins (21 KB), tetapi cakupan karakternya sama persis, jadi
    tidak ada huruf yang mendadak jatuh ke font cadangan. Ukuran sudah
    dirampingkan sejauh bisa tanpa memotong cakupan.
  - Dua tempat yang dulu memaksa `fontFamily: 'monospace'` — koordinat GPS di
    ruang obrolan dan jam besar di layar login — kini ikut Inter.
  - Layar loading PWA di `web/index.html` memuat Inter lewat `@font-face` dari
    berkas yang sama, jadi tidak ada lagi kedipan huruf bawaan sistem sebelum
    Flutter menggambar frame pertamanya.
  - Berkas Poppins dan Plus Jakarta Sans dibiarkan di `assets/fonts/` tetapi
    tidak lagi didaftarkan di `pubspec.yaml`, jadi tidak ikut dibundel.
- **Dock bottom bar: ikon diperbesar, label huruf dihapus.**
  - Ikon tiap tab naik dari 30 ke 52 px, dan tulisan "Beranda / Chat / Shared /
    Grup / BUMK" di bawahnya dihilangkan — kini ikon squircle-nya sendiri yang
    bicara, ala dock macOS.
  - Nama tab tidak hilang dari aplikasi: ia pindah ke tooltip (muncul saat
    kursor menyorot, atau saat ditekan lama di layar sentuh) dan ke semantik
    bawaan Tooltip, jadi pembaca layar tetap membacakannya.
  - Tinggi pil hanya tumbuh 4 px (76 → 80), sebab 18 px bekas baris label
    dipakai ulang oleh ikonnya. Hubungan "ikon besar tapi pil tidak ikut naik"
    itu dikunci `test/dock_metrics_test.dart` lewat `kDockItemContentHeight`.
  - Kacanya dibuat lebih tembus: lapisan putihnya dari 86%→66% jadi 55%→38%,
    dan blur-nya dinaikkan (sigma 22 → 24; di web 12 → 16). Di dock macOS yang
    menahan gambar di belakangnya adalah blur, bukan lapisan putihnya — putih
    yang tebal justru membuat pilnya terbaca sebagai plastik, bukan kaca.
    Konten yang lewat di belakang dock kini tembus samar dan terblur, seperti
    dock asli di atas wallpaper.
- **Laci menu utama bergaya panel macOS.**
  - Panelnya kini kaca: sudut membulat di tepi kanan, `BackdropFilter`
    mengaburkan halaman di belakangnya, garis tepi tipis, dan bayangan lembut.
    Selimut di belakang laci ikut ditipiskan (hitam 54% → 30%) supaya pantulan
    kacanya tidak hilang di balik kegelapan.
  - Ikon menu 26 → 48 px, laci dilebarkan 304 → 320 px supaya label terpanjang
    tetap utuh. Barisnya lebih lega, sorotan kursor kini kotak membulat yang
    ditarik masuk dari tepi (bukan ripel persegi selebar panel seperti bawaan
    Material), dan labelnya naik ke 15,5 px dengan tracking lebih rapat.
  - Foto header dilarutkan ke warna panel di bawahnya. Sebelumnya batas foto
    dan panel adalah garis datar yang memotong laci jadi dua bagian — bagian
    paling kasar dari seluruh panel.
  - Halaman yang sedang dibuka (`Beranda Linimasa` / `Buku Kita`) diberi well
    tipis ala sidebar macOS: penanda posisi, bukan cuma warna hurufnya.
    Latarnya lewat `Material`, bukan `Container` — ripel InkWell digambar di
    kanvas Material terdekat, jadi latar berupa Container justru menutupinya.
  - Pita abu setinggi 7 px antar kelompok diganti garis rambut 1 px, dan warna
    judul kelompoknya digelapkan — abu yang lama hanya mencapai ~3,3:1 di atas
    panel kaca.
  - Panelnya ikut mode terang/gelap. Sebelum ini laci tetap putih menyala di
    mode gelap dan terbaca sebagai lubang bercahaya di tengah linimasa gelap;
    sekarang gradien, teks, panah, garis pemisah, dan warna barisnya beralih ke
    slate tua dengan teks terang — kontras teks utama 13:1, judul kelompok
    5,7:1, diukur di atas panel itu sendiri.
- **Foto profil bisa diketuk di mana-mana.**
  - Avatar di daftar obrolan, komentar, dan profil penjual BUMK membuka pop-up
    foto profil yang sama dengan yang sudah dipakai di linimasa dan kepala
    ruang obrolan. Isinya foto besar, nama, dan User ID.
  - Tag `@Nama` di dalam teks juga sudah membuka pop-up yang sama sejak
    sebelumnya — itu jalur yang berbeda, lewat `MentionText`.
  - Avatar milik sendiri sengaja tidak ikut: di laci, ketukannya sudah berarti
    "ganti foto profil".
  - Mode terang/gelap pop-up-nya kini dibaca dari layar yang membukanya. Dulu
    ruang obrolan selalu mendapat kartu putih, sehingga di mode gelap
    pop-up-nya tampak sebagai lubang bercahaya.
- **Tag `@Nama` selalu biru, tidak lagi bergantung pada lengkapnya indeks.**
  - Sebelumnya tag hanya disorot kalau namanya ada di `MentionNameIndex`, yang
    dibatasi 250 nama paling awal menurut abjad — orang bernama R sampai Z
    praktis tidak pernah masuk, jadi tag yang sah sering tampil polos.
    Sekarang warna tidak bergantung pada data itu; indeks hanya menentukan tag
    mana yang bisa diketuk untuk membuka kartu profil.
  - Indeksnya dinaikkan ke 1000 nama dan `ORDER BY`-nya dilepas (dulu urut
    abjad + `limit(250)`, jadi yang termuat hanya nama berawalan A–C).
- **Lencana centang biru untuk dosen dan staf di daftar obrolan.**
  - Penanda yang sama dengan linimasa dan kepala ruang obrolan, diletakkan
    tepat di sebelah nama.

### Perbaikan
- **Kolom `role` di `chat_profiles` tidak lagi ditimpa jadi 'Mahasiswa'.**
  - `syncUserProfile` punya nilai bawaan `role = 'Mahasiswa'` dan kedua
    pemanggilnya tidak pernah mengirim role, jadi **tiap kali tab obrolan
    dibuka** kolom itu ditimpa untuk semua orang. Pada 2026-10-10 seluruh 95
    baris `chat_profiles` berisi 'Mahasiswa' — termasuk "Ujang Mulyanto"
    (npm 3000) dan "Admin Perpustakaan" — dan itulah sebabnya centang biru
    tidak pernah muncul walau sudah dipasang di linimasa dan ruang obrolan.
  - Sekarang role hanya ditulis kalau benar-benar diketahui, dan pemanggil di
    linimasa mengirim peran aslinya. Terbukti saat diuji: baris npm 2065
    berubah sendiri dari 'Mahasiswa' jadi 'Dosen' begitu aplikasi dibuka.
  - Aturan centang biru kini bersandar pada bentuk User ID (mahasiswa 7 digit;
    dosen 4 digit atau 10 digit NIDN; staf 5 digit; admin berawalan "admin"),
    sebab itulah satu-satunya isi tabel yang bisa dipercaya. Role tetap
    dihormati sebagai penanda positif. Dikunci `test/verified_user_test.dart`.
- **PWA: menu Buku Kita bisa dipakai seperti di APK.**
  - Daftar buku tidak lagi gagal termuat. `BookService` mengirim permintaan ke
    Google Apps Script dengan `Content-Type: application/json`, dan header itu
    memicu preflight CORS (`OPTIONS`) yang dijawab Apps Script tanpa
    `Access-Control-Allow-Origin` — peramban memblokirnya. Di web kini dipakai
    `text/plain;charset=utf-8` (tipe yang diizinkan CORS, jadi tanpa preflight);
    isi body tetap JSON. APK tidak mengenal CORS, header-nya tidak berubah.
  - Membuka buku tidak lagi gagal. Layar detail buku membuat `WebViewController`,
    padahal `webview_flutter` tidak punya implementasi web. Di PWA pembaca PDF
    sekarang memakai iframe (`WebIframe`) yang memuat URL pratinjau Google Drive
    yang sama. Jalur Android/iOS tetap memakai WebView, tidak berubah.
- **PWA: tool penerjemah dan DeepSeek di layar baca buku bisa dipakai.**
  - Gelembung penerjemah dipindah ke AppBar di web. Flutter melukiskan widget di
    atas iframe pembaca, tapi ketukan tetap milik iframe, jadi gelembungnya
    terlihat namun tidak pernah bereaksi. AppBar tidak tertutup iframe sehingga
    ketukan sampai normal. Di Android/iOS gelembung tetap seperti semula.
  - Tombol DeepSeek membuka `chat.deepseek.com` di tab baru peramban. Peramban
    tidak bisa menyematkannya selengkap WebView APK — cookie pihak ketiga
    diblokir di dalam iframe dan Google menolak halaman loginnya dibingkai,
    sehingga sesi DeepSeek tidak akan bertahan. Panel WebView di APK tidak
    berubah.
- **PWA: foto postingan tidak lagi menghitam atau hilang setelah menekan tombol
  kembali.**
  - Di web, `CachedNetworkImage` bawaannya memakai jalur
    `ImageRenderMethodForWeb.HtmlImage`, yang menggantungkan gambar pada elemen
    `<img>`. Mesin Flutter 3.47 masih mengosongkan `src` elemen itu begitu
    handle `ui.Image` Dart terakhir dilepas (`ImageElementImageSource._doClose`,
    flutter/flutter#191800), padahal `SkPicture` yang ditahan RepaintBoundary —
    dan linimasa memang menahannya — masih menyimpan SkImage dari elemen
    tersebut. Saat picture itu di-raster ulang setelah navigasi, teksturnya
    diunggah dari elemen kosong: fotonya tercetak hitam atau tidak tercetak.
  - Di PWA gambar kini diambil sebagai byte lalu didekode (`HttpGet`) sehingga
    menghasilkan SkImage asli, dan `memCacheWidth` ikut berlaku — tekstur GPU
    tidak lagi seukuran berkas asli. Pemilihan jalur ini dipusatkan di
    `lib/widgets/net_image.dart` (`NetImage`), dipakai seluruh layar.
  - Sampul buku dan foto dosen sengaja tetap pada jalur elemen `<img>`:
    `drive.google.com/thumbnail` mengalihkan lintas asal tanpa header CORS,
    sehingga permintaan byte ditolak peramban dan sampulnya akan jadi ikon
    rusak.
  - Pembaca gambar di Android/iOS tidak pernah melihat parameter ini, jadi
    perilaku APK sama sekali tidak berubah.

## [1.0.12+12] — 2026-10-09

### Fitur
- **Sebutan `@Nama` (mention)** di linimasa dan obrolan: saran nama muncul saat
  mengetik `@`, sebutan tersorot biru dan bisa diketuk untuk membuka kartu profil,
  dan notifikasi terkirim hanya kepada civitas yang benar-benar di-tag.
- **Kategori Akademik khusus non-mahasiswa.** Mahasiswa tidak lagi bisa membuat
  postingan kategori `Akademik` — di Beranda maupun semua grup jenjang. Sebagai
  gantinya, mahasiswa memakai kategori `Kreatif` (kini tersedia di grup S1, D3/KP,
  dan S2, bukan hanya Umum). Pill `Akademik` tetap tampil untuk dibaca.

### Perbaikan
- Ketuk foto lawan bicara pada ruang obrolan membuka kartu profil (layar terkunci
  saat pop-up terbuka).
- Ikon PWA memakai logo latifah37, seragam dengan ikon launcher APK.

### Kinerja
- PWA: hilangkan layar putih saat aplikasi dibuka, tambah cache offline.
- PWA: bundel font Poppins, perkecil gambar, bersihkan aset tak terpakai.

### Perubahan sisi server (Supabase — jalankan manual)
- `supabase/move_student_posts_to_kreatif.sql` — memindahkan postingan mahasiswa
  dari kategori `Akademik` ke `Kreatif` (UPDATE, tanpa menghapus).
- `supabase/enforce_akademik_non_mahasiswa.sql` — trigger penjaga: menolak
  `Akademik` dari mahasiswa di level database.
- `supabase/verify_akademik_rules.sql` — skrip pemeriksaan (LULUS/GAGAL).

---

Entri 1.0.12 mencakup seluruh perubahan sejak rilis 1.0.11.

# Softskill — Backend Google Apps Script

Ruang penyimpanan poin softskill untuk menu **Kemahasiswaan**:

- **Google Sheets** — data master kegiatan, pengajuan, syarat poin, dan log verifikasi.
- **Google Drive** — berkas bukti kegiatan (PDF/JPG/PNG, maksimal 4 MB).

Aplikasi Flutter sudah punya kontraknya di `lib/services/softskill_service.dart`.
Selama `ApiConstants.gasSoftskillUrl` masih kosong, aplikasi berjalan di **mode
demo** (data di HP). Setelah URL Web App ditempel, aplikasi otomatis memakai
backend ini.

---

## 1. Pasang (sekali saja)

1. Buka <https://script.google.com> → **New project**.
2. Ganti isi `Code.gs` dengan berkas [Code.gs](Code.gs) ini.
   Buka **Project Settings** → centang **Show `appsscript.json`**, lalu ganti
   isinya dengan [appsscript.json](appsscript.json). Setel zona waktu proyek ke
   `Asia/Jakarta`.
3. Simpan, lalu pilih fungsi **`setupSoftskill`** dan tekan **Run**.
   Izinkan akses Spreadsheet + Drive saat diminta.
   Fungsi ini membuat:
   - spreadsheet **Softskill STIELM — Basis Data** (4 lembar),
   - folder Drive **Softskill STIELM**,
   - contoh 12 kegiatan dan syarat poin bawaan.
   ID spreadsheet & folder disimpan di *Script Properties*.
4. **Deploy → New deployment → Web app**
   - *Description*: `Softskill STIELM v1`
   - *Execute as*: **Me**
   - *Who has access*: **Anyone** (anonymous)
   Salin URL yang berakhiran `/exec`.
5. Tempel URL itu ke `lib/constants/api_constants.dart`:

   ```dart
   static const String gasSoftskillUrl =
       'https://script.google.com/macros/s/XXXXXXXX/exec';
   ```

6. Build ulang aplikasi. Buka **Kemahasiswaan → Poin Softskill**; banner
   "mode demo" seharusnya hilang.

> Setiap kali `Code.gs` diubah: **Deploy → Manage deployments → Edit → New
> version → Deploy**. URL `/exec` tetap sama.

---

## 2. Isi spreadsheet

### `MasterKegiatan`

| Kolom | Isi |
|---|---|
| `id` | Kode unik kegiatan, mis. `TRD-01` |
| `kategori` | `tridarma`, `organisasi`, atau `tasawuf` |
| `nama` | Nama kegiatan yang tampil di dropdown |
| `penyelenggara` | Opsional |
| `poin` | Bilangan bulat > 0. **Poin ini yang dipakai server** |
| `wajib_bukti` | `TRUE`/`FALSE` |
| `boleh_diulang` | `TRUE` bila boleh diajukan berkali-kali di semester sama |
| `prodi` | Kosong = semua prodi; atau `KP (D3)` / `Manajemen (S1)` / `Manajemen (S2)` |
| `aktif` | `FALSE` untuk menyembunyikan kegiatan tanpa menghapus riwayat |

### `Pengajuan`

Dibuat otomatis oleh aplikasi. Jangan mengubah `id`, `poin_diajukan`,
`poin_final`, atau `status` secara manual kecuali benar-benar perlu — log
verifikasi tidak akan ikut tercatat.

### `Syarat`

| `prodi` | `tridarma` | `organisasi` | `tasawuf` | `total` |
|---|---|---|---|---|
| *(kosong)* | 10 | 15 | 20 | 45 |
| `Manajemen (S1)` | 10 | 15 | 20 | 45 |
| `KP (D3)` | 10 | 15 | 20 | 45 |
| `Manajemen (S2)` | 10 | 15 | 20 | 45 |

Baris dengan `prodi` kosong adalah cadangan. Nilai 0/negatif membuat baris
dianggap rusak dan syarat bawaan (10/15/20/45) dipakai.

### `LogVerifikasi`

Jejak setiap keputusan: waktu, transaksi, aksi, poin, catatan, verifikator.

---

## 3. Kontrak aksi

Semua permintaan `POST` JSON, balasan `{ ok: true, data: ... }` atau
`{ ok: false, message: "..." }`.

| `action` | Data dikirim | Balasan `data` |
|---|---|---|
| `softskill_master` | `prodi`, `npm` | `{ kegiatan: [...], syarat: {...} }` |
| `softskill_riwayat` | `npm`, `prodi` | daftar transaksi milik NPM |
| `softskill_progres` | `npm` | `{ tridarma, organisasi, tasawuf }` |
| `softskill_ajukan` | `npm`, `nama`, `prodi`, `kegiatan_id`, `semester`, `tahun_akademik`, `tanggal_kegiatan`, `catatan_mahasiswa`, `bukti_nama`, `bukti_base64` | transaksi baru |
| `softskill_revisi` | `transaksi_id`, `npm`, + kolom yang sama | transaksi yang diperbarui |
| `admin_softskill_antrian` | `verifikator_npm` | semua transaksi, terbaru dulu |
| `admin_softskill_verifikasi` | `transaksi_id`, `verifikator_npm`, `verifikator_nama`, `aksi` (`setujui`/`revisi`/`tolak`), `poin`, `catatan` | transaksi yang diperbarui |

Aturan yang ditegakkan **di server** (bukan hanya di aplikasi):

- Poin, nama kegiatan, dan kategori **selalu** diambil dari `MasterKegiatan`;
  kiriman poin dari klien diabaikan.
- Tanggal kegiatan tidak boleh di masa depan.
- Bukti wajib bila `wajib_bukti = TRUE`; ukuran maksimal 4 MB.
- Kegiatan tidak boleh diajukan dua kali pada semester & tahun akademik yang
  sama, kecuali `boleh_diulang = TRUE` atau pengajuan lama berstatus `ditolak`.
- Verifikasi hanya dari status `menunggu`. Poin disetujui 0..poin diajukan.
  Revisi/penolakan wajib bercatatan minimal 5 karakter.
- Semua penulisan memakai `LockService` agar dua pengajuan tidak bertabrakan.

---

## 4. Batasi verifikator

Secara bawaan siapa pun yang tahu URL bisa memanggil aksi admin. Setelah
pemasangan, isi properti skrip:

**Project Settings → Script Properties → Add property**

| Property | Nilai |
|---|---|
| `SOFTSKILL_ADMIN_NPM` | NPM dosen/admin, dipisah koma. Contoh: `1987654321,admin` |

Bila properti ini diisi, `admin_softskill_antrian` dan
`admin_softskill_verifikasi` hanya menerima `verifikator_npm` yang terdaftar.
Bila kosong, semua pemanggil diterima (hanya untuk pemasangan awal).

---

## 5. Batas keamanan yang perlu diketahui

Aplikasi Flutter belum mengirim token autentikasi ke GAS, sehingga backend ini
**tidak dapat membedakan mahasiswa satu dengan yang lain** selain dari `npm`
yang dikirim aplikasi. Artinya:

- NPM/nama mahasiswa dipercaya dari klien; server hanya memvalidasi bentuk dan
  konsistensi internal (mis. revisi harus milik NPM yang sama).
- Riwayat & progres difilter berdasarkan NPM yang diminta.
- Aksi admin dilindungi allowlist di atas, bukan kata sandi.

Bila nanti diperlukan, langkah berikutnya adalah menambahkan token sesi
(aplikasi mengirim `Authorization`/`token`) dan memverifikasinya di GAS. Poin
dan status verifikasi sudah aman karena tidak pernah dipercaya dari klien.

---

## 6. Pemecahan masalah

| Gejala | Penyebab umum |
|---|---|
| `Spreadsheet belum disiapkan` | `setupSoftskill()` belum dijalankan, atau Script Properties terhapus |
| `Server menjawab 401/403` | Deployment bukan **Anyone**, atau otorisasi belum diberikan |
| `Jawaban server bukan JSON` | URL yang ditempel bukan `/exec`, atau deployment belum versi terbaru |
| Bukti tidak bisa dibuka dosen | Kebijakan Google Workspace melarang `ANYONE_WITH_LINK`; berkas tetap ada di folder Drive dan bisa dibuka lewat akun pemilik |
| Perubahan `Code.gs` tidak berefek | Belum membuat **versi baru** di Manage deployments |
| Data master tidak muncul di aplikasi | Baris `aktif` bernilai `FALSE`, `poin` ≤ 0, atau `prodi` tidak cocok |

Untuk memeriksa cepat, buka URL `/exec` di browser — harus muncul
`{"ok":true,"pesan":"Web App Softskill STIELM aktif.",...}`.

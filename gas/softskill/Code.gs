/**
 * =============================================================================
 * SOFTSKILL STIELM — Web App Google Apps Script
 * =============================================================================
 * Ruang penyimpanan poin softskill di menu Kemahasiswaan.
 *
 * Arsitektur:
 *   Flutter  ──POST JSON──▶  GAS (doPost)  ──▶  Google Sheets  (data)
 *                                          └─▶  Google Drive    (bukti kegiatan)
 *
 * Lembar kerja (dibuat otomatis oleh setupSoftskill):
 *   * MasterKegiatan  — daftar kegiatan & poin yang boleh diajukan
 *   * Pengajuan       — satu baris per pengajuan mahasiswa
 *   * Syarat          — poin minimum kelulusan per program studi
 *   * LogVerifikasi   — jejak setiap keputusan dosen/admin
 *
 * Folder Drive (dibuat otomatis):
 *   Softskill STIELM/<NPM>_<Nama>/<ID>_<nama-berkas>
 *
 * Kontrak balasan:
 *   { ok: true,  data: ... }
 *   { ok: false, message: "..." }
 *
 * CARA PASANG (ringkas — detail di README.md):
 *   1. Buat proyek Apps Script baru, tempel berkas ini.
 *   2. Jalankan setupSoftskill() sekali dari editor (izinkan akses).
 *   3. Deploy → New deployment → Web app
 *        Execute as : Me
 *        Who has access : Anyone (anonymous)
 *   4. Salin URL yang berakhiran /exec ke
 *        lib/constants/api_constants.dart  →  gasSoftskillUrl
 *   5. Build ulang aplikasi.
 *
 * CATATAN KEAMANAN
 *   Web App ini tidak punya autentikasi pengguna (aplikasi Flutter belum
 *   mengirim token). Karena itu:
 *     * Poin SELALU diambil dari sheet MasterKegiatan, tidak pernah dari klien.
 *     * Status verifikasi divalidasi ulang di server (hanya dari "menunggu").
 *     * Isi properti skrip SOFTSKILL_ADMIN_NPM (dipisah koma) untuk membatasi
 *       siapa yang boleh memanggil aksi admin. Contoh: "1987654321,admin".
 *   Bila properti itu kosong, semua pemanggil aksi admin diterima — isilah
 *   segera setelah pemasangan.
 * =============================================================================
 */

const CFG = {
  VERSI: '1.0.0',
  ZONA: 'Asia/Jakarta',

  PROP_SPREADSHEET: 'SOFTSKILL_SPREADSHEET_ID',
  PROP_FOLDER: 'SOFTSKILL_FOLDER_ID',
  PROP_ADMIN_NPM: 'SOFTSKILL_ADMIN_NPM',

  SHEET_MASTER: 'MasterKegiatan',
  SHEET_PENGAJUAN: 'Pengajuan',
  SHEET_SYARAT: 'Syarat',
  SHEET_LOG: 'LogVerifikasi',

  NAMA_FOLDER: 'Softskill STIELM',
  MAKS_BUKTI_BYTES: 4 * 1024 * 1024,
};

const HEADER_MASTER = [
  'id',
  'kategori',
  'nama',
  'penyelenggara',
  'poin',
  'wajib_bukti',
  'boleh_diulang',
  'prodi',
  'aktif',
];

const HEADER_PENGAJUAN = [
  'id',
  'created_at',
  'updated_at',
  'mahasiswa_npm',
  'mahasiswa_nama',
  'prodi',
  'kegiatan_id',
  'kategori',
  'nama_kegiatan',
  'poin_diajukan',
  'poin_final',
  'status',
  'semester',
  'tahun_akademik',
  'tanggal_kegiatan',
  'bukti_url',
  'bukti_nama',
  'bukti_file_id',
  'bukti_mime',
  'bukti_ukuran',
  'catatan_mahasiswa',
  'catatan_verifikator',
  'verifikator_npm',
  'verifikator_nama',
];

const HEADER_SYARAT = ['prodi', 'tridarma', 'organisasi', 'tasawuf', 'total'];

const HEADER_LOG = [
  'waktu',
  'transaksi_id',
  'aksi',
  'poin',
  'catatan',
  'verifikator_npm',
  'verifikator_nama',
];

/** Syarat bawaan bila sheet Syarat kosong/rusak — sama dengan aplikasi. */
const SYARAT_BAWAAN = {
  tridarma: 10,
  organisasi: 15,
  tasawuf: 20,
  total: 45,
};

// =============================================================================
// SETUP — jalankan sekali dari editor Apps Script
// =============================================================================

/**
 * Menyiapkan spreadsheet, folder Drive, header, contoh master, dan syarat.
 * Aman dijalankan berulang: data yang sudah ada tidak ditimpa.
 */
function setupSoftskill() {
  const props = PropertiesService.getScriptProperties();

  // 1. Spreadsheet — pakai yang tertaut bila ada, selain itu buat baru.
  let ss = null;
  const idTersimpan = props.getProperty(CFG.PROP_SPREADSHEET);
  if (idTersimpan) {
    try {
      ss = SpreadsheetApp.openById(idTersimpan);
    } catch (err) {
      ss = null;
    }
  }
  if (!ss) {
    ss = SpreadsheetApp.getActiveSpreadsheet() || SpreadsheetApp.create('Softskill STIELM — Basis Data');
  }
  props.setProperty(CFG.PROP_SPREADSHEET, ss.getId());

  // 2. Folder Drive untuk bukti.
  let folder = null;
  const idFolder = props.getProperty(CFG.PROP_FOLDER);
  if (idFolder) {
    try {
      folder = DriveApp.getFolderById(idFolder);
    } catch (err) {
      folder = null;
    }
  }
  if (!folder) {
    const cocok = DriveApp.getFoldersByName(CFG.NAMA_FOLDER);
    folder = cocok.hasNext() ? cocok.next() : DriveApp.createFolder(CFG.NAMA_FOLDER);
    props.setProperty(CFG.PROP_FOLDER, folder.getId());
  }

  // 3. Pastikan semua lembar & header ada.
  pastikanSemuaSheet_();
  hapusSheetKosong_(ss);

  // 4. Isi contoh data hanya bila masih kosong.
  if (bacaSemua_(CFG.SHEET_MASTER, HEADER_MASTER).length === 0) {
    seedMaster_();
  }
  if (bacaSemua_(CFG.SHEET_SYARAT, HEADER_SYARAT).length === 0) {
    seedSyarat_();
  }

  // 5. Format kolom supaya NPM tidak berubah jadi angka dan tanggal mudah dibaca.
  formatKolom_();

  const hasil = {
    spreadsheetId: ss.getId(),
    spreadsheetUrl: ss.getUrl(),
    folderId: folder.getId(),
    folderUrl: folder.getUrl(),
  };
  Logger.log('=== SETUP SOFTSKILL SELESAI ===');
  Logger.log('Spreadsheet : ' + hasil.spreadsheetUrl);
  Logger.log('Folder bukti: ' + hasil.folderUrl);
  Logger.log('Langkah berikutnya: Deploy → New deployment → Web app.');
  return hasil;
}

/** Membuat/menyempurnakan keempat lembar yang dipakai. */
function pastikanSemuaSheet_() {
  sheet_(CFG.SHEET_MASTER, HEADER_MASTER);
  sheet_(CFG.SHEET_PENGAJUAN, HEADER_PENGAJUAN);
  sheet_(CFG.SHEET_SYARAT, HEADER_SYARAT);
  sheet_(CFG.SHEET_LOG, HEADER_LOG);
}

/** Menghapus sheet bawaan (Sheet1) yang masih kosong. */
function hapusSheetKosong_(ss) {
  const milikKita = [
    CFG.SHEET_MASTER,
    CFG.SHEET_PENGAJUAN,
    CFG.SHEET_SYARAT,
    CFG.SHEET_LOG,
  ];
  ss.getSheets().forEach(function (sh) {
    if (milikKita.indexOf(sh.getName()) >= 0) return;
    if (ss.getSheets().length <= 1) return;
    if (sh.getLastRow() === 0 && sh.getLastColumn() === 0) {
      ss.deleteSheet(sh);
    }
  });
}

function seedMaster_() {
  const contoh = [
    ['TRD-01', 'tridarma', 'Seminar Nasional Keuangan & Perbankan', 'STIE Latifah Mubarokiyah', 10, true, false, '', true],
    ['TRD-02', 'tridarma', 'Workshop Metodologi Riset', 'LPPM STIELM', 8, true, false, '', true],
    ['TRD-03', 'tridarma', 'Pengabdian Masyarakat', 'LPPM STIELM', 15, true, false, '', true],
    ['TRD-04', 'tridarma', 'Magang / Praktik Kerja Lapangan', 'Mitra Industri', 10, true, false, '', true],
    ['ORG-01', 'organisasi', 'Pengurus Himpunan Mahasiswa', 'HIMA', 15, true, false, '', true],
    ['ORG-02', 'organisasi', 'Panitia Kegiatan Kampus', 'Kemahasiswaan', 8, true, false, '', true],
    ['ORG-03', 'organisasi', 'Anggota Unit Kegiatan Mahasiswa', 'UKM', 5, true, false, '', true],
    ['ORG-04', 'organisasi', 'Rapat Anggota Tahunan', 'HIMA', 2, false, true, '', true],
    ['TSW-01', 'tasawuf', 'Pelatihan Tasawuf Angkatan', 'PPKPT', 20, true, false, '', true],
    ['TSW-02', 'tasawuf', 'Kajian Rutin Tasawuf', 'PPKPT', 5, false, true, '', true],
    ['TSW-03', 'tasawuf', 'Retreat Spiritual', 'PPKPT', 10, true, false, '', true],
    ['TSW-04', 'tasawuf', "Khataman Al-Qur'an", 'PPKPT', 5, false, true, '', true],
  ];
  sheet_(CFG.SHEET_MASTER, HEADER_MASTER).getRange(2, 1, contoh.length, HEADER_MASTER.length).setValues(contoh);
}

function seedSyarat_() {
  // Baris pertama (prodi kosong) adalah cadangan untuk prodi yang tidak
  // tercantum. Baris lain boleh disesuaikan admin.
  const contoh = [
    ['', 10, 15, 20, 45],
    ['Manajemen (S1)', 10, 15, 20, 45],
    ['KP (D3)', 10, 15, 20, 45],
    ['Manajemen (S2)', 10, 15, 20, 45],
  ];
  sheet_(CFG.SHEET_SYARAT, HEADER_SYARAT).getRange(2, 1, contoh.length, HEADER_SYARAT.length).setValues(contoh);
}

function formatKolom_() {
  const shPengajuan = sheet_(CFG.SHEET_PENGAJUAN, HEADER_PENGAJUAN);
  const judulP = headerAktual_(shPengajuan, HEADER_PENGAJUAN);
  const tinggi = Math.max(shPengajuan.getMaxRows() - 1, 1);
  ['id', 'mahasiswa_npm', 'kegiatan_id', 'tahun_akademik'].forEach(function (nama) {
    const i = judulP.indexOf(nama);
    if (i >= 0) shPengajuan.getRange(2, i + 1, tinggi, 1).setNumberFormat('@');
  });
  ['created_at', 'updated_at', 'tanggal_kegiatan'].forEach(function (nama) {
    const i = judulP.indexOf(nama);
    if (i >= 0) shPengajuan.getRange(2, i + 1, tinggi, 1).setNumberFormat('yyyy-mm-dd hh:mm:ss');
  });

  const shMaster = sheet_(CFG.SHEET_MASTER, HEADER_MASTER);
  const judulM = headerAktual_(shMaster, HEADER_MASTER);
  ['id', 'kategori'].forEach(function (nama) {
    const i = judulM.indexOf(nama);
    if (i >= 0) shMaster.getRange(2, i + 1, Math.max(shMaster.getMaxRows() - 1, 1), 1).setNumberFormat('@');
  });
}

// =============================================================================
// TITIK MASUK WEB APP
// =============================================================================

function doGet(e) {
  return json_({
    ok: true,
    pesan: 'Web App Softskill STIELM aktif.',
    versi: CFG.VERSI,
    waktu: new Date().toISOString(),
  });
}

function doPost(e) {
  try {
    const payload = bacaPayload_(e);
    const action = teks_(payload.action);
    if (!action) throw new Error('Aksi (action) tidak dikirim.');

    const penangan = {
      softskill_master: softskillMaster_,
      softskill_riwayat: softskillRiwayat_,
      softskill_progres: softskillProgres_,
      softskill_ajukan: softskillAjukan_,
      softskill_revisi: softskillRevisi_,
      admin_softskill_antrian: adminAntrian_,
      admin_softskill_verifikasi: adminVerifikasi_,
    }[action];

    if (!penangan) throw new Error('Aksi tidak dikenal: ' + action);

    const data = penangan(payload);
    return json_({ ok: true, data: data });
  } catch (err) {
    return json_({ ok: false, message: pesanError_(err) });
  }
}

function bacaPayload_(e) {
  if (!e || !e.postData || !e.postData.contents) {
    throw new Error('Body permintaan kosong.');
  }
  try {
    const data = JSON.parse(e.postData.contents);
    if (!data || typeof data !== 'object') throw new Error('bukan objek');
    return data;
  } catch (err) {
    throw new Error('Body permintaan bukan JSON yang sah.');
  }
}

function json_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(
    ContentService.MimeType.JSON
  );
}

function pesanError_(err) {
  const pesan = err && err.message ? err.message : String(err);
  return pesan || 'Terjadi kesalahan pada server.';
}

/** Menjalankan penulisan di bawah kunci agar dua pengajuan tidak bertabrakan. */
function denganKunci_(fn) {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(20000)) {
    throw new Error('Server sedang sibuk. Coba lagi beberapa saat.');
  }
  try {
    return fn();
  } finally {
    lock.releaseLock();
  }
}

// =============================================================================
// AKSI MAHASISWA
// =============================================================================

/** Daftar kegiatan aktif + syarat poin untuk prodi pemanggil. */
function softskillMaster_(p) {
  const prodi = teks_(p.prodi);
  const rows = bacaSemua_(CFG.SHEET_MASTER, HEADER_MASTER);
  const kegiatan = [];

  rows.forEach(function (row) {
    const k = keKegiatan_(row);
    if (!k.aktif) return;
    if (!k.id || !k.nama || k.poin <= 0 || !k.kategori) return;
    if (k.prodi && kunciProdi_(k.prodi) !== kunciProdi_(prodi)) return;
    kegiatan.push(k);
  });

  return {
    kegiatan: kegiatan,
    syarat: syaratUntuk_(prodi),
  };
}

/** Riwayat pengajuan milik satu NPM. */
function softskillRiwayat_(p) {
  const npm = wajib_(p.npm, 'NPM mahasiswa');
  const rows = bacaSemua_(CFG.SHEET_PENGAJUAN, HEADER_PENGAJUAN).filter(function (r) {
    return teks_(r.mahasiswa_npm) === npm;
  });
  return urutTerbaru_(rows.map(keTransaksi_));
}

/** Total poin disetujui per kategori untuk dashboard dosen. */
function softskillProgres_(p) {
  const npm = wajib_(p.npm, 'NPM mahasiswa');
  const hasil = { tridarma: 0, organisasi: 0, tasawuf: 0 };

  bacaSemua_(CFG.SHEET_PENGAJUAN, HEADER_PENGAJUAN).forEach(function (r) {
    if (teks_(r.mahasiswa_npm) !== npm) return;
    if (teks_(r.status).toLowerCase() !== 'disetujui') return;
    const kategori = normalKategori_(r.kategori);
    if (!kategori) return;
    const poin = teks_(r.poin_final) === '' ? angka_(r.poin_diajukan) : angka_(r.poin_final);
    hasil[kategori] += poin;
  });

  hasil.total = hasil.tridarma + hasil.organisasi + hasil.tasawuf;
  return hasil;
}

/** Pengajuan baru. Poin, nama kegiatan, dan kategori diambil dari master. */
function softskillAjukan_(p) {
  return denganKunci_(function () {
    const npm = wajib_(p.npm, 'NPM mahasiswa');
    const siap = siapkanPengajuan_(p);

    const rows = bacaSemua_(CFG.SHEET_PENGAJUAN, HEADER_PENGAJUAN);
    cekDuplikat_(rows, npm, siap.kegiatan, siap.semester, siap.tahun, '');

    const id = idBaru_('SS');
    const bukti = simpanBukti_(p, npm, siap.nama, id, siap.kegiatan, null);
    const sekarang = new Date();

    const baru = {
      id: id,
      created_at: sekarang,
      updated_at: sekarang,
      mahasiswa_npm: npm,
      mahasiswa_nama: siap.nama,
      prodi: siap.prodi,
      kegiatan_id: siap.kegiatan.id,
      kategori: siap.kegiatan.kategori,
      nama_kegiatan: siap.kegiatan.nama,
      poin_diajukan: siap.kegiatan.poin,
      poin_final: '',
      status: 'menunggu',
      semester: siap.semester,
      tahun_akademik: siap.tahun,
      tanggal_kegiatan: teksTanggal_(siap.tanggal),
      bukti_url: bukti.url,
      bukti_nama: bukti.nama,
      bukti_file_id: bukti.fileId,
      bukti_mime: bukti.mime,
      bukti_ukuran: bukti.ukuran,
      catatan_mahasiswa: teks_(p.catatan_mahasiswa),
      catatan_verifikator: '',
      verifikator_npm: '',
      verifikator_nama: '',
    };

    tulisBaris_(CFG.SHEET_PENGAJUAN, HEADER_PENGAJUAN, baru);
    return keTransaksi_(baru);
  });
}

/** Memperbaiki pengajuan yang diminta revisi, lalu mengembalikannya ke antrian. */
function softskillRevisi_(p) {
  return denganKunci_(function () {
    const id = wajib_(p.transaksi_id, 'ID pengajuan');
    const npm = wajib_(p.npm, 'NPM mahasiswa');

    const rows = bacaSemua_(CFG.SHEET_PENGAJUAN, HEADER_PENGAJUAN);
    const asal = rows.filter(function (r) {
      return teks_(r.id) === id;
    })[0];

    if (!asal) throw new Error('Pengajuan tidak ditemukan.');
    if (teks_(asal.mahasiswa_npm) !== npm) {
      throw new Error('Pengajuan ini bukan milik Anda.');
    }
    if (teks_(asal.status).toLowerCase() !== 'revisi') {
      throw new Error('Pengajuan ini tidak sedang dalam status revisi.');
    }

    const siap = siapkanPengajuan_(p);
    cekDuplikat_(rows, npm, siap.kegiatan, siap.semester, siap.tahun, id);

    const buktiLama = {
      url: teks_(asal.bukti_url),
      nama: teks_(asal.bukti_nama),
      fileId: teks_(asal.bukti_file_id),
      mime: teks_(asal.bukti_mime),
      ukuran: angka_(asal.bukti_ukuran),
    };
    const bukti = simpanBukti_(p, npm, siap.nama, id, siap.kegiatan, buktiLama);
    const sekarang = new Date();

    const perubahan = {
      updated_at: sekarang,
      mahasiswa_nama: siap.nama,
      prodi: siap.prodi || teks_(asal.prodi),
      kegiatan_id: siap.kegiatan.id,
      kategori: siap.kegiatan.kategori,
      nama_kegiatan: siap.kegiatan.nama,
      poin_diajukan: siap.kegiatan.poin,
      poin_final: '',
      status: 'menunggu',
      semester: siap.semester,
      tahun_akademik: siap.tahun,
      tanggal_kegiatan: teksTanggal_(siap.tanggal),
      bukti_url: bukti.url,
      bukti_nama: bukti.nama,
      bukti_file_id: bukti.fileId,
      bukti_mime: bukti.mime,
      bukti_ukuran: bukti.ukuran,
      catatan_mahasiswa: teks_(p.catatan_mahasiswa),
      catatan_verifikator: '',
      verifikator_npm: '',
      verifikator_nama: '',
    };

    perbaruiBaris_(CFG.SHEET_PENGAJUAN, HEADER_PENGAJUAN, asal._baris, perubahan);
    return keTransaksi_(gabung_(asal, perubahan));
  });
}

// =============================================================================
// AKSI DOSEN / ADMIN
// =============================================================================

/** Seluruh pengajuan (semua status) untuk layar verifikasi. */
function adminAntrian_(p) {
  cekAdmin_(p.verifikator_npm);
  const rows = bacaSemua_(CFG.SHEET_PENGAJUAN, HEADER_PENGAJUAN);
  return urutTerbaru_(rows.map(keTransaksi_));
}

/**
 * Keputusan verifikasi.
 *   aksi = setujui | revisi | tolak
 * Hanya pengajuan berstatus "menunggu" yang boleh diputus.
 */
function adminVerifikasi_(p) {
  return denganKunci_(function () {
    const id = wajib_(p.transaksi_id, 'ID pengajuan');
    const aksi = teks_(p.aksi).toLowerCase();
    if (['setujui', 'revisi', 'tolak'].indexOf(aksi) < 0) {
      throw new Error('Aksi verifikasi tidak sah.');
    }

    const verifikatorNpm = wajib_(p.verifikator_npm, 'NPM verifikator');
    cekAdmin_(verifikatorNpm);
    const verifikatorNama = teks_(p.verifikator_nama) || 'Dosen';
    const catatan = teks_(p.catatan);

    const rows = bacaSemua_(CFG.SHEET_PENGAJUAN, HEADER_PENGAJUAN);
    const asal = rows.filter(function (r) {
      return teks_(r.id) === id;
    })[0];

    if (!asal) throw new Error('Pengajuan tidak ditemukan.');
    if (teks_(asal.status).toLowerCase() !== 'menunggu') {
      throw new Error(
        'Pengajuan ini sudah diputus (status: ' + teks_(asal.status) + ').'
      );
    }

    const poinDiajukan = angka_(asal.poin_diajukan);
    let poinFinal = '';
    let statusBaru = '';

    if (aksi === 'setujui') {
      poinFinal =
        p.poin === null || p.poin === undefined || teks_(p.poin) === ''
          ? poinDiajukan
          : angka_(p.poin);
      if (poinFinal < 0 || poinFinal > poinDiajukan) {
        throw new Error(
          'Poin disetujui harus antara 0 dan ' + poinDiajukan + '.'
        );
      }
      statusBaru = 'disetujui';
    } else {
      if (catatan.length < 5) {
        throw new Error(
          'Catatan minimal 5 karakter untuk ' +
            (aksi === 'revisi' ? 'revisi' : 'penolakan') +
            '.'
        );
      }
      statusBaru = aksi === 'revisi' ? 'revisi' : 'ditolak';
    }

    const sekarang = new Date();
    const perubahan = {
      updated_at: sekarang,
      status: statusBaru,
      poin_final: poinFinal,
      catatan_verifikator: catatan,
      verifikator_npm: verifikatorNpm,
      verifikator_nama: verifikatorNama,
    };

    perbaruiBaris_(CFG.SHEET_PENGAJUAN, HEADER_PENGAJUAN, asal._baris, perubahan);
    tulisBaris_(CFG.SHEET_LOG, HEADER_LOG, {
      waktu: sekarang,
      transaksi_id: id,
      aksi: aksi,
      poin: poinFinal,
      catatan: catatan,
      verifikator_npm: verifikatorNpm,
      verifikator_nama: verifikatorNama,
    });

    return keTransaksi_(gabung_(asal, perubahan));
  });
}

// =============================================================================
// VALIDASI PENGAJUAN
// =============================================================================

/**
 * Memvalidasi isian yang datang dari klien dan mengambil data resmi kegiatan
 * dari master.
 */
function siapkanPengajuan_(p) {
  const siap = {
    nama: wajib_(p.nama, 'Nama mahasiswa'),
    prodi: teks_(p.prodi),
    kegiatan: null,
    semester: angka_(p.semester),
    tahun: wajib_(p.tahun_akademik, 'Tahun akademik'),
    tanggal: tanggal_(p.tanggal_kegiatan),
  };

  if (!siap.tanggal) throw new Error('Tanggal kegiatan tidak sah.');
  if (!tidakMasaDepan_(siap.tanggal)) {
    throw new Error('Tanggal kegiatan tidak boleh di masa depan.');
  }
  if (siap.semester < 1 || siap.semester > 14) {
    throw new Error('Semester harus antara 1 dan 14.');
  }

  siap.kegiatan = cariKegiatan_(wajib_(p.kegiatan_id, 'Kegiatan'));
  if (!siap.kegiatan) throw new Error('Kegiatan tidak ditemukan pada master.');
  if (!siap.kegiatan.aktif) throw new Error('Kegiatan ini sudah tidak aktif.');
  if (siap.kegiatan.poin <= 0) throw new Error('Poin kegiatan tidak sah.');
  if (
    siap.kegiatan.prodi &&
    kunciProdi_(siap.kegiatan.prodi) !== kunciProdi_(siap.prodi)
  ) {
    throw new Error('Kegiatan ini tidak tersedia untuk program studi Anda.');
  }

  return siap;
}

function cekDuplikat_(rows, npm, kegiatan, semester, tahun, idKecuali) {
  if (kegiatan.boleh_diulang) return;

  const sudahAda = rows.some(function (r) {
    if (idKecuali && teks_(r.id) === idKecuali) return false;
    if (teks_(r.mahasiswa_npm) !== npm) return false;
    if (teks_(r.kegiatan_id) !== kegiatan.id) return false;
    if (angka_(r.semester) !== semester) return false;
    if (teks_(r.tahun_akademik) !== tahun) return false;
    return teks_(r.status).toLowerCase() !== 'ditolak';
  });

  if (sudahAda) {
    throw new Error('Kegiatan ini sudah diajukan untuk semester yang sama.');
  }
}

// =============================================================================
// GOOGLE DRIVE — BUKTI
// =============================================================================

/**
 * Menyimpan bukti base64 ke folder Drive mahasiswa.
 * [buktiLama] dipertahankan bila revisi tidak melampirkan berkas baru.
 */
function simpanBukti_(p, npm, nama, idTransaksi, kegiatan, buktiLama) {
  const lama = buktiLama || {};
  const base64 = teks_(p.bukti_base64).replace(/^data:[^;]+;base64,/, '').replace(/\s/g, '');

  if (!base64) {
    if (kegiatan && kegiatan.wajib_bukti) {
      if (lama.fileId) return lama;
      throw new Error('Bukti kegiatan wajib dilampirkan.');
    }
    return lama.fileId
      ? lama
      : { url: '', nama: '', fileId: '', mime: '', ukuran: 0 };
  }

  let blob;
  try {
    blob = Utilities.newBlob(Utilities.base64Decode(base64));
  } catch (err) {
    throw new Error('Bukti tidak dapat dibaca (data base64 rusak).');
  }

  const ukuran = blob.getBytes().length;
  if (ukuran <= 0) throw new Error('Berkas bukti kosong.');
  if (ukuran > CFG.MAKS_BUKTI_BYTES) {
    throw new Error('Ukuran bukti melebihi 4 MB.');
  }

  const namaBersih = namaBerkasAman_(p.bukti_nama);
  const mime = mimeDariNama_(namaBersih);
  const namaFile = idTransaksi + '_' + namaBersih;

  const folder = folderBukti_(npm, nama);
  const file = folder.createFile(blob.setName(namaFile).setContentType(mime));

  try {
    file.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.VIEW);
  } catch (err) {
    // Kebijakan domain kadang melarang tautan publik; berkas tetap tersimpan
    // dan dosen masih bisa membukanya dari Drive.
    Logger.log('Tidak bisa membuka akses publik ' + file.getId() + ': ' + err);
  }

  return {
    url: file.getUrl(),
    nama: namaBersih,
    fileId: file.getId(),
    mime: mime,
    ukuran: ukuran,
  };
}

function folderBukti_(npm, nama) {
  const root = folderRoot_();
  const sub = slug_(npm + '_' + nama).substring(0, 80) || 'Tanpa_Nama';
  const cocok = root.getFoldersByName(sub);
  return cocok.hasNext() ? cocok.next() : root.createFolder(sub);
}

function folderRoot_() {
  const props = PropertiesService.getScriptProperties();
  const id = props.getProperty(CFG.PROP_FOLDER);
  if (id) {
    try {
      return DriveApp.getFolderById(id);
    } catch (err) {
      // Folder dihapus/dipindah — buat ulang di bawah.
    }
  }
  const cocok = DriveApp.getFoldersByName(CFG.NAMA_FOLDER);
  const folder = cocok.hasNext() ? cocok.next() : DriveApp.createFolder(CFG.NAMA_FOLDER);
  props.setProperty(CFG.PROP_FOLDER, folder.getId());
  return folder;
}

function namaBerkasAman_(nama) {
  let n = teks_(nama).replace(/[\\/:*?"<>|]/g, '_').replace(/\s+/g, ' ').trim();
  if (!n) n = 'bukti';
  if (n.length > 120) {
    const titik = n.lastIndexOf('.');
    n = titik > 0 ? n.substring(0, 110) + n.substring(titik) : n.substring(0, 120);
  }
  return n;
}

function mimeDariNama_(nama) {
  const ext = teks_(nama).toLowerCase().split('.').pop();
  if (ext === 'pdf') return 'application/pdf';
  if (ext === 'jpg' || ext === 'jpeg') return 'image/jpeg';
  if (ext === 'png') return 'image/png';
  return 'application/octet-stream';
}

// =============================================================================
// AKSES LEMBAR
// =============================================================================

function spreadsheet_() {
  const props = PropertiesService.getScriptProperties();
  const id = props.getProperty(CFG.PROP_SPREADSHEET);
  if (id) {
    try {
      return SpreadsheetApp.openById(id);
    } catch (err) {
      throw new Error(
        'Spreadsheet softskill tidak dapat dibuka. Jalankan setupSoftskill() lagi.'
      );
    }
  }
  const aktif = SpreadsheetApp.getActiveSpreadsheet();
  if (aktif) {
    props.setProperty(CFG.PROP_SPREADSHEET, aktif.getId());
    return aktif;
  }
  throw new Error(
    'Spreadsheet belum disiapkan. Jalankan setupSoftskill() sekali dari editor Apps Script.'
  );
}

function sheet_(nama, headers) {
  const ss = spreadsheet_();
  let sh = ss.getSheetByName(nama);
  if (!sh) sh = ss.insertSheet(nama);

  if (sh.getLastRow() === 0) {
    sh.getRange(1, 1, 1, headers.length).setValues([headers]).setFontWeight('bold');
    sh.setFrozenRows(1);
    return sh;
  }

  // Tambahkan kolom yang belum ada tanpa menggeser data lama.
  const judul = headerAktual_(sh, headers);
  const kurang = headers.filter(function (h) {
    return judul.indexOf(h) < 0;
  });
  if (kurang.length > 0) {
    sh.getRange(1, judul.length + 1, 1, kurang.length)
      .setValues([kurang])
      .setFontWeight('bold');
    sh.setFrozenRows(1);
  }
  return sh;
}

/** Header aktual lembar, dirapikan. */
function headerAktual_(sh, headers) {
  const lebar = Math.max(sh.getLastColumn(), headers.length);
  return sh.getRange(1, 1, 1, lebar).getValues()[0].map(teks_);
}

/** Membaca semua baris berisi data sebagai objek berkunci header. */
function bacaSemua_(nama, headers) {
  const sh = sheet_(nama, headers);
  const terakhir = sh.getLastRow();
  if (terakhir < 2) return [];

  const lebar = Math.max(sh.getLastColumn(), headers.length);
  const nilai = sh.getRange(1, 1, terakhir, lebar).getValues();
  const judul = nilai[0].map(teks_);
  const hasil = [];

  for (let i = 1; i < nilai.length; i++) {
    const isi = nilai[i];
    let adaIsi = false;
    const obj = { _baris: i + 1 };
    for (let j = 0; j < judul.length; j++) {
      if (!judul[j]) continue;
      obj[judul[j]] = isi[j];
      if (teks_(isi[j]) !== '') adaIsi = true;
    }
    if (adaIsi) hasil.push(obj);
  }
  return hasil;
}

function tulisBaris_(nama, headers, obj) {
  const sh = sheet_(nama, headers);
  const baris = headers.map(function (h) {
    return nilaiSel_(obj[h]);
  });
  sh.appendRow(baris);
  return sh.getLastRow();
}

function perbaruiBaris_(nama, headers, nomorBaris, perubahan) {
  const sh = sheet_(nama, headers);
  const lebar = Math.max(sh.getLastColumn(), headers.length);
  const judul = sh.getRange(1, 1, 1, lebar).getValues()[0].map(teks_);
  const nilai = sh.getRange(nomorBaris, 1, 1, lebar).getValues()[0];

  for (let i = 0; i < judul.length; i++) {
    const kunci = judul[i];
    if (kunci && Object.prototype.hasOwnProperty.call(perubahan, kunci)) {
      nilai[i] = perubahan[kunci];
    }
    // Tulis ulang lewat penyaring yang sama supaya teks berawalan "=" tidak
    // berubah menjadi formula saat disimpan kembali.
    nilai[i] = nilaiSel_(nilai[i]);
  }

  sh.getRange(nomorBaris, 1, 1, lebar).setValues([nilai]);
}

/**
 * Menyiapkan nilai sel: Date/angka/boolean dibiarkan, teks yang berawalan
 * "=", "+", "-", atau "@" diberi awalan apostrof agar tidak dieksekusi sebagai
 * formula (mis. catatan mahasiswa).
 */
function nilaiSel_(nilai) {
  if (nilai === null || nilai === undefined) return '';
  if (nilai instanceof Date) return nilai;
  if (typeof nilai === 'number' || typeof nilai === 'boolean') return nilai;
  const teks = String(nilai);
  if (/^[=+\-@]/.test(teks)) return "'" + teks;
  return teks;
}

// =============================================================================
// PEMBACA DATA
// =============================================================================

function keKegiatan_(row) {
  return {
    id: teks_(row.id),
    kategori: normalKategori_(row.kategori),
    nama: teks_(row.nama),
    penyelenggara: teks_(row.penyelenggara),
    poin: angka_(row.poin),
    wajib_bukti: boolean_(row.wajib_bukti, true),
    boleh_diulang: boolean_(row.boleh_diulang, false),
    prodi: teks_(row.prodi),
    aktif: boolean_(row.aktif, true),
  };
}

function keTransaksi_(row) {
  return {
    id: teks_(row.id),
    mahasiswa_npm: teks_(row.mahasiswa_npm),
    mahasiswa_nama: teks_(row.mahasiswa_nama),
    prodi: teks_(row.prodi),
    kegiatan_id: teks_(row.kegiatan_id),
    kategori: normalKategori_(row.kategori),
    nama_kegiatan: teks_(row.nama_kegiatan),
    poin_diajukan: angka_(row.poin_diajukan),
    poin_final: poinFinal_(row.poin_final),
    status: teks_(row.status).toLowerCase() || 'menunggu',
    semester: angka_(row.semester, 1),
    tahun_akademik: teks_(row.tahun_akademik) || '-',
    tanggal_kegiatan: tanggalKegiatan_(row.tanggal_kegiatan),
    bukti_url: teks_(row.bukti_url),
    bukti_nama: teks_(row.bukti_nama),
    catatan_mahasiswa: teks_(row.catatan_mahasiswa),
    catatan_verifikator: teks_(row.catatan_verifikator),
    verifikator_nama: teks_(row.verifikator_nama),
    created_at: iso_(row.created_at),
    updated_at: iso_(row.updated_at),
  };
}

function cariKegiatan_(id) {
  const kunci = teks_(id);
  const rows = bacaSemua_(CFG.SHEET_MASTER, HEADER_MASTER);
  for (let i = 0; i < rows.length; i++) {
    if (teks_(rows[i].id) === kunci) return keKegiatan_(rows[i]);
  }
  return null;
}

function syaratUntuk_(prodi) {
  const rows = bacaSemua_(CFG.SHEET_SYARAT, HEADER_SYARAT);
  const kunci = kunciProdi_(prodi);
  let cadangan = null;

  for (let i = 0; i < rows.length; i++) {
    const r = rows[i];
    const kunciBaris = kunciProdi_(r.prodi);
    if (kunciBaris === '' && !cadangan) cadangan = r;
    if (kunci !== '' && kunciBaris === kunci) return bacaSyarat_(r);
  }

  return cadangan ? bacaSyarat_(cadangan) : SYARAT_BAWAAN;
}

function bacaSyarat_(row) {
  const hasil = {
    tridarma: angka_(row.tridarma),
    organisasi: angka_(row.organisasi),
    tasawuf: angka_(row.tasawuf),
    total: angka_(row.total),
  };
  // Baris separuh jangan membuat semua mahasiswa "lulus".
  if (hasil.tridarma <= 0 || hasil.organisasi <= 0 || hasil.tasawuf <= 0 || hasil.total <= 0) {
    return SYARAT_BAWAAN;
  }
  return hasil;
}

// =============================================================================
// BANTUAN UMUM
// =============================================================================

function cekAdmin_(npm) {
  const daftar = teks_(PropertiesService.getScriptProperties().getProperty(CFG.PROP_ADMIN_NPM))
    .split(',')
    .map(function (s) {
      return teks_(s).toLowerCase();
    })
    .filter(function (s) {
      return s !== '';
    });

  // Belum dikonfigurasi: izinkan supaya pemasangan awal tidak terkunci.
  if (daftar.length === 0) return;

  const pemanggil = teks_(npm).toLowerCase();
  if (!pemanggil || daftar.indexOf(pemanggil) < 0) {
    throw new Error('Akun ini tidak berwenang memverifikasi pengajuan.');
  }
}

function wajib_(nilai, label) {
  const teks = teks_(nilai);
  if (!teks) throw new Error(label + ' wajib diisi.');
  return teks;
}

function teks_(nilai) {
  if (nilai === null || nilai === undefined) return '';
  return String(nilai).trim();
}

function angka_(nilai, bawaan) {
  const kosong = bawaan === undefined ? 0 : bawaan;
  if (nilai === null || nilai === undefined || nilai === '') return kosong;
  if (typeof nilai === 'number' && isFinite(nilai)) return Math.round(nilai);
  const bersih = String(nilai).trim().replace(',', '.');
  const n = Number(bersih);
  return isFinite(n) ? Math.round(n) : kosong;
}

function boolean_(nilai, bawaan) {
  if (nilai === null || nilai === undefined || nilai === '') return bawaan;
  if (typeof nilai === 'boolean') return nilai;
  const teks = String(nilai).trim().toLowerCase();
  if (['true', '1', 'ya', 'y', 'aktif', 'yes'].indexOf(teks) >= 0) return true;
  if (['false', '0', 'tidak', 'n', 'nonaktif', 'no'].indexOf(teks) >= 0) return false;
  return bawaan;
}

function poinFinal_(nilai) {
  if (nilai === null || nilai === undefined) return null;
  const teks = teks_(nilai);
  return teks === '' ? null : angka_(nilai);
}

/**
 * Waktu lokal TANPA akhiran "Z".
 *
 * Kalau dikirim sebagai ISO/UTC, DateTime.parse di Flutter menghasilkan waktu
 * UTC, lalu `.day` bisa menampilkan tanggal yang mundur satu hari untuk WIB.
 * Format tanpa zona dibaca Flutter sebagai waktu lokal perangkat.
 */
function iso_(nilai) {
  if (nilai === null || nilai === undefined || nilai === '') return null;
  let d;
  if (nilai instanceof Date && !isNaN(nilai.getTime())) {
    d = nilai;
  } else {
    d = new Date(String(nilai));
  }
  if (isNaN(d.getTime())) return null;
  return Utilities.formatDate(d, CFG.ZONA, "yyyy-MM-dd'T'HH:mm:ss");
}

/** Tanggal kegiatan dikirim sebagai "yyyy-MM-dd", tanpa jam dan tanpa zona. */
function tanggalKegiatan_(nilai) {
  if (nilai === null || nilai === undefined || nilai === '') return null;
  const d = tanggal_(nilai);
  return d ? Utilities.formatDate(d, CFG.ZONA, 'yyyy-MM-dd') : null;
}

/** Tanggal lokal untuk disimpan di sel. */
function teksTanggal_(tanggal) {
  return Utilities.formatDate(tanggal, CFG.ZONA, 'yyyy-MM-dd');
}

function tanggal_(nilai) {
  if (nilai instanceof Date && !isNaN(nilai.getTime())) return nilai;
  const teks = teks_(nilai);
  if (!teks) return null;

  // "yyyy-MM-dd" harus dibaca sebagai tanggal lokal. new Date("yyyy-MM-dd")
  // diperlakukan sebagai UTC oleh JavaScript dan bisa bergeser satu hari.
  const khusus = teks.match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (khusus) {
    const d = new Date(Number(khusus[1]), Number(khusus[2]) - 1, Number(khusus[3]));
    if (!isNaN(d.getTime())) return d;
  }

  const iso = new Date(teks);
  if (!isNaN(iso.getTime())) return iso;

  const m = teks.match(/^(\d{1,2})[\/-](\d{1,2})[\/-](\d{4})$/);
  if (m) {
    const d = new Date(Number(m[3]), Number(m[2]) - 1, Number(m[1]));
    if (!isNaN(d.getTime())) return d;
  }
  return null;
}

/** Tanggal kegiatan tidak boleh setelah hari ini (zona Asia/Jakarta). */
function tidakMasaDepan_(tanggal) {
  const t = Utilities.formatDate(tanggal, CFG.ZONA, 'yyyy-MM-dd');
  const n = Utilities.formatDate(new Date(), CFG.ZONA, 'yyyy-MM-dd');
  return t <= n;
}

/**
 * Kunci pembanding prodi: huruf kecil tanpa spasi/tanda baca.
 * Menyamakan "KP (D3)" dengan "kp d3" — sama seperti aturan di aplikasi.
 */
function kunciProdi_(nilai) {
  return teks_(nilai)
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '');
}

function normalKategori_(nilai) {
  const teks = teks_(nilai).toLowerCase();
  if (teks.indexOf('tridarma') >= 0 || teks.indexOf('tridharma') >= 0) {
    return 'tridarma';
  }
  if (teks.indexOf('organisasi') >= 0 || teks.indexOf('ormawa') >= 0) {
    return 'organisasi';
  }
  if (teks.indexOf('tasawuf') >= 0 || teks.indexOf('sufi') >= 0) {
    return 'tasawuf';
  }
  return '';
}

function slug_(nilai) {
  return teks_(nilai).replace(/[^\w]+/g, '_').replace(/^_+|_+$/g, '');
}

function idBaru_(awalan) {
  const uuid = Utilities.getUuid().replace(/-/g, '').substring(0, 8).toUpperCase();
  const waktu = Utilities.formatDate(new Date(), CFG.ZONA, 'yyyyMMddHHmmss');
  return awalan + '-' + waktu + '-' + uuid;
}

function gabung_(asal, perubahan) {
  const hasil = {};
  const kunciAsal = Object.keys(asal);
  for (let i = 0; i < kunciAsal.length; i++) hasil[kunciAsal[i]] = asal[kunciAsal[i]];
  const kunciBaru = Object.keys(perubahan);
  for (let j = 0; j < kunciBaru.length; j++) hasil[kunciBaru[j]] = perubahan[kunciBaru[j]];
  return hasil;
}

function waktu_(nilai) {
  const iso = iso_(nilai);
  return iso ? new Date(iso).getTime() : 0;
}

function urutTerbaru_(daftar) {
  return daftar.sort(function (a, b) {
    return waktu_(b.created_at) - waktu_(a.created_at);
  });
}

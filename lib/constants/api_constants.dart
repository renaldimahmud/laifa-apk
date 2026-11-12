class ApiConstants {
  // GAS untuk Pembaca PDF Buku Kita
  static const String gasMainUrl =
      'https://script.google.com/macros/s/AKfycbwDRhX4zplBW6ENpJpJ4lI7g1ksYW3EOFyF0aMNXmmwl2qUsvFAgbimXG_mKtZyfr6H/exec';

  // GAS Mandiri untuk Presensi Digital Web App
  static const String gasAttendanceUrl =
      'https://script.google.com/macros/s/AKfycbzAgt8Uw5b0o27r7RkiI4Rh1c8AZz5e4VYE31Wpu5YwXcJlmopwynnAXJTkw_6rMkz5nw/exec';

  // Kunci Admin
  static const String adminSecret = 'perpus_stielm_admin_secret_key';

  // GAS khusus Poin Softskill (Google Drive + Google Sheets).
  //
  // Bila URL ini dikosongkan lagi, layar softskill kembali ke MODE DEMO:
  // data contoh disimpan di SharedPreferences HP dan semua perubahan hanya
  // lokal. Selama URL `/exec` terisi, seluruh layar memakai HTTP dan data
  // demo diabaikan.
  //
  // Kontrak aksi yang diharapkan dari GAS (POST JSON, balasan
  // `{ok: true, data: ...}` atau `{ok: false, message: '...'}`):
  //   softskill_master            → data: daftar kegiatan
  //   softskill_riwayat  {npm}    → data: daftar transaksi milik npm
  //   softskill_progres  {npm}    → data: {tridarma, organisasi, tasawuf}
  //   softskill_ajukan   {npm, nama, prodi, kegiatan_id, semester,
  //                       tahun_akademik, tanggal_kegiatan, catatan_mahasiswa,
  //                       bukti_nama, bukti_base64}
  //   softskill_revisi   {transaksi_id, npm, ... field yang sama}
  //   admin_softskill_antrian {verifikator_npm}
  //                              → data: daftar transaksi semua status
  //   admin_softskill_verifikasi {transaksi_id, verifikator_npm,
  //                               verifikator_nama, aksi, poin, catatan}
  static const String gasSoftskillUrl =
      'https://script.google.com/macros/s/AKfycbwCaiE2cRFg6P4xTAa6h8JmdOnQy9yXH9dryqDwwQ5Jr_5JmmEOB40j2HEw7WfN9hsnGA/exec';
}

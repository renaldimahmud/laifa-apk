class ApiConstants {
  // Endpoint utama Google Apps Script (Auth, Books, Borrowings, Admin, Members)
  static const String gasMainUrl = 'https://script.google.com/macros/s/AKfycbwDRhX4zplBW6ENpJpJ4lI7g1ksYW3EOFyF0aMNXmmwl2qUsvFAgbimXG_mKtZyfr6H/exec';

  // Endpoint upload gambar feed ke Google Drive
  static const String gasUploadUrl = 'https://script.google.com/macros/s/AKfycbzL_PGYhR-6Eoau_rM7_ZHV2ejYlz6SZjnRwUCoWcOrFElYxPdHuHnU9Uyjkzt3kF4/exec';

  // Endpoint sinkronisasi kehadiran ke monitor Web App
  static const String gasAttendanceUrl = 'https://script.google.com/macros/s/AKfycbzAgt8Uw5b0o27r7RkiI4Rh1c8AZz5e4VYE31Wpu5YwXcJlmopwynnAXJTkw_6rMkz5nw/exec';

  // Secret token untuk aksi administrasi mutasi (disamakan dengan ADMIN_SECRET di GAS Script Properties)
  static const String adminSecret = 'STIELM_ADMIN_SECRET_2026';
}


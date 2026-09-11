class ApiConstants {
  // Endpoint utama Google Apps Script (Auth, Books, Borrowings, Admin, Members)
  static const String gasMainUrl = 'https://script.google.com/macros/s/AKfycbycT-yX9k5b4eR3s-Zyfr6H/exec';

  // Endpoint upload gambar feed ke Google Drive
  static const String gasUploadUrl = 'https://script.google.com/macros/s/AKfycbw3kF4/exec';

  // Endpoint sinkronisasi kehadiran ke monitor Web App
  static const String gasAttendanceUrl = 'https://script.google.com/macros/s/AKfycbynw/exec';

  // Secret token untuk aksi administrasi mutasi (disamakan dengan ADMIN_SECRET di GAS Script Properties)
  static const String adminSecret = 'STIELM_ADMIN_SECRET_2026';
}
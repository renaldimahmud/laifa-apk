{{flutter_js}}
{{flutter_build_config}}

// ---------------------------------------------------------------------------
// PENTING: berkas ini menimpa flutter_bootstrap.js yang biasanya di-generate
// otomatis oleh `flutter build web`. Kalau berkas ini dihapus, Flutter akan
// kembali memakai versi generate-nya dan service worker di bawah berhenti
// didaftarkan.
//
// Dua hal yang dilakukan di sini:
//
// 1. TIDAK memanggil _flutter.loader.load({ serviceWorkerSettings: ... }).
//    Sejak Flutter 3.47 service worker bawaan Flutter sudah deprecated: yang
//    di-generate hanya stub yang membatalkan registrasi dirinya sendiri lalu
//    me-reload semua klien. Kalau stub itu tetap didaftarkan pada scope yang
//    sama dengan sw.js milik kita, ia akan menggusur registrasi kita dan
//    memicu siklus reload yang membuang cache. Karena itu registrasinya
//    dimatikan sepenuhnya dengan tidak mengirim serviceWorkerSettings.
//
// 2. Mendaftarkan web/sw.js sendiri, dengan versi cache menempel di query
//    string. {{flutter_service_worker_version}} diganti flutter_tools dengan
//    hash acak per build, sehingga setiap build baru memaksa service worker
//    di-install ulang dan cache lama dibuang. Di `flutter run` token ini
//    bernilai null, jadi service worker tidak pernah aktif saat development.
// ---------------------------------------------------------------------------

const swVersion = {{flutter_service_worker_version}};

if (swVersion && 'serviceWorker' in navigator) {
  window.addEventListener('load', function () {
    navigator.serviceWorker
      .register('sw.js?v=' + encodeURIComponent(swVersion))
      .catch(function (error) {
        console.warn('Gagal mendaftarkan sw.js:', error);
      });
  });
}

// Tanpa argumen serviceWorkerSettings -> Flutter tidak mendaftarkan apa pun.
_flutter.loader.load();

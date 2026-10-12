import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

/// Angka dan warna bersama untuk dock kaca di layar linimasa
/// (`lib/screens/feed_screen.dart`).
///
/// Ditaruh di satu tempat karena dipakai beberapa pihak sekaligus: cangkang pil
/// (`lib/widgets/mac_dock.dart`), tiap item di dalamnya (`_DockItem`), dan
/// setiap daftar yang digulir di bawahnya. Semuanya lewat sini supaya tidak ada
/// angka yang bisa melenceng sendiri — misalnya tinggi pil dinaikkan tapi ruang
/// bawah daftar terlupa.

// ---- Ukuran pil ----

const double kDockPillHeight = 80;
const double kDockBottomMargin = 10;
const double kDockRadius = 30;

/// Sisi ikon di dalam pil. Gambar ikonnya berupa lencana persegi (squircle ala
/// ikon aplikasi macOS) yang sudah punya jarak sendiri di dalam berkasnya, jadi
/// angka ini adalah sisi kotak yang digambar, bukan sisi gambar yang terlihat.
///
/// Sejak label huruf di bawah tiap tab dihapus, ikon adalah SATU-SATUNYA
/// penanda tab — karena itu ukurannya dinaikkan dari 30 ke 52, lalu ke 58
/// dengan berlian ikut merapat (lihat [kDockItemPaddingVertical]). Nama tab
/// tidak hilang dari aplikasi: ia pindah ke tooltip (muncul saat disorot di
/// perangkat berkursor, saat ditekan lama di layar sentuh) dan ke label
/// aksesibilitas.
const double kDockIconSize = 58;

/// Jarak ikon ke titik penanda tab aktif di bawahnya.
const double kDockItemGap = 4;

/// Sisi titik penanda tab aktif.
const double kDockDotSize = 4;

/// Padding atas-bawah tiap item di dalam pil.
///
/// Turun dari 8 ke 6 ketika ikonnya naik ke 58: itulah yang membayar
/// pertambahannya, sehingga tinggi pilnya TIDAK perlu ikut tumbuh — dan layar
/// yang dipakai dock tidak bertambah sedikit pun. Angka ini terikat pada
/// [kDockPillHeight] lewat [kDockItemContentHeight] dan dikunci
/// `test/dock_metrics_test.dart`.
const double kDockItemPaddingVertical = 6;

/// Tinggi isi satu item dock: ikon + jarak + titik penanda + paddingnya.
///
/// Sengaja ikut dihitung di sini supaya hubungannya dengan [kDockPillHeight]
/// bisa dikunci `test/dock_metrics_test.dart`. Ikon yang diperbesar tanpa
/// menaikkan pilnya membuat isinya melebihi pil, dan di perangkat pengguna itu
/// tampak sebagai garis kuning-hitam — persis yang terjadi kalau angka-angka
/// ini ditulis terpisah di dua berkas.
const double kDockItemContentHeight =
    kDockIconSize + kDockItemGap + kDockDotSize + 2 * kDockItemPaddingVertical;

/// Blur kaca, lebih tipis di web. CanvasKit menggambar ulang blur setiap frame
/// di atas konten yang bergulir, dan itu bagian terberat dari dock — di
/// perangkat kelas bawah gulirnya bisa tersendat.
///
/// Diturunkan di web, bukan dihapus: sejak lapisan putihnya ditipiskan (lihat
/// `mac_dock.dart`), justru blur inilah yang menahan gambar di belakang dock.
/// Nilai web yang lama (12) dipilih saat putihnya masih pekat; dengan putih
/// setipis sekarang, 12 membuat konten yang lewat di belakangnya masih terbaca
/// dan dock-nya tampak kotor.
const double kDockBlurSigma = kIsWeb ? 16 : 24;

// ---- Palet ----
// Tetap terang dan tidak ikut menggelap, walau layar linimasa sekarang bergelap
// sendiri (lihat theme/feed_palette.dart): pil kacanya memang putih, persis
// dock macOS yang mengapung di atas wallpaper gelap. Yang berubah hanya latar
// di belakang kacanya, dan kaca justru terbaca makin jelas karenanya.

const Color kDockAccent = Color(0xFF1769FF);
const Color kDockInactive = Color(0xFF64748B);
const Color kDockActive = Color(0xFF0F172A);

/// Ruang napas antara item terakhir sebuah daftar dan tepi atas pil.
const double _kDockBreathingRoom = 12;

/// Ruang bawah yang WAJIB disisakan setiap daftar yang bisa digulir di dalam
/// tab layar linimasa.
///
/// Layar itu memakai `extendBody: true` supaya isi linimasa lewat di balik pil
/// kaca dan blur dock benar-benar mengaburkan konten, bukan latar rata.
/// Efek sampingnya: daftar tidak lagi otomatis berhenti di atas dock. Tanpa
/// jaga-jaga ini, item terakhir tiap daftar tersembunyi permanen di balik kaca
/// dan tidak bisa digulir ke tampilan.
///
/// Aturannya: setiap widget yang bisa digulir dan menjadi isi salah satu dari
/// lima tab (Beranda, Chat, Shared, Grup, BUMK) harus memakai nilai ini sebagai
/// padding bawah. Daftar di dalam modal atau layar yang di-push TIDAK perlu —
/// keduanya menutupi dock. Yang perlu dijaga: setiap kali menambah daftar baru
/// di salah satu tab itu, panggil ini lagi. Angkanya dikunci
/// `test/dock_metrics_test.dart`.
///
/// Nilainya = tinggi pil + margin bawahnya + inset sistem (pil mengambang di
/// atas gesture bar) + 12 px ruang napas. Di ponsel tanpa gesture bar hasilnya
/// 102 px.
///
/// Memakai `viewPaddingOf`, bukan `paddingOf`: Scaffold sudah menolkan padding
/// bawah untuk body-nya saat `extendBody` aktif, sedangkan `viewPadding` tetap
/// melaporkan inset asli perangkat di dalam maupun di luar body. Di web
/// nilainya 0 — engine Flutter tidak membaca env(safe-area-inset-*), dan
/// viewport bawaannya pun tanpa viewport-fit=cover, jadi konten memang tidak
/// pernah masuk ke area sistem.
double dockClearance(BuildContext context) {
  final double systemInset = MediaQuery.viewPaddingOf(context).bottom;
  // Sama seperti SafeArea: inset sistem dipakai kalau lebih besar dari margin.
  final double bottomGap = systemInset > kDockBottomMargin ? systemInset : kDockBottomMargin;
  return kDockPillHeight + bottomGap + _kDockBreathingRoom;
}

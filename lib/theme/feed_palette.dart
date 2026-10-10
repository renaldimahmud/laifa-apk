import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Palet dan tema layar linimasa (Beranda, Chat, Shared, Grup, BUMK beserta
/// seluruh modal yang muncul di atasnya).
///
/// Layar linimasa **mengikuti tema terang/gelap aplikasi**: mode terang
/// memakai kanvas putih keabu-abuan dengan kartu putih, mode gelap memakai
/// kanvas abu tua kebiruan yang berlapis-lapis — bukan hitam total.
///
/// Warnanya TIDAK diambil dari `Theme.of(context)` melainkan dari konstanta di
/// berkas ini, karena `feed_screen.dart` dibangun dari ratusan `TextStyle` dan
/// `BoxDecoration` literal. Kalau tiap warna harus dicari lewat tema, seluruh
/// literal itu kehilangan sifat `const` dan ikut dibangun ulang tiap frame
/// gulir. Di sini yang berganti hanyalah nilai yang dikembalikan getter,
/// bukan bentuk pemakaiannya.
///
/// Karena nilai palet baru diketahui saat aplikasi berjalan, sifat `const`
/// pada literal yang memakainya memang dilepas (dulu semuanya `const`). Yang
/// dikorbankan hanya pembangunan ulang objek warna saat widget dibuat, bukan
/// tata letak atau gulirnya.
///
/// Cara pakainya: panggil [FeedPalette.applyBrightness] sekali di awal
/// `build` layar linimasa, atau cukup bungkus pohonnya dengan [feedScoped]
/// yang melakukannya sendiri. Keduanya wajib: tanpa itu palet tetap pada mode
/// terakhir yang disetel.
///
/// Angka kontras tiap pasangan teks/latar dicatat sebagai alasan pemilihannya.
/// Ambangnya 4.5:1 untuk teks kecil dan 3:1 untuk ikon atau teks besar.
class FeedPalette {
  const FeedPalette._();

  // ---- Mode yang sedang berlaku ----

  /// Mode terang/gelap yang dipakai seluruh getter di bawah.
  ///
  /// Bukan `const`: nilainya ditetapkan saat layar linimasa dibangun. Bawaannya
  /// terang, sama dengan bawaan tema aplikasi (`ThemeProvider` memulai di
  /// `ThemeMode.light`), supaya widget linimasa yang kebetulan dibangun lebih
  /// dulu tidak tampil gelap sekejap.
  static Brightness _brightness = Brightness.light;

  static Brightness get brightness => _brightness;

  /// Benar bila palet gelap yang sedang berlaku. Dipakai widget yang warnanya
  /// ditulis terpisah dari palet ini (mis. `SecureAvatarDialog`) agar tetap
  /// seirama dengan linimasa.
  static bool get isDark => _brightness == Brightness.dark;

  static void applyBrightness(Brightness brightness) {
    _brightness = brightness;
  }

  static _Swatch get _swatch => _swatchFor(_brightness);

  /// Palet untuk satu mode tertentu, tanpa melihat mode yang sedang berlaku.
  ///
  /// Dipakai [feedThemeFor] lewat [_buildFeedTheme]: tema per mode disimpan di
  /// cache, jadi isinya wajib berasal dari mode yang diminta — bukan dari
  /// keadaan global saat itu. Kalau tidak, tema terang bisa terlanjur tersusun
  /// dengan warna gelap lalu terkunci begitu selamanya.
  static _Swatch _swatchFor(Brightness brightness) =>
      brightness == Brightness.dark ? _darkSwatch : _lightSwatch;

  // ---- Latar berlapis ----
  // Tiap lapisan hanya berbeda sedikit terangnya. Perbedaan halus inilah yang
  // membuat kartu terbaca sebagai bidang terpisah tanpa perlu garis tebal —
  // pola yang sama dipakai aplikasi gelap yang terasa mahal, dan di tema terang
  // diganti bayangan tipis dengan peran yang persis sama.

  /// Latar layar. Di mode gelap bukan hitam murni — hitam total membuat tepi
  /// layar menyatu dengan bezel dan seluruh antarmuka terasa berbobot.
  static Color get canvas => _swatch.canvas;

  /// Kartu postingan, panel, dan latar lembar modal.
  static Color get surface => _swatch.surface;

  /// Satu tingkat lebih terang: kolom isian, chip tidak aktif, gelembung
  /// komentar, dan pil mengambang.
  static Color get surfaceHigh => _swatch.surfaceHigh;

  /// Garis tepi kartu. Dipakai setipis 0.8–1 px; fungsinya menegaskan batas,
  /// bukan menghias.
  static Color get border => _swatch.border;

  /// Pembatas antar bagian di dalam satu bidang (mis. di bawah baris chip).
  static Color get borderSoft => _swatch.borderSoft;

  /// Gagang kecil di puncak lembar modal.
  static Color get sheetHandle => _swatch.sheetHandle;

  // ---- Teks ----
  // Ketiganya diuji terhadap `surface` (bukan `canvas`), karena itu latar yang
  // paling sering berada di belakang teks.

  /// Nama penulis, judul, dan isi kiriman.
  static Color get textPrimary => _swatch.textPrimary;

  /// Keterangan waktu, kategori, dan label tombol aksi.
  static Color get textSecondary => _swatch.textSecondary;

  /// Teks petunjuk (hint), ikon redup, dan keadaan kosong. Tetap lolos ambang
  /// teks kecil walau diniatkan redup, termasuk di atas `surfaceHigh`.
  static Color get textMuted => _swatch.textMuted;

  // ---- Aksen biru STIELM ----
  // Identitas aplikasi dipertahankan. Di tema terang dipakai biru aslinya
  // (0xFF0D47A1); di tema gelap kecerahannya dinaikkan, sebab biru yang
  // dirancang untuk latar putih hanya mencapai 4.0:1 di atas kanvas gelap.

  /// Ikon, tautan, dan teks beraksen.
  static Color get accent => _swatch.accent;

  /// Latar tombol atau chip yang terisi penuh.
  static Color get accentSolid => _swatch.accentSolid;

  /// Biru transparan untuk kotak informasi dan sorotan lembut.
  static Color get accentSoft => _swatch.accentSoft;

  /// Warna untuk hal yang merusak: hapus kiriman, hapus komentar.
  static Color get danger => _swatch.danger;

  /// Latar lembut untuk tombol hapus di dalam menu.
  static Color get dangerSoft => _swatch.dangerSoft;

  // ---- Warna reaksi (emoji) ----

  static Color get reactionLove => _swatch.reactionLove;
  static Color get reactionHaha => _swatch.reactionHaha;
  static Color get reactionSad => _swatch.reactionSad;
  static Color get reactionAngry => _swatch.reactionAngry;
  static Color get reactionLike => _swatch.reactionLike;

  /// Bayangan kartu. Di latar gelap bayangan hitam pekat terbaca sebagai
  /// pemisah, jadi dipakai tipis; di latar terang justru bayangan inilah satu-
  /// satunya yang memisahkan kartu putih dari kanvasnya.
  static List<BoxShadow> get cardShadow => _swatch.cardShadow;

  /// Bayangan pil mengambang (pemilih reaksi, badge).
  static List<BoxShadow> get floatingShadow => _swatch.floatingShadow;

  // ---- Ukuran (sama di kedua mode) ----

  /// Radius kartu kiriman dan panel. Cukup besar untuk terasa lembut, tidak
  /// sampai membulat penuh seperti tombol.
  static const double cardRadius = 16;

  /// Jarak tepi kartu kiriman ke tepi layar.
  static const double cardInset = 12;

  /// Jarak antar kartu kiriman.
  static const double cardGap = 10;
}

/// Kumpulan nilai satu mode. Tetap `const` supaya tidak ada alokasi saat
/// getter dipanggil — yang berubah hanya rujukannya, bukan isinya.
class _Swatch {
  const _Swatch({
    required this.canvas,
    required this.surface,
    required this.surfaceHigh,
    required this.border,
    required this.borderSoft,
    required this.sheetHandle,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSolid,
    required this.accentSoft,
    required this.danger,
    required this.dangerSoft,
    required this.reactionLove,
    required this.reactionHaha,
    required this.reactionSad,
    required this.reactionAngry,
    required this.reactionLike,
    required this.cardShadow,
    required this.floatingShadow,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceHigh;
  final Color border;
  final Color borderSoft;
  final Color sheetHandle;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSolid;
  final Color accentSoft;
  final Color danger;
  final Color dangerSoft;
  final Color reactionLove;
  final Color reactionHaha;
  final Color reactionSad;
  final Color reactionAngry;
  final Color reactionLike;
  final List<BoxShadow> cardShadow;
  final List<BoxShadow> floatingShadow;
}

/// Mode gelap: kanvas abu tua kebiruan, bukan hampir hitam.
///
/// Versi pertama palet ini memakai `0xFF0B0F14` untuk kanvas. Terlalu pekat:
/// bidangnya menyatu dengan bezel dan seluruh layar terasa berat dilihat lama.
/// Nilai di bawah menaikkan tiap lapisan sekitar satu tingkat supaya tetap
/// gelap tapi berlapis jelas.
///
/// Kontras (terhadap `surface` 0xFF232E3C):
///   textPrimary   #EEF2F7 = 12.2:1
///   textSecondary #A9B6C6 =  6.7:1
///   textMuted     #97A4B3 =  5.4:1  (di atas surfaceHigh #2D3947 = 4.6:1 —
///                                    pas di ambang, jadi jangan digelapkan)
///   accent        #6BA0FF =  5.0:1
/// Angka-angka ini dikunci test/feed_palette_test.dart.
const _Swatch _darkSwatch = _Swatch(
  canvas: Color(0xFF1B2430),
  surface: Color(0xFF232E3C),
  surfaceHigh: Color(0xFF2D3947),
  border: Color(0xFF3B4859),
  borderSoft: Color(0xFF323D4C),
  sheetHandle: Color(0xFF4D5A6B),
  textPrimary: Color(0xFFEEF2F7),
  textSecondary: Color(0xFFA9B6C6),
  textMuted: Color(0xFF97A4B3),
  accent: Color(0xFF6BA0FF),
  accentSolid: Color(0xFF1769FF),
  accentSoft: Color(0x2A6BA0FF),
  danger: Color(0xFFF87171),
  dangerSoft: Color(0x33F87171),
  reactionLove: Color(0xFFFB7185),
  reactionHaha: Color(0xFFFBBF24),
  reactionSad: Color(0xFF60A5FA),
  reactionAngry: Color(0xFFF87171),
  reactionLike: Color(0xFF6BA0FF),
  cardShadow: [
    BoxShadow(color: Color(0x59000000), blurRadius: 16, offset: Offset(0, 4)),
  ],
  floatingShadow: [
    BoxShadow(color: Color(0x8C000000), blurRadius: 18, offset: Offset(0, 6)),
  ],
);

/// Mode terang: kanvas putih keabu-abuan dengan kartu putih.
///
/// Kartu putih di atas kanvas `0xFFF4F6FA` hanya terpisah oleh bayangan tipis
/// dan garis tepi `0xFFE2E8F0` — persis seperti di mode gelap, hanya arah
/// kontrasnya dibalik.
///
/// Kontras (terhadap `surface` putih):
///   textPrimary   #0F172A = 17.9:1
///   textSecondary #475569 =  7.4:1
///   textMuted     #5A6B80 =  5.5:1  (di atas surfaceHigh #F1F5F9 = 5.0:1)
///   accent        #0D47A1 =  8.6:1
///   di atas accentSolid #0D47A1, teks putih = 8.6:1
const _Swatch _lightSwatch = _Swatch(
  canvas: Color(0xFFF4F6FA),
  surface: Color(0xFFFFFFFF),
  surfaceHigh: Color(0xFFF1F5F9),
  border: Color(0xFFE2E8F0),
  borderSoft: Color(0xFFEDF1F6),
  sheetHandle: Color(0xFFCBD5E1),
  textPrimary: Color(0xFF0F172A),
  textSecondary: Color(0xFF475569),
  textMuted: Color(0xFF5A6B80),
  accent: Color(0xFF0D47A1),
  accentSolid: Color(0xFF0D47A1),
  accentSoft: Color(0x1A0D47A1),
  danger: Color(0xFFDC2626),
  dangerSoft: Color(0x1ADC2626),
  reactionLove: Color(0xFFE11D48),
  reactionHaha: Color(0xFFD97706),
  reactionSad: Color(0xFF2563EB),
  reactionAngry: Color(0xFFDC2626),
  reactionLike: Color(0xFF0D47A1),
  cardShadow: [
    BoxShadow(color: Color(0x140F172A), blurRadius: 12, offset: Offset(0, 3)),
  ],
  floatingShadow: [
    BoxShadow(color: Color(0x260F172A), blurRadius: 16, offset: Offset(0, 4)),
  ],
);

/// Tema pembungkus untuk seluruh pohon widget layar linimasa.
///
/// Dipasang lewat `Theme(data: feedThemeFor(brightness), ...)`. Tugasnya hanya
/// menutup celah warna yang tidak ditulis eksplisit di kode: menu sembul,
/// pembagi, kolom isian, dialog, dan teks yang mengikuti `DefaultTextStyle`.
///
/// Hasilnya disimpan per mode supaya membangun ulang layar tidak menyusun
/// `ThemeData` baru tiap frame.
final Map<Brightness, ThemeData> _themeCache = {};

ThemeData feedThemeFor(Brightness brightness) =>
    _themeCache.putIfAbsent(brightness, () => _buildFeedTheme(brightness));

/// Membungkus sepotong pohon widget dengan tema linimasa sesuai mode yang
/// sedang berlaku, sekaligus menetapkan [FeedPalette.applyBrightness].
///
/// Dipakai di dua tempat. Pertama, pada tiap tab di `FeedScreen.build` yang
/// memang bergaya linimasa — tab BUMK sengaja TIDAK dibungkus, sebab
/// `bumk_marketplace_screen.dart` adalah layar terang tersendiri yang warnanya
/// juga literal.
///
/// Kedua, pada isi modal dan lembar yang dibuka dari linimasa.
/// [`showModalBottomSheet`] dan [`showDialog`] menerima konteks milik
/// `FeedScreenState`, yang letaknya di ATAS pembungkus tema di `build`. Tanpa
/// pembungkusan ulang di sini, latar lembar modalnya mengikuti tema aplikasi
/// langsung dan bisa berbeda mode dengan layar di belakangnya.
///
/// Konteks yang diberikan di sini harus konteks yang berada DI LUAR pembungkus
/// linimasa (konteks `FeedScreenState` atau konteks modal), supaya mode yang
/// dibaca adalah mode aplikasi, bukan mode pembungkus itu sendiri.
Widget feedScoped(BuildContext context, Widget child) {
  final Brightness brightness = Theme.of(context).brightness;
  FeedPalette.applyBrightness(brightness);
  return Theme(data: feedThemeFor(brightness), child: child);
}

ThemeData _buildFeedTheme(Brightness brightness) {
  final bool dark = brightness == Brightness.dark;
  // Sengaja dari `brightness`, bukan dari getter global: hasil fungsi ini
  // di-cache per mode (lihat feedThemeFor), jadi ia tidak boleh bergantung pada
  // palet yang kebetulan sedang berlaku.
  final _Swatch s = FeedPalette._swatchFor(brightness);

  final ColorScheme scheme = dark
      ? ColorScheme.dark(
          primary: s.accent,
          onPrimary: Colors.white,
          secondary: s.accent,
          onSecondary: Colors.white,
          surface: s.surface,
          onSurface: s.textPrimary,
          surfaceContainerHighest: s.surfaceHigh,
          outline: s.border,
          error: s.danger,
        )
      : ColorScheme.light(
          primary: s.accent,
          onPrimary: Colors.white,
          secondary: s.accent,
          onSecondary: Colors.white,
          surface: s.surface,
          onSurface: s.textPrimary,
          surfaceContainerHighest: s.surfaceHigh,
          outline: s.border,
          error: s.danger,
        );

  final ThemeData base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: AppTheme.fontFamily,
    colorScheme: scheme,
    scaffoldBackgroundColor: s.canvas,
    canvasColor: s.canvas,
    dividerColor: s.borderSoft,
    splashColor: s.accentSoft,
    highlightColor: Colors.transparent,
    iconTheme: IconThemeData(color: s.textSecondary),
    dividerTheme: DividerThemeData(
      color: s.borderSoft,
      thickness: 1,
      space: 1,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: s.surface,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: s.surface,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      // Menu sembul harus terbaca sebagai lapisan di atas kartunya. Di mode
      // gelap itu berarti satu tingkat lebih terang dari kartu; di mode terang
      // justru putih bersih, bukan abu kartu — sama seperti menu Material 3
      // lain yang mengandalkan bayangan, bukan warna latar.
      color: dark ? s.surfaceHigh : s.surface,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(color: s.textPrimary, fontSize: 13.5),
    ),
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: TextStyle(color: s.textMuted),
      filled: false,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: s.surfaceHigh,
      contentTextStyle: TextStyle(color: s.textPrimary),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: s.accent,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: s.accent,
      selectionColor: s.accentSoft,
      selectionHandleColor: s.accent,
    ),
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: s.textPrimary,
      displayColor: s.textPrimary,
    ),
  );
}

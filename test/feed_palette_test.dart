// Mengunci dua hal pada palet linimasa (lib/theme/feed_palette.dart):
//
// 1. Mode mengikuti tema aplikasi — dulu palet ini selalu gelap, sehingga
//    sakelar terang/gelap di Pengaturan Tampilan tidak berpengaruh di sana.
// 2. Mode gelapnya TIDAK hampir hitam. Kanvas lama (0xFF0B0F14) terlalu pekat
//    dan terasa berat; test ini gagal kalau nilainya dikembalikan ke sana.
//
// Sekaligus menjaga kontras teks terhadap latar kartunya, sebab warna palet
// ditulis literal dan mudah melenceng saat disetel ulang.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:perpus_stielm/theme/feed_palette.dart';

/// Rasio kontras WCAG 2.1 antara dua warna.
double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Menjalankan [body] dengan palet pada mode tertentu, lalu mengembalikannya
/// ke mode terang supaya test lain tidak terpengaruh.
void _withMode(Brightness brightness, void Function() body) {
  FeedPalette.applyBrightness(brightness);
  try {
    body();
  } finally {
    FeedPalette.applyBrightness(Brightness.light);
  }
}

void main() {
  // Test ini HARUS tetap paling atas di berkas ini.
  //
  // `feedThemeFor` menyimpan hasilnya di cache tingkat pustaka, jadi tema mode
  // terang hanya benar-benar diuji kalau belum ada yang menyusunnya lebih dulu.
  // Kalau test ini dipindah ke bawah, ia bisa lulus hanya karena cache-nya
  // sudah berisi tema yang benar dari test lain.
  test('tema per mode disusun dari mode yang diminta, bukan dari palet global', () {
    FeedPalette.applyBrightness(Brightness.dark);
    try {
      // Diminta TERANG selagi palet global sedang gelap.
      final ThemeData light = feedThemeFor(Brightness.light);
      expect(light.brightness, Brightness.light);
      expect(
        light.scaffoldBackgroundColor.computeLuminance(),
        greaterThan(0.80),
        reason: 'tema terang terlanjur memakai kanvas gelap',
      );

      final ThemeData dark = feedThemeFor(Brightness.dark);
      expect(dark.brightness, Brightness.dark);
      expect(dark.scaffoldBackgroundColor.computeLuminance(), lessThan(0.10));
    } finally {
      FeedPalette.applyBrightness(Brightness.light);
    }
  });

  test('palet mengikuti mode yang disetel', () {
    _withMode(Brightness.dark, () {
      expect(FeedPalette.isDark, isTrue);
      expect(FeedPalette.brightness, Brightness.dark);
    });
    _withMode(Brightness.light, () {
      expect(FeedPalette.isDark, isFalse);
      expect(FeedPalette.surface, const Color(0xFFFFFFFF));
    });
  });

  testWidgets('feedScoped menetapkan mode dari tema aplikasi', (tester) async {
    late Brightness terbaca;

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Builder(
        builder: (context) => feedScoped(
          context,
          Builder(builder: (_) {
            terbaca = FeedPalette.brightness;
            return const SizedBox.shrink();
          }),
        ),
      ),
    ));

    expect(terbaca, Brightness.dark);
    expect(FeedPalette.isDark, isTrue);

    FeedPalette.applyBrightness(Brightness.light);
  });

  test('kanvas mode gelap tidak hampir hitam, dan tetap lebih tua dari kartu', () {
    _withMode(Brightness.dark, () {
      final double canvas = FeedPalette.canvas.computeLuminance();

      // Kanvas lama 0xFF0B0F14 berkilau 0.0046 — di bawah ambang ini.
      expect(canvas, greaterThan(0.012), reason: 'kanvas gelap terlalu pekat');
      expect(canvas, lessThan(0.10), reason: 'kanvas gelap jadi terlalu terang');

      // Kartu harus terbaca sebagai bidang terpisah dari kanvas.
      expect(
        FeedPalette.surface.computeLuminance(),
        greaterThan(canvas),
        reason: 'kartu harus lebih terang daripada kanvas',
      );
      expect(
        FeedPalette.surfaceHigh.computeLuminance(),
        greaterThan(FeedPalette.surface.computeLuminance()),
        reason: 'lapisan kolom isian harus lebih terang daripada kartu',
      );
    });
  });

  test('kanvas mode terang memang terang', () {
    _withMode(Brightness.light, () {
      expect(FeedPalette.canvas.computeLuminance(), greaterThan(0.80));
      expect(
        FeedPalette.surface.computeLuminance(),
        greaterThan(FeedPalette.canvas.computeLuminance()),
        reason: 'kartu putih harus lebih terang daripada kanvasnya',
      );
    });
  });

  test('teks tetap lolos ambang kontras di kedua mode', () {
    for (final Brightness brightness in Brightness.values) {
      _withMode(brightness, () {
        final String mode = brightness.name;

        expect(
          _contrast(FeedPalette.textPrimary, FeedPalette.surface),
          greaterThanOrEqualTo(4.5),
          reason: 'textPrimary/$mode',
        );
        expect(
          _contrast(FeedPalette.textSecondary, FeedPalette.surface),
          greaterThanOrEqualTo(4.5),
          reason: 'textSecondary/$mode',
        );
        expect(
          _contrast(FeedPalette.textMuted, FeedPalette.surface),
          greaterThanOrEqualTo(4.5),
          reason: 'textMuted/$mode',
        );
        // Teks petunjuk juga muncul di atas kolom isian yang lebih terang.
        expect(
          _contrast(FeedPalette.textMuted, FeedPalette.surfaceHigh),
          greaterThanOrEqualTo(4.5),
          reason: 'textMuted di atas surfaceHigh/$mode',
        );
        expect(
          _contrast(FeedPalette.accent, FeedPalette.surface),
          greaterThanOrEqualTo(4.5),
          reason: 'accent/$mode',
        );
        // Tombol terisi: teks putih di atas accentSolid.
        expect(
          _contrast(Colors.white, FeedPalette.accentSolid),
          greaterThanOrEqualTo(4.5),
          reason: 'accentSolid/$mode',
        );
      });
    }
  });
}

// Mengunci aturan penyorotan tag pada MentionText (lib/widgets/mention_composer.dart).
//
// Alasan tes ini ada: dulu tag hanya disorot biru kalau namanya ada di
// MentionNameIndex, dan indeks itu dibatasi 250 nama paling awal menurut abjad.
// Akibatnya tag yang sah sering tampil seperti teks biasa hanya karena orangnya
// tidak masuk indeks. Sekarang warna tidak lagi bergantung pada data itu —
// indeks hanya menentukan tag mana yang bisa diketuk.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:perpus_stielm/theme/feed_palette.dart';
import 'package:perpus_stielm/widgets/mention_composer.dart';

/// Span yang benar-benar membawa teks, sedalam apa pun.
///
/// Span akar hasil `Text.rich` sengaja dilewati: teksnya null, yang dipegang
/// hanya daftar anaknya.
List<TextSpan> _textSpans(WidgetTester tester) {
  final RichText rich = tester.widget<RichText>(find.byType(RichText));
  final spans = <TextSpan>[];
  void walk(InlineSpan span) {
    if (span is! TextSpan) return;
    if (span.text != null) spans.add(span);
    for (final child in span.children ?? const <InlineSpan>[]) {
      walk(child);
    }
  }

  walk(rich.text);
  return spans;
}

Future<void> _pump(WidgetTester tester, String text) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: MentionText(text)),
  ));
}

void main() {
  // Indeks civitas tidak bisa dimuat di tes (tidak ada Supabase), dan itu
  // justru keadaan yang ingin diuji: tag tetap harus biru walau indeks kosong.
  setUp(() => FeedPalette.applyBrightness(Brightness.light));

  testWidgets('tag yang tidak ada di indeks tetap disorot biru', (tester) async {
    await _pump(tester, 'selamat pagi @SiapaPun ya');

    final tag = _textSpans(tester).where((s) => s.text == '@SiapaPun');
    expect(tag, isNotEmpty, reason: 'tag tidak terpecah jadi span sendiri');
    expect(tag.first.style?.color, FeedPalette.accent);
    expect(tag.first.style?.fontWeight, FontWeight.bold);
  });

  testWidgets('tag di potong di tanda baca, bukan menelan kalimatnya',
      (tester) async {
    await _pump(tester, 'tolong @Budi, besok ya');

    final spans = _textSpans(tester);
    expect(spans.map((s) => s.text), contains('@Budi'));
    expect(
      spans.map((s) => s.text).join(),
      'tolong @Budi, besok ya',
      reason: 'seluruh teks harus utuh setelah dipotong jadi span',
    );
  });

  testWidgets('email tidak ikut tersorot', (tester) async {
    await _pump(tester, 'kirim ke a@b.com saja');

    final spans = _textSpans(tester);
    expect(
      spans.where((s) => s.style?.color == FeedPalette.accent),
      isEmpty,
      reason: "'@' yang didahului huruf bukan tag",
    );
    expect(spans.map((s) => s.text).join(), 'kirim ke a@b.com saja');
  });

  testWidgets('@ telanjang tidak dianggap tag', (tester) async {
    await _pump(tester, 'harga @ 5000');

    expect(
      _textSpans(tester).where((s) => s.style?.color == FeedPalette.accent),
      isEmpty,
    );
  });

  testWidgets('teks tanpa tag sama sekali tidak dipecah', (tester) async {
    await _pump(tester, 'tidak ada tag di sini');

    expect(_textSpans(tester), hasLength(1));
  });
}

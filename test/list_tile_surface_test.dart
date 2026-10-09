// Mengunci struktur permukaan di sekitar ListTile.
//
// Flutter (lihat `_debugCheckBackgroundIsHidden` di
// packages/flutter/lib/src/material/list_tile.dart) melempar assertion bila
// ListTile menemukan ColoredBox/DecoratedBox berwarna SEBELUM Material terdekat
// saat menelusuri leluhurnya — karena background dan ripple ListTile digambar
// di Material terdekat, sehingga akan tertutup kotak berwarna itu.
//
// Karena itu permukaan berwarna harus Material, bukan Container berwarna.
// Test ini gagal bila ada yang mengubahnya kembali.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget Function(Widget child) surface) {
  return MaterialApp(
    home: surface(
      ListView(
        children: [
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            onTap: () {},
            title: const Text('Nama Kontak'),
            subtitle: const Text('User ID: 1234567'),
          ),
        ],
      ),
    ),
  );
}

void main() {
  testWidgets('ListTile di dalam Material: tidak ada assertion',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap((child) => Material(color: Colors.white, child: child)),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('ListTile di dalam Container berwarna: memang memicu assertion',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap((child) => Container(color: Colors.white, child: child)),
    );

    // Ini mendokumentasikan masalah yang diperbaiki: bentuk inilah yang
    // membanjiri log debug dengan "ListTile background color or ink splashes
    // may be invisible.".
    expect(tester.takeException(), isNotNull);
  });
}

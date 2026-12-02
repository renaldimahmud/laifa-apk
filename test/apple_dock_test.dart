import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:laifa/widgets/apple_dock.dart';

void main() {
  testWidgets('dock muat di layar PWA sempit dan ketukan menjalankan aksi',
      (tester) async {
    // 320 px adalah lebar terkecil yang masih umum untuk PWA di ponsel.
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var diketuk = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AppleDock(
                items: [
                  const AppleDockItem(
                    icon: Icons.grid_view_rounded,
                    label: 'Ringkasan',
                    color: Colors.blue,
                  ),
                  const AppleDockItem(
                    icon: Icons.person_search_rounded,
                    label: 'Belum ada',
                    color: Colors.red,
                    badge: 12,
                  ),
                  const AppleDockItem(
                    icon: Icons.pending_actions_rounded,
                    label: 'Belum lulus',
                    color: Colors.orange,
                  ),
                  const AppleDockItem(
                    icon: Icons.history_rounded,
                    label: 'Riwayat',
                    color: Colors.purple,
                  ),
                  AppleDockItem(
                    icon: Icons.add_rounded,
                    label: 'Tambah',
                    color: Colors.green,
                    onTap: () => diketuk++,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump(const Duration(milliseconds: 1000));

    expect(diketuk, 1);
    expect(tester.takeException(), isNull);
  });
}

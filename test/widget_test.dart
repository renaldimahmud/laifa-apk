// Uji widget avatar user (`lib/widgets/user_avatar.dart`).
//
// Mengunci perilaku inti perbaikan foto profil: tampilkan foto bila URL-nya
// tersedia, dan jatuh ke inisial nama bila tidak ada foto.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:perpus_stielm/services/chat_service.dart';
import 'package:perpus_stielm/widgets/user_avatar.dart';

void main() {
  tearDown(() => ChatService.userAvatars.clear());

  testWidgets('menampilkan inisial bila user belum punya foto', (tester) async {
    ChatService.userAvatars.clear();

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: UserAvatar(npm: '9999', name: 'Budi')),
    ));

    expect(find.text('B'), findsOneWidget);
    // Tanpa foto, tidak ada pembungkus gambar sama sekali.
    expect(find.byType(ClipOval), findsNothing);
  });

  testWidgets('memakai foto bila URL avatar tersedia', (tester) async {
    ChatService.userAvatars['9999'] = 'https://example.com/a.jpg';

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: UserAvatar(npm: '9999', name: 'Budi')),
    ));

    // Adanya foto ditandai oleh pembungkus ClipOval dari UserAvatar.
    expect(find.byType(ClipOval), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/admin_service.dart';

/// Memastikan sandi admin tersedia sebelum tindakan tulis atas data anggota.
///
/// Mengapa perlu: seluruh tindakan itu berjalan lewat fungsi `security definer`
/// di `supabase/admin_member_management.sql`, dan SETIAP fungsi memeriksa sandi
/// admin DI DALAM database. Pemeriksaan itu baru ada artinya kalau aplikasi
/// benar-benar membawa sandinya.
///
/// Sandi yang dimasukkan saat login sudah tersimpan di memori, jadi dialog ini
/// hanya muncul sekali per sesi — biasanya setelah aplikasi ditutup dan dibuka
/// lagi, sebab sandinya memang tidak pernah ditulis ke disk.
///
/// Mengembalikan true bila sandi siap dipakai, false bila admin membatalkan.
Future<bool> pastikanSandiAdmin(BuildContext context) async {
  final adminService = Provider.of<AdminService>(context, listen: false);
  if (adminService.punyaSandiAdmin) return true;

  final kontrol = TextEditingController();
  try {
    final sandi = await showDialog<String>(
      context: context,
      builder: (ctx) {
        var tersembunyi = true;
        return StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.lock_outline_rounded, color: Color(0xFF0D47A1), size: 24),
                SizedBox(width: 10),
                Text('Sandi Admin', style: TextStyle(fontSize: 17)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Masukkan sandi akun admin'
                  '${(adminService.adminNpm ?? '').isEmpty ? '' : ' (${adminService.adminNpm})'} '
                  'untuk melanjutkan. Sandi diperiksa di database, dan hanya '
                  'disimpan di memori sampai aplikasi ditutup.',
                  style: const TextStyle(fontSize: 12.5, height: 1.4),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: kontrol,
                  autofocus: true,
                  obscureText: tersembunyi,
                  onSubmitted: (nilai) => Navigator.pop(ctx, nilai),
                  decoration: InputDecoration(
                    labelText: 'Sandi admin',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(tersembunyi
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined),
                      onPressed: () => setState(() => tersembunyi = !tersembunyi),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Batal'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D47A1),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx, kontrol.text),
                child: const Text('Lanjutkan'),
              ),
            ],
          ),
        );
      },
    );

    if (sandi == null || sandi.trim().isEmpty) return false;
    adminService.simpanSandiAdmin(sandi);
    return true;
  } finally {
    kontrol.dispose();
  }
}

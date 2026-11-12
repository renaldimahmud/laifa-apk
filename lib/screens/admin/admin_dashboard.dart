import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/admin_service.dart';
import '../../services/announcement_service.dart';
import '../../services/admin_moderation_service.dart';

import '../login_screen.dart';
import 'admin_add_book.dart';
import 'admin_stickers.dart';
import 'admin_announcements.dart';
import 'admin_members.dart';
import 'admin_borrowings.dart';
import 'admin_ppkpt_reports.dart';
import 'admin_softskill_verifikasi.dart';
import 'admin_moderation_home.dart';
import 'admin_settings.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _currentIndex = 0;

  final List<Widget> _pages = [
    const AdminDashboardHomeView(),
    const AdminMembersScreen(),
    const AdminBorrowingsScreen(),
    const AdminSettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) {
          setState(() {
            _currentIndex = idx;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Anggota',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_outline),
            selectedIcon: Icon(Icons.bookmark),
            label: 'Peminjaman',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Setelan',
          ),
        ],
      ),
    );
  }
}

class AdminDashboardHomeView extends StatefulWidget {
  const AdminDashboardHomeView({super.key});

  @override
  State<AdminDashboardHomeView> createState() => _AdminDashboardHomeViewState();
}

class _AdminDashboardHomeViewState extends State<AdminDashboardHomeView> {
  /// Jumlah judul buku FISIK (tabel `physical_books`). Diambil dari Supabase.
  int _physicalBookCount = 0;

  /// Banyaknya tindakan moderasi yang tercatat.
  int _moderationCount = 0;

  /// Hanya bernilai true saat admin menekan tombol Segarkan.
  ///
  /// Dulu penjaga "sedang memuat" ini memakai `bookService.isLoading`, sehingga
  /// seluruh dashboard tertahan di balik spinner selama katalog GAS dimuat.
  /// Sekarang dashboard tampil seketika; spinner hanya muncul saat diminta.
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDashboardData();
    });
  }

  Future<void> _loadDashboardData({bool showSpinner = false}) async {
    if (showSpinner && mounted) setState(() => _isRefreshing = true);

    final announcementService = Provider.of<AnnouncementService>(context, listen: false);
    final adminService = Provider.of<AdminService>(context, listen: false);

    // Jumlah buku FISIK dari Supabase — satu angka, tanpa payload.
    //
    // Dashboard sengaja TIDAK lagi memanggil katalog GAS (462 buku PDF).
    // Panggilan itu butuh ~5 detik dan pernah sampai ~18 detik, dan SELURUH
    // isi dashboard ditahan di belakang spinner selama menunggu — padahal yang
    // dimuat hanya daftar PDF yang di halaman ini memang tidak dipakai.
    adminService.countPhysicalBooks().then((jumlah) {
      if (mounted) setState(() => _physicalBookCount = jumlah);
    });
    AdminModerationService.countLog().then((jumlah) {
      if (mounted) setState(() => _moderationCount = jumlah);
    });

    try {
      final fullData = await adminService.loadDashboardFull();
      if (fullData != null) {
        // Ekstrak pengumuman langsung tanpa HTTP request terpisah
        List<dynamic>? annList;
        if (fullData['announcements'] is List) {
          annList = fullData['announcements'];
        } else if (fullData['data'] is Map && fullData['data']['announcements'] is List) {
          annList = fullData['data']['announcements'];
        }

        if (annList != null) {
          announcementService.setAnnouncementsFromDashboard(annList);
        }
      }
    } catch (e) {
      debugPrint("Error load dashboard: $e");
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  void _showLogoutConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar dari Admin?'),
        content: const Text('Apakah Anda yakin ingin keluar dari mode admin?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          TextButton(
              onPressed: () async {
                final adminService = Provider.of<AdminService>(context, listen: false);
                await adminService.adminLogout();
                if (context.mounted) {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (route) => false,
                  );
                }
              },
              child: const Text('Keluar', style: TextStyle(color: Colors.red)),
            ),
        ],
      ),
    );
  }

  /// Kartu angka ringkas untuk dashboard.
  ///
  /// Dipakai untuk statistik yang datanya SUDAH diambil [AdminService] dari
  /// Supabase tetapi sebelumnya tidak pernah ditampilkan di mana pun.
  Widget _statCard({
    required IconData icon,
    required Color color,
    required Color background,
    required Color border,
    required String value,
    required String label,
    required String sublabel,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                Text(sublabel, style: const TextStyle(fontSize: 10, color: Colors.grey)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final announcementService = Provider.of<AnnouncementService>(context);
    final adminService = Provider.of<AdminService>(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Dashboard Admin', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan',
            onPressed: () => _loadDashboardData(showSpinner: true),
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Keluar',
            onPressed: () => _showLogoutConfirmation(context),
          ),
        ],
      ),
      // Penjaganya kini `_isRefreshing`, bukan pemuatan katalog GAS. Dashboard
      // tampil seketika; spinner hanya muncul saat admin menekan Segarkan.
      body: _isRefreshing
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0D47A1)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Action buttons atas
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final res = await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AdminAddBookScreen()),
                            );
                            if (res == true) _loadDashboardData();
                          },
                          icon: const Icon(Icons.add_a_photo_rounded, size: 18),
                          label: const Text('Tambah Buku PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0D47A1),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AdminAnnouncementsScreen()),
                            );
                          },
                          icon: const Icon(Icons.campaign_rounded, size: 18),
                          label: const Text('Pengumuman', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1565C0),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Statistik Card
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFDBEAFE)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0D47A1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.menu_book_rounded, color: Colors.white, size: 24),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$_physicalBookCount',
                                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
                                    ),
                                    const Text('Buku Fisik', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                    const Text('Koleksi Perpustakaan', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF7ED),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFFFEDD5)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.orange.shade700,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.campaign_rounded, color: Colors.white, size: 24),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${announcementService.announcements.length}',
                                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.orange.shade800),
                                    ),
                                    const Text('Pengumuman', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                    const Text('Aktif Tampil', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ========== STATISTIK PERPUSTAKAAN ==========
                  // Semuanya dari Supabase lewat AdminService — cepat, dan
                  // datanya memang sudah diambil untuk dashboard ini.
                  Row(
                    children: [
                      Expanded(
                        child: _statCard(
                          icon: Icons.people_alt_rounded,
                          color: const Color(0xFF059669),
                          background: const Color(0xFFECFDF5),
                          border: const Color(0xFFA7F3D0),
                          value: '${adminService.stats?.totalMembers ?? 0}',
                          label: 'Anggota',
                          sublabel: 'Terdaftar',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _statCard(
                          icon: Icons.assignment_turned_in_rounded,
                          color: const Color(0xFF7C3AED),
                          background: const Color(0xFFF5F3FF),
                          border: const Color(0xFFDDD6FE),
                          value: '${adminService.stats?.activeBorrowings ?? 0}',
                          label: 'Dipinjam',
                          sublabel: 'Sedang berjalan',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _statCard(
                          icon: Icons.warning_amber_rounded,
                          color: const Color(0xFFDC2626),
                          background: const Color(0xFFFEF2F2),
                          border: const Color(0xFFFECACA),
                          value: '${adminService.stats?.overdueBorrowings ?? 0}',
                          label: 'Terlambat',
                          sublabel: 'Perlu ditagih',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _statCard(
                          // Dulu kartu ini "Kunjungan Hari Ini", tetapi sumber
                          // datanya (tabel `attendance_logs`) tidak ada di
                          // Supabase, sehingga angkanya selalu 0 dan setiap
                          // dashboard dibuka memunculkan 404. Diganti angka yang
                          // benar-benar ada sumbernya: banyaknya tindakan
                          // moderasi yang tercatat.
                          icon: Icons.shield_outlined,
                          color: const Color(0xFF0284C7),
                          background: const Color(0xFFF0F9FF),
                          border: const Color(0xFFBAE6FD),
                          value: '$_moderationCount',
                          label: 'Moderasi',
                          sublabel: 'Tindakan tercatat',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ========== HUB PENGATUR DASHBOARD PENGGUNA ==========
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFBBDEFB)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        )
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0D47A1).withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.tune_rounded, color: Color(0xFF0D47A1), size: 18),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'Pengatur Fitur Pengguna',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF1E293B)),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8F5E9),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFA5D6A7)),
                              ),
                              child: const Text(
                                'Live Kontrol',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => const AdminModerationHomeScreen()),
                                  );
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(Icons.shield_outlined, size: 18, color: Colors.redAccent),
                                          Spacer(),
                                          Icon(Icons.arrow_forward_ios, size: 10, color: Colors.grey),
                                        ],
                                      ),
                                      SizedBox(height: 6),
                                      Text('Moderasi Sosial', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                      Text('Sunting, semat, tangguhkan', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Database dosen & jurnal tersinkronisasi via Apps Script')),
                                  );
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(Icons.menu_book_rounded, size: 18, color: Color(0xFF0D47A1)),
                                          Spacer(),
                                          Icon(Icons.arrow_forward_ios, size: 10, color: Colors.grey),
                                        ],
                                      ),
                                      SizedBox(height: 6),
                                      Text('Dosen & Jurnal', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                      Text('Cek arsip perpustakaan', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // Stiker dibariskan penuh, bukan dipasangkan dengan
                        // kartu lain: isinya satu tindakan saja, dan
                        // keterangannya butuh lebar.
                        InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AdminStickersScreen(
                                  adminNama: adminService.adminName ?? 'Admin',
                                ),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.emoji_emotions_outlined, size: 18, color: Color(0xFF0D47A1)),
                                    Spacer(),
                                    Icon(Icons.arrow_forward_ios, size: 10, color: Colors.grey),
                                  ],
                                ),
                                SizedBox(height: 6),
                                Text('Stiker Obrolan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                Text('Gambar yang boleh dikirim di obrolan',
                                    style: TextStyle(fontSize: 10, color: Colors.grey)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Verifikasi poin softskill mahasiswa.
                        InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const AdminSoftskillVerifikasiScreen(),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFFDE68A)),
                            ),
                            child: const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.workspace_premium_rounded,
                                        size: 18, color: Color(0xFFB45309)),
                                    Spacer(),
                                    Icon(Icons.arrow_forward_ios,
                                        size: 10, color: Colors.grey),
                                  ],
                                ),
                                SizedBox(height: 6),
                                Text('Verifikasi Softskill',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12)),
                                Text('Setujui, revisi, atau tolak pengajuan',
                                    style: TextStyle(
                                        fontSize: 10, color: Colors.grey)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Laporan pengaduan. Sengaja TIDAK menampilkan jumlah di
                        // sini: angkanya baru bisa dibaca dengan sandi admin, dan
                        // memintanya saat dashboard dibuka hanya menambah
                        // gesekan. Jumlahnya tampil setelah layarnya dibuka.
                        InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const AdminPpkptReportsScreen(),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFDF2F4),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFFECDD3)),
                            ),
                            child: const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.shield_rounded, size: 18, color: Color(0xFF881337)),
                                    Spacer(),
                                    Icon(Icons.arrow_forward_ios, size: 10, color: Colors.grey),
                                  ],
                                ),
                                SizedBox(height: 6),
                                Text('PPKPT Hotline', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                Text('Pantau laporan pengaduan rahasia',
                                    style: TextStyle(fontSize: 10, color: Colors.grey)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}










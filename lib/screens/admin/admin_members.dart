import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/admin_service.dart';
import '../../models/member.dart';
import '../../models/borrowing.dart';
import '../../widgets/admin_password_prompt.dart';
import 'admin_member_form.dart';
import 'admin_members_import.dart';

class AdminMembersScreen extends StatefulWidget {
  const AdminMembersScreen({super.key});

  @override
  State<AdminMembersScreen> createState() => _AdminMembersScreenState();
}

class _AdminMembersScreenState extends State<AdminMembersScreen> {
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<AdminService>(context, listen: false).fetchMembers();
    });
  }

  /// Daftar anggota yang cocok dengan pencarian.
  ///
  /// Disaring SEBELUM dibangun, bukan dengan mengembalikan kotak kosong di
  /// dalam itemBuilder: cara lama tetap membangun satu widget untuk setiap
  /// anggota yang tidak cocok, dan seluruh daftar tetap ikut dihitung.
  List<Member> _tersaring(List<Member> semua) {
    final kunci = _searchQuery.trim();
    if (kunci.isEmpty) return semua;
    return semua.where((m) {
      return m.nama.toLowerCase().contains(kunci) ||
          m.npm.toLowerCase().contains(kunci) ||
          (m.prodi ?? '').toLowerCase().contains(kunci);
    }).toList();
  }

  Future<void> _tambahAnggota() async {
    final dibuat = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AdminMemberFormScreen()),
    );
    if (!mounted) return;
    if (dibuat == true) {
      Provider.of<AdminService>(context, listen: false).fetchMembers(senyap: true);
    }
  }

  Future<void> _imporBerkas() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AdminMembersImportScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final adminService = Provider.of<AdminService>(context);
    final anggota = _tersaring(adminService.members);

    return Scaffold(
      appBar: AppBar(
        title: const Text('👥 Anggota Perpustakaan'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: 'Impor dari CSV',
            onPressed: _imporBerkas,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              adminService.fetchMembers();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _tambahAnggota,
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Tambah Anggota'),
      ),
      body: adminService.isLoading
          ? const Center(child: CircularProgressIndicator())
          : adminService.errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, size: 64, color: Colors.red),
                      const SizedBox(height: 16),
                      Text(adminService.errorMessage!, style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => adminService.fetchMembers(),
                        child: const Text('Coba Lagi'),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: 'Cari nama, User ID, atau program studi...',
                          prefixIcon: const Icon(Icons.search),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          filled: true,
                          fillColor: Colors.white,
                        ),
                        onChanged: (value) {
                          setState(() {
                            _searchQuery = value.toLowerCase();
                          });
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Row(
                        children: [
                          Text(
                            _searchQuery.isEmpty
                                ? '${adminService.members.length} anggota'
                                : '${anggota.length} dari ${adminService.members.length} anggota',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0D47A1),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: anggota.isEmpty
                          ? _kosong(adminService.members.isEmpty)
                          : ListView.builder(
                              // Ruang ekstra di bawah supaya kartu terakhir tidak
                              // tertutup tombol "Tambah Anggota" yang melayang.
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                              itemCount: anggota.length,
                              itemBuilder: (context, index) =>
                                  _buildMemberCard(context, anggota[index]),
                            ),
                    ),
                  ],
                ),
    );
  }

  /// Keadaan kosong dibedakan: "belum ada anggota sama sekali" dan "tidak ada
  /// yang cocok dengan pencarian" bukan hal yang sama, dan menampilkan tombol
  /// Tambah untuk yang kedua membuat admin mengira datanya hilang.
  Widget _kosong(bool benarBenarKosong) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              benarBenarKosong ? Icons.people_outline : Icons.search_off_rounded,
              size: 64,
              color: Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              benarBenarKosong ? 'Belum ada anggota terdaftar' : 'Tidak ada yang cocok',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 6),
            Text(
              benarBenarKosong
                  ? 'Tambahkan satu-satu lewat tombol di bawah, atau borongan '
                      'dari berkas CSV lewat ikon unggah di kanan atas.'
                  : 'Coba kata kunci lain, atau kosongkan kolom pencarian.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, height: 1.4, color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberCard(BuildContext context, Member member) {
    final prodi = (member.prodi ?? '').trim();
    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: member.nonaktif ? Colors.grey.shade600 : const Color(0xFF0D47A1),
          child: Text(
            member.nama.isNotEmpty ? member.nama[0].toUpperCase() : '?',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
        title: Text(
          member.nama,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'User ID: ${member.npm}${prodi.isNotEmpty ? ' • $prodi' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            Text('📚 ${member.totalBorrowings} buku dipinjam', style: const TextStyle(color: Colors.black54)),
            if (member.nonaktif) ...[
              const SizedBox(height: 4),
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.block_rounded, size: 14, color: Color(0xFFDC2626)),
                  SizedBox(width: 4),
                  Text(
                    'Nonaktif — tidak bisa masuk',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                ],
              ),
            ],
            if (member.alumni) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.school_rounded, size: 14, color: Color(0xFF0EA5E9)),
                  const SizedBox(width: 4),
                  Text(
                    _alumniLabel(member),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0EA5E9),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.key_rounded, color: Colors.orange),
              tooltip: 'Reset Password',
              onPressed: () => _showResetPasswordDialog(context, member),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.grey),
          ],
        ),
        onTap: () => _showMemberDetailDialog(context, member),
      ),
    );
  }

  void _showResetPasswordDialog(BuildContext context, Member member) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.key_rounded, color: Colors.orange, size: 28),
            SizedBox(width: 10),
            Text('Reset Password?'),
          ],
        ),
        content: Text(
          'Apakah Anda yakin ingin mereset password untuk:\n\n'
          '👤 ${member.nama}\n'
          '🆔 NPM: ${member.npm}\n\n'
          'Password lama akan dihapus. Mahasiswa harus mendaftar ulang dengan password baru.',
          style: const TextStyle(fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(context); // Close dialog
              final adminService = Provider.of<AdminService>(context, listen: false);
              final success = await adminService.resetPassword(member.npm);
              if (context.mounted) {
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('✅ Password untuk ${member.nama} berhasil direset! Mahasiswa dapat mendaftar ulang.'),
                      backgroundColor: Colors.green,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(adminService.errorMessage ?? '❌ Gagal mereset password'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text('Reset Password'),
          ),
        ],
      ),
    );
  }

  void _showMemberDetailDialog(BuildContext context, Member member) {
    final adminService = Provider.of<AdminService>(context, listen: false);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollController,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: const Color(0xFF0D47A1),
                    child: Text(
                      member.nama.isNotEmpty ? member.nama[0].toUpperCase() : '?',
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          member.nama,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        Text('User ID: ${member.npm}', style: const TextStyle(color: Colors.grey)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.key_rounded, color: Colors.orange),
                    tooltip: 'Reset Password',
                    onPressed: () {
                      Navigator.pop(context);
                      _showResetPasswordDialog(context, member);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _barisData('Program studi', (member.prodi ?? '').trim()),
              _barisData('Status akun',
                  member.nonaktif ? 'Nonaktif — tidak bisa masuk' : 'Aktif'),
              if ((member.role ?? '').trim().isNotEmpty)
                _barisData('Peran (role)', member.role!.trim()),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _ubahData(context, member),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Ubah Data'),
                    ),
                  ),
                ],
              ),
              const Divider(height: 32),
              _AlumniSection(member: member),
              const Divider(height: 32),
              const Text(
                '📋 Catatan Peminjaman Aktual',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
              ),
              const SizedBox(height: 12),

              FutureBuilder<List<Borrowing>>(
                future: adminService.fetchMemberBorrowings(member.npm),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }

                  if (snapshot.hasError) {
                    return Text('Error: ${snapshot.error}', style: const TextStyle(color: Colors.red));
                  }

                  final borrowings = snapshot.data ?? [];

                  if (borrowings.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: Text(
                          'Belum ada riwayat / catatan peminjaman.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: borrowings.map((b) {
                      Color statusColor = b.status == 'active'
                          ? Colors.green
                          : (b.status == 'overdue' ? Colors.red : Colors.grey);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        elevation: 1,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        child: ListTile(
                          title: Text(b.bookTitle, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          subtitle: Text('Pinjam: ${b.borrowDate.toString().split(' ')[0]}\nBatas: ${b.dueDate.toString().split(' ')[0]}'),
                          isThreeLine: true,
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: statusColor),
                            ),
                            child: Text(
                              b.status.toUpperCase(),
                              style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const Divider(height: 32),
              _bagianHapus(context, member),
            ],
          ),
        ),
      ),
    );
  }

  /// Satu baris "label — nilai" di lembar detail.
  Widget _barisData(String label, String nilai) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
            ),
          ),
          Expanded(
            child: Text(
              nilai.isEmpty ? '—' : nilai,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  /// Membuka layar form dari dalam lembar detail.
  ///
  /// Lembarnya ditutup lebih dulu: setelah data berubah, lembar yang masih
  /// terbuka akan menampilkan nama/prodi yang sudah tidak berlaku, dan tidak
  /// ada cara memperbaruinya tanpa membangun ulang seluruh lembar (yang di
  /// dalamnya ada kueri peminjaman).
  Future<void> _ubahData(BuildContext context, Member member) async {
    // Navigator diambil SEBELUM lembarnya ditutup: sesudah ditutup, konteks
    // itu sedang dibongkar, dan memakainya lagi untuk membuka layar baru
    // adalah pertaruhan yang tidak perlu.
    final navigator = Navigator.of(context);
    navigator.pop(); // tutup lembar detail
    await navigator.push<bool>(
      MaterialPageRoute(builder: (_) => AdminMemberFormScreen(member: member)),
    );
  }

  /// Bagian paling bawah lembar detail: menghapus anggota.
  ///
  /// Ditaruh paling bawah dan berwarna merah, dan sengaja TIDAK ada di kartu
  /// daftar: tindakan yang tidak bisa dibatalkan tidak boleh berada satu
  /// ketukan dari jempol yang sedang menggulir.
  Widget _bagianHapus(BuildContext context, Member member) {
    if (member.administrator) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lock_outline_rounded, size: 15, color: Colors.grey),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Akun administrator tidak bisa dihapus dari aplikasi. '
              'Nonaktifkan saja bila tidak dipakai lagi.',
              style: TextStyle(fontSize: 11.5, height: 1.4, color: Colors.grey.shade700),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '⚠️ Hapus Anggota',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: Color(0xFFDC2626),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Menghapus akun membuat orang ini tidak bisa masuk lagi dan '
          'melepaskannya dari semua grup obrolan. Riwayat peminjaman, kiriman '
          'linimasa, dan pesan lamanya TIDAK ikut terhapus, tetapi namanya '
          'berubah menjadi "Tanpa Nama".',
          style: TextStyle(fontSize: 11.5, height: 1.4, color: Colors.grey.shade800),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
              side: const BorderSide(color: Color(0xFFDC2626)),
            ),
            onPressed: () => _hapusAnggota(context, member),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Hapus Anggota'),
          ),
        ),
      ],
    );
  }

  /// Menghapus anggota, dengan konfirmasi ketik User ID + sandi admin.
  ///
  /// Riwayat yang akan kehilangan nama pemiliknya dihitung LEBIH DULU dan
  /// disebutkan jumlahnya: "akan terhapus" tanpa angka tidak memberi tahu
  /// apa pun tentang apa yang sebenarnya dipertaruhkan.
  Future<void> _hapusAnggota(BuildContext context, Member member) async {
    final adminService = Provider.of<AdminService>(context, listen: false);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final konfirmasi = await showDialog<String>(
      context: context,
      builder: (ctx) => _DialogHapusAnggota(member: member),
    );
    // Diperiksa pada `context` yang dipakai (context lembar detail), bukan
    // pada `mounted` milik State layar: yang bisa saja sudah dibuang adalah
    // lembarnya, dan justru itulah yang dipakai baris di bawah.
    if (!context.mounted) return;
    if (konfirmasi != member.npm.trim()) return;

    if (!await pastikanSandiAdmin(context)) return;
    if (!context.mounted) return;

    navigator.pop(); // tutup lembar detail: datanya akan berubah
    final hasil = await adminService.deleteMember(member.npm);

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          hasil.berhasil
              ? '✅ ${member.nama} dihapus.'
              : '❌ ${hasil.pesan}',
        ),
        backgroundColor: hasil.berhasil ? Colors.green : Colors.red,
        duration: Duration(seconds: hasil.berhasil ? 4 : 6),
      ),
    );
  }
}

/// Dialog konfirmasi penghapusan anggota.
///
/// Dua hal yang membuatnya tidak bisa dilewati karena salah ketuk:
///   1. Admin harus MENGETIK User ID-nya. Tombol "Ya" bisa tertekan tanpa
///      membaca; mengetik tidak.
///   2. Riwayat yang akan kehilangan nama pemiliknya dihitung lebih dulu dan
///      disebutkan jumlahnya.
///
/// Mengembalikan User ID yang diketik admin, atau null bila dibatalkan.
class _DialogHapusAnggota extends StatefulWidget {
  const _DialogHapusAnggota({required this.member});

  final Member member;

  @override
  State<_DialogHapusAnggota> createState() => _DialogHapusAnggotaState();
}

class _DialogHapusAnggotaState extends State<_DialogHapusAnggota> {
  final _ctrl = TextEditingController();
  Map<String, int>? _riwayat;
  bool _gagalHitung = false;

  @override
  void initState() {
    super.initState();
    _hitung();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _hitung() async {
    final adminService = Provider.of<AdminService>(context, listen: false);
    try {
      final hasil = await adminService.hitungRiwayatAnggota(widget.member.npm);
      if (!mounted) return;
      setState(() => _riwayat = hasil);
    } catch (_) {
      if (!mounted) return;
      setState(() => _gagalHitung = true);
    }
  }

  bool get _cocok => _ctrl.text.trim() == widget.member.npm.trim();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 28),
          SizedBox(width: 10),
          Text('Hapus Anggota?', style: TextStyle(fontSize: 17)),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Akun ${widget.member.nama} (${widget.member.npm}) akan dihapus '
              'permanen dan dilepaskan dari semua grup obrolan.',
              style: const TextStyle(fontSize: 13.5, height: 1.45),
            ),
            const SizedBox(height: 10),
            _daftarRiwayat(),
            if (widget.member.alumni) ...[
              const SizedBox(height: 8),
              Text(
                'Penanda alumni orang ini ikut hilang, jadi ia tidak bisa lagi '
                'menulis di Forum Alumni.',
                style: TextStyle(fontSize: 12, height: 1.4, color: Colors.grey.shade800),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              'Ketik User ID "${widget.member.npm}" untuk mengonfirmasi:',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _ctrl,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                hintText: 'User ID anggota',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
          onPressed: _cocok ? () => Navigator.pop(context, _ctrl.text.trim()) : null,
          child: const Text('Hapus Permanen'),
        ),
      ],
    );
  }

  Widget _daftarRiwayat() {
    if (_gagalHitung) {
      return Text(
        'Riwayatnya tidak bisa dihitung sekarang (sambungan bermasalah). '
        'Anggap saja ada riwayat yang akan kehilangan nama pemiliknya.',
        style: TextStyle(fontSize: 12, height: 1.4, color: Colors.grey.shade800),
      );
    }
    final riwayat = _riwayat;
    if (riwayat == null) {
      return const Row(
        children: [
          SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 8),
          Text('Menghitung riwayat…', style: TextStyle(fontSize: 12)),
        ],
      );
    }

    final bagian = <String>[];
    void tambah(String label, String kunci) {
      final n = riwayat[kunci] ?? 0;
      if (n > 0) bagian.add('$n $label');
    }

    tambah('peminjaman', 'peminjaman');
    tambah('kiriman linimasa', 'kiriman');
    tambah('pesan obrolan', 'pesan');

    final grup = riwayat['grup'] ?? 0;
    if (bagian.isEmpty && grup == 0) {
      return Text(
        'Tidak ada riwayat yang menunjuk akun ini.',
        style: TextStyle(fontSize: 12, height: 1.4, color: Colors.grey.shade800),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          bagian.isEmpty
              ? 'Akun ini tidak meninggalkan riwayat, kecuali keanggotaan grup.'
              : 'Riwayat yang TIDAK ikut terhapus, tetapi kehilangan nama '
                  'pemiliknya: ${bagian.join(', ')}.',
          style: TextStyle(fontSize: 12, height: 1.4, color: Colors.grey.shade800),
        ),
        if (grup > 0)
          Text(
            'Keanggotaan di $grup grup obrolan akan dibersihkan.',
            style: TextStyle(fontSize: 12, height: 1.4, color: Colors.grey.shade800),
          ),
      ],
    );
  }
}

/// Keterangan singkat penanda alumni untuk kartu anggota.
String _alumniLabel(Member member) {
  final parts = <String>[];
  final angkatan = member.angkatan?.trim() ?? '';
  final lulus = member.tahunLulus?.trim() ?? '';
  if (angkatan.isNotEmpty) parts.add('Angkatan $angkatan');
  if (lulus.isNotEmpty) parts.add('Lulus $lulus');
  return parts.isEmpty ? 'Alumni STIELM' : 'Alumni • ${parts.join(' • ')}';
}

/// Bagian "Status Alumni" di dalam lembar detail anggota.
///
/// Punya keadaan sendiri supaya perubahan yang belum disimpan tidak ikut
/// membangun ulang seluruh lembar detail (yang di dalamnya ada kueri
/// peminjaman lewat FutureBuilder).
class _AlumniSection extends StatefulWidget {
  const _AlumniSection({required this.member});

  final Member member;

  @override
  State<_AlumniSection> createState() => _AlumniSectionState();
}

class _AlumniSectionState extends State<_AlumniSection> {
  late bool _alumni;
  late final TextEditingController _angkatanCtrl;
  late final TextEditingController _tahunLulusCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _alumni = widget.member.alumni;
    _angkatanCtrl = TextEditingController(text: widget.member.angkatan ?? '');
    _tahunLulusCtrl = TextEditingController(text: widget.member.tahunLulus ?? '');
  }

  @override
  void dispose() {
    _angkatanCtrl.dispose();
    _tahunLulusCtrl.dispose();
    super.dispose();
  }

  bool get _isDirty =>
      _alumni != widget.member.alumni ||
      _angkatanCtrl.text.trim() != (widget.member.angkatan ?? '') ||
      _tahunLulusCtrl.text.trim() != (widget.member.tahunLulus ?? '');

  Future<void> _save() async {
    setState(() => _isSaving = true);
    final adminService = Provider.of<AdminService>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);

    final success = await adminService.updateMemberAlumni(
      npm: widget.member.npm,
      alumni: _alumni,
      angkatan: _angkatanCtrl.text,
      tahunLulus: _tahunLulusCtrl.text,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          success
              ? (_alumni
                  ? '✅ ${widget.member.nama} ditandai sebagai alumni.'
                  : '✅ Penanda alumni ${widget.member.nama} dicabut.')
              : (adminService.errorMessage ??
                  '❌ Gagal menyimpan. Sudahkah forum_alumni_and_group_chat.sql dijalankan?'),
        ),
        backgroundColor: success ? Colors.green : Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '🎓 Status Alumni',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0D47A1),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Hanya alumni (dan Admin/Dosen/Staf) yang boleh membuat postingan di '
          'Forum Alumni. Mahasiswa lain tetap bisa membaca dan berkomentar.',
          style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.35),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _alumni,
          activeThumbColor: const Color(0xFF0EA5E9),
          title: const Text(
            'Alumni STIELM',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          onChanged: _isSaving
              ? null
              : (value) => setState(() => _alumni = value),
        ),
        if (_alumni) ...[
          TextField(
            controller: _angkatanCtrl,
            enabled: !_isSaving,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Angkatan (tahun masuk)',
              hintText: 'mis. 2015',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tahunLulusCtrl,
            enabled: !_isSaving,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Tahun lulus',
              hintText: 'mis. 2019',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
            ),
            onPressed: (_isSaving || !_isDirty) ? null : _save,
            icon: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.save_rounded, size: 18),
            label: Text(_isSaving ? 'Menyimpan...' : 'Simpan Status Alumni'),
          ),
        ),
      ],
    );
  }
}






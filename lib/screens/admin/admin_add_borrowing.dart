import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../services/admin_service.dart';
import '../../services/admin_book_service.dart';

class AdminAddBorrowingScreen extends StatefulWidget {
  const AdminAddBorrowingScreen({super.key});

  @override
  State<AdminAddBorrowingScreen> createState() => _AdminAddBorrowingScreenState();
}

class _AdminAddBorrowingScreenState extends State<AdminAddBorrowingScreen> {
  String? _selectedNpm;
  String? _selectedBookTitle;
  DateTime _borrowDate = DateTime.now();
  DateTime _dueDate = DateTime.now().add(const Duration(days: 7));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Menggunakan AdminService yang sudah diperbaiki untuk mengambil data anggota
      Provider.of<AdminService>(context, listen: false).fetchMembers();
      Provider.of<AdminBookService>(context, listen: false).fetchAllBooks();
    });
  }

  @override
  Widget build(BuildContext context) {
    final adminService = Provider.of<AdminService>(context);
    final bookService = Provider.of<AdminBookService>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tambah Peminjaman'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pilih Anggota (Nama - NPM)', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              value: _selectedNpm,
              hint: const Text('Pilih Mahasiswa'),
              items: adminService.members
                  .map((m) => DropdownMenuItem(
                        value: m.npm,
                        child: Text('${m.nama} (${m.npm})', overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (val) => setState(() => _selectedNpm = val),
              decoration: InputDecoration(
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor: Colors.grey.shade50,
              ),
            ),
            const SizedBox(height: 24),
            const Text('Pilih Buku', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              value: _selectedBookTitle,
              hint: const Text('Pilih Judul Buku'),
              items: bookService.books
                  .map((b) => DropdownMenuItem(
                        value: b.title,
                        child: Text(b.title, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (val) => setState(() => _selectedBookTitle = val),
              decoration: InputDecoration(
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor: Colors.grey.shade50,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tanggal Pinjam', style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Text(DateFormat('dd/MM/yyyy').format(_borrowDate)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Batas Peminjaman', style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: _dueDate,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 30)),
                          );
                          if (date != null) setState(() => _dueDate = date);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            border: Border.all(color: const Color(0xFF0D47A1)),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(DateFormat('dd/MM/yyyy').format(_dueDate)),
                              const Icon(Icons.calendar_today, size: 16, color: Color(0xFF0D47A1)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 48),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: adminService.isLoading ? null : () async {
                  if (_selectedNpm == null || _selectedBookTitle == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Mohon lengkapi pilihan Anggota dan Buku!'), backgroundColor: Colors.orange),
                    );
                    return;
                  }
                  
                  final success = await adminService.addBorrowing(
                    _selectedNpm!,
                    _selectedBookTitle!,
                    DateFormat('yyyy-MM-dd').format(_borrowDate),
                    DateFormat('yyyy-MM-dd').format(_dueDate),
                  );
                  
                  if (success && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Peminjaman berhasil disimpan!'), backgroundColor: Colors.green),
                    );
                    Navigator.pop(context, true); // Kirim 'true' agar list bisa refresh
                  } else if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(adminService.errorMessage ?? 'Gagal menyimpan peminjaman'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D47A1),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: adminService.isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Simpan Peminjaman', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}





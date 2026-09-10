import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/admin_book.dart';
import '../../services/admin_book_service.dart';

class AdminAddBookScreen extends StatefulWidget {
  final AdminBook? book;

  const AdminAddBookScreen({super.key, this.book});

  @override
  State<AdminAddBookScreen> createState() => _AdminAddBookScreenState();
}

class _AdminAddBookScreenState extends State<AdminAddBookScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _authorController;
  late final TextEditingController _categoryController;
  late final TextEditingController _coverUrlController;
  late final TextEditingController _pdfUrlController;
  late final TextEditingController _totalCopiesController;
  late final TextEditingController _availableCopiesController;
  late final TextEditingController _descriptionController;
  bool _isSaving = false;

  bool get _isEditMode => widget.book != null;

  @override
  void initState() {
    super.initState();
    final b = widget.book;
    _titleController = TextEditingController(text: b?.title ?? '');
    _authorController = TextEditingController(text: b?.author ?? '');
    _categoryController = TextEditingController(text: b?.category ?? '');
    _coverUrlController = TextEditingController(text: b?.coverUrl ?? '');
    _pdfUrlController = TextEditingController(text: b?.pdfUrl ?? '');
    _totalCopiesController = TextEditingController(text: (b?.totalCopies ?? 1).toString());
    _availableCopiesController = TextEditingController(text: (b?.availableCopies ?? 1).toString());
    _descriptionController = TextEditingController(text: b?.description ?? '');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _categoryController.dispose();
    _coverUrlController.dispose();
    _pdfUrlController.dispose();
    _totalCopiesController.dispose();
    _availableCopiesController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _saveBook() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final bookService = Provider.of<AdminBookService>(context, listen: false);
    try {
      bool success = false;
      if (_isEditMode) {
        final updatedBook = AdminBook(
          id: widget.book!.id,
          title: _titleController.text.trim(),
          author: _authorController.text.trim(),
          category: _categoryController.text.trim(),
          coverUrl: _coverUrlController.text.trim(),
          pdfUrl: _pdfUrlController.text.trim(),
          totalCopies: int.tryParse(_totalCopiesController.text.trim()) ?? 1,
          availableCopies: int.tryParse(_availableCopiesController.text.trim()) ?? 1,
          description: _descriptionController.text.trim(),
        );
        success = await bookService.updateBook(updatedBook);
      } else {
        success = await bookService.addBook(
          title: _titleController.text.trim(),
          author: _authorController.text.trim(),
          category: _categoryController.text.trim(),
          coverUrl: _coverUrlController.text.trim(),
          pdfUrl: _pdfUrlController.text.trim(),
          totalCopies: int.tryParse(_totalCopiesController.text.trim()) ?? 1,
          availableCopies: int.tryParse(_availableCopiesController.text.trim()) ?? 1,
          description: _descriptionController.text.trim(),
        );
      }

      if (!mounted) return;

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEditMode ? 'Buku berhasil diperbarui!' : 'Buku berhasil ditambahkan!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(bookService.errorMessage ?? 'Gagal menyimpan buku.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: Text(_isEditMode ? 'Edit Buku' : 'Tambah Buku Baru'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildCardSection(
                title: 'Informasi Utama',
                children: [
                  _buildTextField(
                    controller: _titleController,
                    label: 'Judul Buku',
                    icon: Icons.book,
                    validator: (val) => val == null || val.trim().isEmpty ? 'Judul tidak boleh kosong' : null,
                  ),
                  const SizedBox(height: 12),
                  _buildTextField(
                    controller: _authorController,
                    label: 'Penulis / Pengarang',
                    icon: Icons.person_outline,
                    validator: (val) => val == null || val.trim().isEmpty ? 'Penulis tidak boleh kosong' : null,
                  ),
                  const SizedBox(height: 12),
                  _buildTextField(
                    controller: _categoryController,
                    label: 'Kategori',
                    icon: Icons.category_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildCardSection(
                title: 'Stok & Salinan',
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _buildTextField(
                          controller: _totalCopiesController,
                          label: 'Total Stok',
                          icon: Icons.inventory_2_outlined,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTextField(
                          controller: _availableCopiesController,
                          label: 'Tersedia',
                          icon: Icons.check_circle_outline,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildCardSection(
                title: 'File & Tautan',
                children: [
                  _buildTextField(
                    controller: _coverUrlController,
                    label: 'URL Gambar Cover',
                    icon: Icons.image_outlined,
                  ),
                  const SizedBox(height: 12),
                  _buildTextField(
                    controller: _pdfUrlController,
                    label: 'URL File PDF',
                    icon: Icons.picture_as_pdf_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildCardSection(
                title: 'Deskripsi',
                children: [
                  _buildTextField(
                    controller: _descriptionController,
                    label: 'Sinopsis / Deskripsi Buku',
                    icon: Icons.description_outlined,
                    maxLines: 4,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _isSaving ? null : _saveBook,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D47A1),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Text(
                        _isEditMode ? 'PERBARUI BUKU' : 'SIMPAN BUKU',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardSection({required String title, required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withAlpha(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0D47A1))),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }
}

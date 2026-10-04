import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'chat_room_screen.dart';

class BumkMarketplaceScreen extends StatefulWidget {
  final String currentUserId;
  final String currentUserName;
  final String currentUserRole;

  const BumkMarketplaceScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.currentUserRole,
  });

  @override
  State<BumkMarketplaceScreen> createState() => BumkMarketplaceScreenState();
}

class BumkMarketplaceScreenState extends State<BumkMarketplaceScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _selectedCategory = 'Semua';
  String _selectedLocation = 'Semua Lokasi';
  bool _showOnlyMyListings = false;
  bool _isSearching = false;
  final ImagePicker _picker = ImagePicker();

  final List<String> _categories = const [
    'Semua',
    'Buku & Diktat',
    'Elektronik & Gadget',
    'Makanan & Camilan',
    'Fashion & Hijab',
    'Jasa & Pengetikan',
    'Alat Tulis & Kuliah',
    'Hobi & Olahraga',
  ];

  final List<String> _conditions = const [
    'Baru',
    'Seperti Baru',
    'Bekas Terawat',
    'Layak Pakai',
  ];

  final List<String> _campusLocations = const [
    'Perpustakaan STIELM',
    'Kantin Kampus',
    'Lobi Rektorat',
    'Gedung A Lantai 1',
    'Gedung A Lantai 2',
    'Gedung B',
    'Area Parkir Kampus',
    'Sekitar Kampus Suryalaya',
  ];

  // Daftar kata kunci terlarang (Seksualitas, Narkoba/Obat Keras, Rokok/Vape/Miras)
  static const List<String> _prohibitedKeywords = [
    // 1. Narkoba, Obat Keras & Terlarang
    'narkoba', 'narkotika', 'ganja', 'sabu', 'shabu', 'ekstasi', 'inex',
    'tembakau gorila', 'sinte', 'tramadol', 'trihex', 'trihexyphenidyl',
    'alprazolam', 'dumolid', 'pil koplo', 'obat bius', 'aborsi', 'cytotec',
    'gastrul', 'obat penenang', 'psikotropika',

    // 2. Rokok, Vape & Minuman Keras
    'rokok', 'cerutu', 'tembakau', 'liquid vape', 'pod vape', 'vape',
    'miras', 'alkohol', 'ciu', 'arak', 'vodka', 'whiskey', 'whisky', 'tuak',

    // 3. Seksualitas, Konten Dewasa & Pornografi
    'sex toy', 'sextoy', 'dildo', 'vibrator', 'alat bantu seks', 'alat seksual',
    'alat seks', 'kondom', 'obat perangsang', 'perangsang', 'obat kuat',
    'viagra', 'pembesar mr p', 'pembesar payudara', 'vcs', 'open bo',
    'pornografi', 'bokep', 'lendir', 'sensual 18+',
  ];

  // Fungsi validasi kata terlarang berbasis token spasi (bebas false positive)
  static String? checkProhibitedContent(String text) {
    if (text.trim().isEmpty) return null;
    final lower = ' ${text.toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), ' ').replaceAll(RegExp(r'\s+'), ' ')} ';
    for (final word in _prohibitedKeywords) {
      final cleanWord = word.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
      if (cleanWord.isEmpty) continue;
      if (lower.contains(' $cleanWord ')) {
        return word;
      }
    }
    return null;
  }

  List<Map<String, dynamic>> _products = [];
  bool _isLoading = false;

  final List<Map<String, dynamic>> _dummyProducts = [
    {
      'id': '1',
      'title': 'Buku Manajemen Keuangan Edisi 4 - Eugene F. Brigham',
      'price': 45000,
      'category': 'Buku & Diktat',
      'seller_name': 'Andi Pratama',
      'seller_npm': '2101001',
      'seller_prodi': 'S1 Manajemen',
      'wa_number': '6281234567890',
      'condition': 'Bekas Terawat',
      'description': 'Kondisi 90% bersih tanpa coretan stabilo tebal. Pas untuk mata kuliah Manajemen Keuangan lanjutan semester 3 & 4. Bisa langsung janjian di Perpus.',
      'image_url': 'https://images.unsplash.com/photo-1544716278-ca5e3f4abd8c?w=800&auto=format&fit=crop',
      'image_urls': [
        'https://images.unsplash.com/photo-1544716278-ca5e3f4abd8c?w=800&auto=format&fit=crop',
        'https://images.unsplash.com/photo-1512820790803-83ca734da794?w=800&auto=format&fit=crop',
      ],
      'location': 'Perpustakaan STIELM',
      'created_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
    },
    {
      'id': '2',
      'title': 'Kalkulator Ilmiah Casio fx-991EX Original',
      'price': 185000,
      'category': 'Elektronik & Gadget',
      'seller_name': 'Siti Aisyah',
      'seller_npm': '2202015',
      'seller_prodi': 'KP (D3)',
      'wa_number': '6282233445566',
      'condition': 'Seperti Baru',
      'description': 'Lengkap dengan dus dan buku petunjuk. Dipakai hanya 1 semester saat praktikum statistik perbankan.',
      'image_url': 'https://images.unsplash.com/photo-1594980596870-8aa52a78d8cd?w=800&auto=format&fit=crop',
      'image_urls': [
        'https://images.unsplash.com/photo-1594980596870-8aa52a78d8cd?w=800&auto=format&fit=crop',
      ],
      'location': 'Gedung A Lantai 2',
      'created_at': DateTime.now().subtract(const Duration(hours: 5)).toIso8601String(),
    },
    {
      'id': '3',
      'title': 'Paket Camilan Makaroni Pedas Daun Jeruk (Isi 5 Pcs)',
      'price': 25000,
      'category': 'Makanan & Camilan',
      'seller_name': 'Rizky Maulana',
      'seller_npm': '2001099',
      'seller_prodi': 'S1 Manajemen',
      'wa_number': '6285712345678',
      'condition': 'Baru',
      'description': 'Camilan renyah teman nugas di perpustakaan atau kosan. Rasa gurih pedas daun jeruk nampol! Bisa COD langsung di area kantin.',
      'image_url': 'https://images.unsplash.com/photo-1599490659213-e2b9527bd087?w=800&auto=format&fit=crop',
      'image_urls': [
        'https://images.unsplash.com/photo-1599490659213-e2b9527bd087?w=800&auto=format&fit=crop',
      ],
      'location': 'Kantin Kampus',
      'created_at': DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
    },
  ];

  @override
  void initState() {
    super.initState();
    _fetchProducts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchProducts() async {
    setState(() => _isLoading = true);
    try {
      final res = await Supabase.instance.client
          .from('bumk_products')
          .select()
          .order('created_at', ascending: false);

      final List<Map<String, dynamic>> serverItems = List<Map<String, dynamic>>.from(res);
      if (serverItems.isNotEmpty) {
        setState(() {
          _products = serverItems;
          _isLoading = false;
        });
        return;
      }
    } catch (e) {
      debugPrint('Info fetch bumk_products: $e');
    }

    if (mounted) {
      setState(() {
        _products = List<Map<String, dynamic>>.from(_dummyProducts);
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _filteredProducts {
    final query = _searchCtrl.text.toLowerCase().trim();
    return _products.where((p) {
      final matchCat = _selectedCategory == 'Semua' || p['category'] == _selectedCategory;
      final matchLoc = _selectedLocation == 'Semua Lokasi' || (p['location'] ?? '').toString() == _selectedLocation;
      final matchOwner = !_showOnlyMyListings || p['seller_npm'].toString().trim() == widget.currentUserId.trim();
      final matchQuery = query.isEmpty ||
          p['title'].toString().toLowerCase().contains(query) ||
          (p['description'] ?? '').toString().toLowerCase().contains(query) ||
          p['seller_name'].toString().toLowerCase().contains(query);
      return matchCat && matchLoc && matchOwner && matchQuery;
    }).toList();
  }

  String _formatRupiah(num value) {
    final formatted = value.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]}.',
    );
    return 'Rp $formatted';
  }

  Future<String?> _uploadProductImage(File file, String userId) async {
    try {
      final fileExtension = file.path.contains('.') ? file.path.split('.').last : 'jpg';
      final fileName = 'bumk_${DateTime.now().millisecondsSinceEpoch}_${userId}_${file.hashCode}.$fileExtension';
      final storagePath = 'bumk/$fileName';

      await Supabase.instance.client.storage
          .from('campus-media')
          .upload(storagePath, file);

      final publicUrl = Supabase.instance.client.storage
          .from('campus-media')
          .getPublicUrl(storagePath);

      return publicUrl;
    } catch (e) {
      debugPrint('Error upload foto BUMK: $e');
      return null;
    }
  }

  Widget _buildFbHeaderPill({
    required String label,
    IconData? icon,
    bool isActive = false,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isActive ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 16,
                color: isActive ? Colors.white : const Color(0xFF0F172A),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isActive ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCategoryPickerModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Pilih Kategori',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 20),
                  itemBuilder: (context, idx) {
                    final cat = _categories[idx];
                    final isSel = _selectedCategory == cat;
                    return ListTile(
                      title: Text(
                        cat,
                        style: TextStyle(
                          fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                          color: isSel ? const Color(0xFF1769FF) : const Color(0xFF0F172A),
                        ),
                      ),
                      trailing: isSel ? const Icon(Icons.check_rounded, color: Color(0xFF1769FF)) : null,
                      onTap: () {
                        setState(() => _selectedCategory = cat);
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLocationFilterModal() {
    final allLocs = ['Semua Lokasi', ..._campusLocations];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Pilih Lokasi Kampus',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  itemCount: allLocs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 20),
                  itemBuilder: (context, idx) {
                    final loc = allLocs[idx];
                    final isSel = _selectedLocation == loc;
                    return ListTile(
                      leading: const Icon(Icons.location_on_outlined, size: 20, color: Color(0xFF64748B)),
                      title: Text(
                        loc,
                        style: TextStyle(
                          fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                          color: isSel ? const Color(0xFF1769FF) : const Color(0xFF0F172A),
                        ),
                      ),
                      trailing: isSel ? const Icon(Icons.check_rounded, color: Color(0xFF1769FF)) : null,
                      onTap: () {
                        setState(() => _selectedLocation = loc);
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void showSellProductSheet() {
    final titleCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final waCtrl = TextEditingController();
    String cat = _categories[1];
    String condition = _conditions[0];
    String location = _campusLocations[0];
    List<File> selectedImages = [];
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          Future<void> pickPhotos(ImageSource source) async {
            if (selectedImages.length >= 5) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Maksimal 5 foto per barang')),
              );
              return;
            }

            try {
              if (source == ImageSource.gallery) {
                final remaining = 5 - selectedImages.length;
                final picked = await _picker.pickMultiImage(
                  maxWidth: 1080,
                  maxHeight: 1080,
                  imageQuality: 75,
                );
                if (picked.isNotEmpty) {
                  setSheetState(() {
                    for (final p in picked.take(remaining)) {
                      selectedImages.add(File(p.path));
                    }
                  });
                }
              } else {
                final picked = await _picker.pickImage(
                  source: ImageSource.camera,
                  maxWidth: 1080,
                  maxHeight: 1080,
                  imageQuality: 75,
                );
                if (picked != null) {
                  setSheetState(() {
                    selectedImages.add(File(picked.path));
                  });
                }
              }
            } catch (e) {
              debugPrint('Error pick photo: $e');
            }
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 14,
              bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Pasang Iklan BUMK',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Jual barang/jasa khusus sivitas akademika STIELM',
                            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.grey),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(height: 20),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Foto Barang (${selectedImages.length}/5)',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      if (selectedImages.isNotEmpty)
                        TextButton(
                          onPressed: () => setSheetState(() => selectedImages.clear()),
                          style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          child: const Text('Hapus Semua', style: TextStyle(color: Colors.redAccent, fontSize: 11.5)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  SizedBox(
                    height: 94,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: selectedImages.length < 5 ? selectedImages.length + 1 : selectedImages.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, idx) {
                        if (idx == selectedImages.length && selectedImages.length < 5) {
                          return InkWell(
                            onTap: () {
                              showModalBottomSheet(
                                context: context,
                                backgroundColor: Colors.white,
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                                ),
                                builder: (mCtx) => SafeArea(
                                  child: Wrap(
                                    children: [
                                      ListTile(
                                        leading: const Icon(Icons.photo_library_rounded, color: Color(0xFF1E40AF)),
                                        title: const Text('Pilih dari Galeri', style: TextStyle(fontWeight: FontWeight.w600)),
                                        onTap: () {
                                          Navigator.pop(mCtx);
                                          pickPhotos(ImageSource.gallery);
                                        },
                                      ),
                                      ListTile(
                                        leading: const Icon(Icons.camera_alt_rounded, color: Color(0xFFF59E0B)),
                                        title: const Text('Ambil Foto Kamera', style: TextStyle(fontWeight: FontWeight.w600)),
                                        onTap: () {
                                          Navigator.pop(mCtx);
                                          pickPhotos(ImageSource.camera);
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              width: 90,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1E40AF).withValues(alpha: 0.1),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.add_a_photo_rounded, size: 20, color: Color(0xFF1E40AF)),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text('Tambah', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                                ],
                              ),
                            ),
                          );
                        }

                        final imgFile = selectedImages[idx];
                        return Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.file(
                                imgFile,
                                width: 90,
                                height: 94,
                                fit: BoxFit.cover,
                              ),
                            ),
                            Positioned(
                              top: 4,
                              left: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  idx == 0 ? 'Sampul' : '${idx + 1}',
                                  style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 4,
                              right: 4,
                              child: InkWell(
                                onTap: () => setSheetState(() => selectedImages.removeAt(idx)),
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: const BoxDecoration(
                                    color: Colors.black87,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.close, color: Colors.white, size: 12),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 16),

                  // 1. Kategori (Vertikal)
                  DropdownButtonFormField<String>(
                    initialValue: cat,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Kategori',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                    items: _categories.where((c) => c != 'Semua').map((c) {
                      return DropdownMenuItem(
                        value: c,
                        child: Text(c, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5)),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setSheetState(() => cat = val);
                    },
                  ),
                  const SizedBox(height: 12),

                  // 2. Judul Barang / Jasa (Vertikal)
                  TextField(
                    controller: titleCtrl,
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      labelText: 'Judul Barang / Jasa',
                      hintText: 'Misal: Buku Akuntansi Keuangan, Laptop ASUS...',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 3. Harga (Rp) (Vertikal)
                  TextField(
                    controller: priceCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    decoration: InputDecoration(
                      labelText: 'Harga (Rp)',
                      hintText: 'Misal: 50000',
                      prefixText: 'Rp ',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 4. Kondisi (Vertikal)
                  DropdownButtonFormField<String>(
                    initialValue: condition,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Kondisi',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                    items: _conditions.map((cond) {
                      return DropdownMenuItem(value: cond, child: Text(cond, style: const TextStyle(fontSize: 13.5)));
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setSheetState(() => condition = val);
                    },
                  ),
                  const SizedBox(height: 12),

                  // 5. Lokasi COD (Vertikal Penuh, tidak terpotong)
                  DropdownButtonFormField<String>(
                    initialValue: location,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Lokasi COD / Serah Terima',
                      prefixIcon: const Icon(Icons.location_on_outlined, color: Color(0xFF64748B), size: 20),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                    items: _campusLocations.map((loc) {
                      return DropdownMenuItem(
                        value: loc,
                        child: Text(loc, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5)),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setSheetState(() => location = val);
                    },
                  ),
                  const SizedBox(height: 12),

                  // 6. Nomor WhatsApp (Vertikal)
                  TextField(
                    controller: waCtrl,
                    keyboardType: TextInputType.phone,
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      labelText: 'Nomor WhatsApp (Opsional)',
                      hintText: 'Contoh: 081234567890',
                      prefixIcon: const Icon(Icons.phone_android_rounded, color: Color(0xFF10B981), size: 20),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 7. Deskripsi & Detail Barang (Vertikal)
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: 'Deskripsi & Detail Barang',
                      hintText: 'Jelaskan kondisi fisik, minus, kelengkapan, dll...',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 8. Tombol Tayangkan Iklan Sekarang (Gradasi Blue - Yellow)
                  Container(
                    width: double.infinity,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1E40AF), Color(0xFFF59E0B)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.check_circle_rounded, color: Colors.white),
                      label: Text(
                        isSubmitting ? 'Mengunggah Foto & Iklan...' : 'Tayangkan Iklan Sekarang',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: Colors.white),
                      ),
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              final title = titleCtrl.text.trim();
                              final priceStr = priceCtrl.text.trim();
                              final description = descCtrl.text.trim();

                              if (title.isEmpty || priceStr.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Judul dan harga wajib diisi!')),
                                );
                                return;
                              }

                              // Filter Validasi Konten Terlarang (Obat Terlarang, Seksualitas, Rokok/Vape/Miras)
                              final badWordInTitle = checkProhibitedContent(title);
                              final badWordInDesc = checkProhibitedContent(description);
                              final badWord = badWordInTitle ?? badWordInDesc;

                              if (badWord != null) {
                                showDialog(
                                  context: context,
                                  builder: (dCtx) => AlertDialog(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                    title: const Row(
                                      children: [
                                        Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 24),
                                        SizedBox(width: 8),
                                        Text('Barang Dilarang', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                      ],
                                    ),
                                    content: Text(
                                      'Iklan tidak dapat ditayangkan karena mengandung kata/kategori terlarang: "$badWord".\n\nBUMK STIELM melarang keras penjualan obat-obatan terlarang/keras, rokok/vape/miras, dan alat seksualitas/konten dewasa.',
                                      style: const TextStyle(fontSize: 13.5, height: 1.45),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(dCtx),
                                        child: const Text('Mengerti', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                                      ),
                                    ],
                                  ),
                                );
                                return;
                              }

                              final messenger = ScaffoldMessenger.of(context);
                              setSheetState(() => isSubmitting = true);

                              String cleanWa = waCtrl.text.trim().replaceAll(RegExp(r'[^0-9]'), '');
                              if (cleanWa.startsWith('0')) {
                                cleanWa = '62${cleanWa.substring(1)}';
                              }

                              List<String> uploadedUrls = [];
                              for (final imgFile in selectedImages) {
                                final url = await _uploadProductImage(imgFile, widget.currentUserId);
                                if (url != null && url.isNotEmpty) {
                                  uploadedUrls.add(url);
                                }
                              }

                              if (uploadedUrls.isEmpty) {
                                uploadedUrls.add('https://images.unsplash.com/photo-1523275335684-37898b6baf30?w=800&auto=format&fit=crop');
                              }

                              final newProduct = {
                                'id': DateTime.now().millisecondsSinceEpoch.toString(),
                                'title': title,
                                'price': num.tryParse(priceStr) ?? 0,
                                'category': cat,
                                'seller_name': widget.currentUserName,
                                'seller_npm': widget.currentUserId,
                                'seller_prodi': widget.currentUserRole == 'Dosen' ? 'Dosen STIELM' : 'Sivitas STIELM',
                                'wa_number': cleanWa,
                                'condition': condition,
                                'description': description.isEmpty ? 'Tidak ada catatan tambahan.' : description,
                                'image_url': uploadedUrls.first,
                                'image_urls': uploadedUrls,
                                'location': location,
                                'created_at': DateTime.now().toIso8601String(),
                              };

                              try {
                                await Supabase.instance.client.from('bumk_products').insert({
                                  'title': newProduct['title'],
                                  'price': newProduct['price'],
                                  'category': newProduct['category'],
                                  'seller_name': newProduct['seller_name'],
                                  'seller_npm': newProduct['seller_npm'],
                                  'seller_prodi': newProduct['seller_prodi'],
                                  'wa_number': newProduct['wa_number'],
                                  'condition': newProduct['condition'],
                                  'description': newProduct['description'],
                                  'image_url': newProduct['image_url'],
                                  'image_urls': newProduct['image_urls'],
                                  'location': newProduct['location'],
                                });
                              } catch (e) {
                                debugPrint('Info: tersimpan di memori lokal: $e');
                              }

                              if (!mounted) return;
                              setState(() {
                                _products.insert(0, newProduct);
                              });
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                              }
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('🎉 Barang Anda berhasil ditayangkan di BUMK Marketplace!'),
                                  backgroundColor: Color(0xFF10B981),
                                ),
                              );
                            },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openProductDetail(Map<String, dynamic> item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BumkProductDetailScreen(
          item: item,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          currentUserRole: widget.currentUserRole,
          categories: _categories,
          conditions: _conditions,
          campusLocations: _campusLocations,
          uploadProductImage: _uploadProductImage,
          onProductUpdated: (updated) {
            setState(() {
              final idx = _products.indexWhere((p) => p['id'].toString() == updated['id'].toString());
              if (idx != -1) {
                _products[idx] = updated;
              }
            });
          },
          onProductDeleted: (deletedId) {
            setState(() {
              _products.removeWhere((p) => p['id'].toString() == deletedId.toString());
            });
          },
        ),
      ),
    );
  }

  Widget _buildFacebookHeader() {
    return Container(
      color: Colors.white,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 6),

            // 1. Baris Judul "< Marketplace" & Icon Pencarian "Q"
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 16, 10),
              child: Row(
                children: [
                  if (Navigator.canPop(context))
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: Color(0xFF0F172A)),
                      onPressed: () => Navigator.maybePop(context),
                      splashRadius: 22,
                    )
                  else
                    const SizedBox(width: 6),
                  const Text(
                    'Marketplace',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                      letterSpacing: -0.6,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: () {
                      setState(() {
                        _isSearching = !_isSearching;
                        if (!_isSearching) {
                          _searchCtrl.clear();
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(22),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF1F5F9),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _isSearching ? Icons.close_rounded : Icons.search_rounded,
                        size: 21,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (_isSearching)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(21),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: TextField(
                    controller: _searchCtrl,
                    autofocus: true,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: const InputDecoration(
                      hintText: 'Cari barang di Marketplace...',
                      hintStyle: TextStyle(fontSize: 13, color: Colors.grey),
                      prefixIcon: Icon(Icons.search, size: 19, color: Colors.grey),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),

            // 2. Baris Tombol Aksi Pill ala Facebook
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  InkWell(
                    onTap: () {
                      setState(() {
                        _showOnlyMyListings = !_showOnlyMyListings;
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(_showOnlyMyListings ? 'Menampilkan iklan Anda' : 'Menampilkan semua barang'),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(24),
                    child: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: _showOnlyMyListings ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _showOnlyMyListings ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
                          width: 1,
                        ),
                      ),
                      child: Icon(
                        Icons.person_rounded,
                        size: 19,
                        color: _showOnlyMyListings ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  _buildFbHeaderPill(
                    label: 'Kotak Masuk',
                    icon: Icons.chat_bubble_outline_rounded,
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Buka tab Chat untuk melihat semua pesan masuk.'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 8),

                  _buildFbHeaderPill(
                    label: 'Jual',
                    icon: Icons.sell_outlined,
                    onTap: showSellProductSheet,
                  ),
                  const SizedBox(width: 8),

                  _buildFbHeaderPill(
                    label: _selectedCategory == 'Semua' ? 'Kategori' : _selectedCategory,
                    icon: Icons.category_outlined,
                    isActive: _selectedCategory != 'Semua',
                    onTap: _showCategoryPickerModal,
                  ),
                  const SizedBox(width: 8),

                  for (final cat in _categories.where((c) => c != 'Semua'))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _buildFbHeaderPill(
                        label: cat,
                        isActive: _selectedCategory == cat,
                        onTap: () {
                          setState(() {
                            if (_selectedCategory == cat) {
                              _selectedCategory = 'Semua';
                            } else {
                              _selectedCategory = cat;
                            }
                          });
                        },
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 6),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),

            // 3. Sub-header: "Pilihan hari ini" & "Tasikmalaya • Kampus STIELM"
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _showOnlyMyListings ? 'Iklan Saya' : 'Pilihan hari ini',
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  InkWell(
                    onTap: _showLocationFilterModal,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.location_on_rounded, size: 15, color: Color(0xFF2563EB)),
                          const SizedBox(width: 4),
                          Text(
                            _selectedLocation == 'Semua Lokasi' ? 'Tasikmalaya • Kampus STIELM' : _selectedLocation,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF2563EB),
                            ),
                          ),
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

  @override
  Widget build(BuildContext context) {
    final products = _filteredProducts;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: RefreshIndicator(
        onRefresh: _fetchProducts,
        color: const Color(0xFF1769FF),
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(
              child: _buildFacebookHeader(),
            ),
            if (_isLoading)
              const SliverFillRemaining(
                child: Center(
                  child: CircularProgressIndicator(color: Color(0xFF1769FF)),
                ),
              )
            else if (products.isEmpty)
              SliverFillRemaining(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.storefront_outlined, size: 54, color: Colors.grey.shade400),
                      const SizedBox(height: 10),
                      Text(
                        _showOnlyMyListings ? 'Anda belum memiliki iklan barang.' : 'Belum ada produk di kategori ini.',
                        style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Jadilah yang pertama menjual barang di kampus!',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 90),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.72,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = products[index];
                      final rawUrls = item['image_urls'];
                      List<String> photos = [];
                      if (rawUrls is List && rawUrls.isNotEmpty) {
                        photos = rawUrls.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
                      } else if (item['image_url'] != null && item['image_url'].toString().trim().isNotEmpty) {
                        photos = [item['image_url'].toString().trim()];
                      }

                      return InkWell(
                        onTap: () => _openProductDetail(item),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 11,
                                child: Stack(
                                  children: [
                                    ClipRRect(
                                      borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                                      child: CachedNetworkImage(
                                        imageUrl: photos.isNotEmpty ? photos.first : (item['image_url'] ?? ''),
                                        width: double.infinity,
                                        height: double.infinity,
                                        fit: BoxFit.cover,
                                        placeholder: (_, __) => Container(color: const Color(0xFFF1F5F9)),
                                        errorWidget: (_, __, ___) => Container(
                                          color: const Color(0xFFF1F5F9),
                                          child: const Icon(Icons.broken_image_rounded, color: Colors.grey),
                                        ),
                                      ),
                                    ),
                                    if (photos.length > 1)
                                      Positioned(
                                        top: 8,
                                        right: 8,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.65),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.photo_library_rounded, size: 11, color: Colors.white),
                                              const SizedBox(width: 3),
                                              Text(
                                                '${photos.length}',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    Positioned(
                                      bottom: 8,
                                      left: 8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.90),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          item['condition'] ?? 'Bagus',
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 7,
                                child: Padding(
                                  padding: const EdgeInsets.all(9.0),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _formatRupiah(item['price']),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14.5,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            item['title'],
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: Color(0xFF334155),
                                              height: 1.25,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Row(
                                        children: [
                                          const Icon(Icons.location_on_outlined, size: 11, color: Colors.grey),
                                          const SizedBox(width: 3),
                                          Expanded(
                                            child: Text(
                                              '${item['location'] ?? 'Kampus'}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: Colors.grey.shade600,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    childCount: products.length,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class BumkProductDetailScreen extends StatefulWidget {
  final Map<String, dynamic> item;
  final String currentUserId;
  final String currentUserName;
  final String currentUserRole;
  final List<String> categories;
  final List<String> conditions;
  final List<String> campusLocations;
  final Future<String?> Function(File file, String userId) uploadProductImage;
  final void Function(Map<String, dynamic> updatedProduct) onProductUpdated;
  final void Function(String deletedId) onProductDeleted;

  const BumkProductDetailScreen({
    super.key,
    required this.item,
    required this.currentUserId,
    required this.currentUserName,
    required this.currentUserRole,
    required this.categories,
    required this.conditions,
    required this.campusLocations,
    required this.uploadProductImage,
    required this.onProductUpdated,
    required this.onProductDeleted,
  });

  @override
  State<BumkProductDetailScreen> createState() => _BumkProductDetailScreenState();
}

class _BumkProductDetailScreenState extends State<BumkProductDetailScreen> {
  late Map<String, dynamic> _currentItem;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _currentItem = Map<String, dynamic>.from(widget.item);
  }

  String _formatRupiah(num value) {
    final formatted = value.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]}.',
    );
    return 'Rp $formatted';
  }

  String _formatTimeAgo(dynamic createdAt) {
    if (createdAt == null) return 'Baru saja';
    DateTime? dt;
    if (createdAt is DateTime) {
      dt = createdAt;
    } else {
      dt = DateTime.tryParse(createdAt.toString());
    }
    if (dt == null) return 'Baru saja';
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit yang lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam yang lalu';
    if (diff.inDays < 7) return '${diff.inDays} hari yang lalu';
    final local = dt.toLocal();
    return '${local.day}/${local.month}/${local.year}';
  }

  void _showEditSheet() {
    final titleCtrl = TextEditingController(text: _currentItem['title'] ?? '');
    final priceCtrl = TextEditingController(text: (_currentItem['price'] ?? 0).toString());
    final descCtrl = TextEditingController(text: _currentItem['description'] ?? '');
    final waCtrl = TextEditingController(text: (_currentItem['wa_number'] ?? '').toString());

    String cat = widget.categories.contains(_currentItem['category']) ? _currentItem['category'] : widget.categories[1];
    String condition = widget.conditions.contains(_currentItem['condition']) ? _currentItem['condition'] : widget.conditions[0];
    String location = widget.campusLocations.contains(_currentItem['location']) ? _currentItem['location'] : widget.campusLocations[0];

    final rawUrls = _currentItem['image_urls'];
    List<String> existingUrls = [];
    if (rawUrls is List && rawUrls.isNotEmpty) {
      existingUrls = rawUrls.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    } else if (_currentItem['image_url'] != null && _currentItem['image_url'].toString().trim().isNotEmpty) {
      existingUrls = [_currentItem['image_url'].toString().trim()];
    }

    List<File> newImages = [];
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final totalPhotos = existingUrls.length + newImages.length;

          Future<void> pickPhotos(ImageSource source) async {
            if (totalPhotos >= 5) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Maksimal 5 foto per barang')),
              );
              return;
            }

            try {
              if (source == ImageSource.gallery) {
                final remaining = 5 - totalPhotos;
                final picked = await _picker.pickMultiImage(
                  maxWidth: 1080,
                  maxHeight: 1080,
                  imageQuality: 75,
                );
                if (picked.isNotEmpty) {
                  setSheetState(() {
                    for (final p in picked.take(remaining)) {
                      newImages.add(File(p.path));
                    }
                  });
                }
              } else {
                final picked = await _picker.pickImage(
                  source: ImageSource.camera,
                  maxWidth: 1080,
                  maxHeight: 1080,
                  imageQuality: 75,
                );
                if (picked != null) {
                  setSheetState(() {
                    newImages.add(File(picked.path));
                  });
                }
              }
            } catch (e) {
              debugPrint('Error pick photo: $e');
            }
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 14,
              bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Edit Iklan BUMK',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Perbarui rincian atau foto barang Anda',
                            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.grey),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(height: 20),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Foto Barang ($totalPhotos/5)',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      if (totalPhotos > 0)
                        TextButton(
                          onPressed: () => setSheetState(() {
                            existingUrls.clear();
                            newImages.clear();
                          }),
                          style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          child: const Text('Hapus Semua', style: TextStyle(color: Colors.redAccent, fontSize: 11.5)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  SizedBox(
                    height: 94,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (int i = 0; i < existingUrls.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: CachedNetworkImage(
                                    imageUrl: existingUrls[i],
                                    width: 90,
                                    height: 94,
                                    fit: BoxFit.cover,
                                    placeholder: (_, __) => Container(color: const Color(0xFFF1F5F9)),
                                    errorWidget: (_, __, ___) => Container(
                                      color: const Color(0xFFF1F5F9),
                                      child: const Icon(Icons.broken_image_rounded, color: Colors.grey),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 4,
                                  left: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.65),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      i == 0 ? 'Sampul' : '${i + 1}',
                                      style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: InkWell(
                                    onTap: () => setSheetState(() => existingUrls.removeAt(i)),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: const BoxDecoration(
                                        color: Colors.black87,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.close, color: Colors.white, size: 12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        for (int j = 0; j < newImages.length; j++)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.file(
                                    newImages[j],
                                    width: 90,
                                    height: 94,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Positioned(
                                  top: 4,
                                  left: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.85),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'Baru',
                                      style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: InkWell(
                                    onTap: () => setSheetState(() => newImages.removeAt(j)),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: const BoxDecoration(
                                        color: Colors.black87,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.close, color: Colors.white, size: 12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        if (totalPhotos < 5)
                          InkWell(
                            onTap: () {
                              showModalBottomSheet(
                                context: context,
                                backgroundColor: Colors.white,
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                                ),
                                builder: (mCtx) => SafeArea(
                                  child: Wrap(
                                    children: [
                                      ListTile(
                                        leading: const Icon(Icons.photo_library_rounded, color: Color(0xFF1E40AF)),
                                        title: const Text('Pilih dari Galeri', style: TextStyle(fontWeight: FontWeight.w600)),
                                        onTap: () {
                                          Navigator.pop(mCtx);
                                          pickPhotos(ImageSource.gallery);
                                        },
                                      ),
                                      ListTile(
                                        leading: const Icon(Icons.camera_alt_rounded, color: Color(0xFFF59E0B)),
                                        title: const Text('Ambil Foto Kamera', style: TextStyle(fontWeight: FontWeight.w600)),
                                        onTap: () {
                                          Navigator.pop(mCtx);
                                          pickPhotos(ImageSource.camera);
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              width: 90,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1E40AF).withValues(alpha: 0.1),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.add_a_photo_rounded, size: 20, color: Color(0xFF1E40AF)),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text('Tambah', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // 1. Kategori (Vertikal)
                  DropdownButtonFormField<String>(
                    initialValue: cat,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Kategori',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                    items: widget.categories.where((c) => c != 'Semua').map((c) {
                      return DropdownMenuItem(
                        value: c,
                        child: Text(c, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5)),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setSheetState(() => cat = val);
                    },
                  ),
                  const SizedBox(height: 12),

                  // 2. Judul Barang / Jasa (Vertikal)
                  TextField(
                    controller: titleCtrl,
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      labelText: 'Judul Barang / Jasa',
                      hintText: 'Misal: Buku Akuntansi Keuangan, Laptop ASUS...',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 3. Harga (Rp) (Vertikal)
                  TextField(
                    controller: priceCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    decoration: InputDecoration(
                      labelText: 'Harga (Rp)',
                      hintText: 'Misal: 50000',
                      prefixText: 'Rp ',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 4. Kondisi (Vertikal)
                  DropdownButtonFormField<String>(
                    initialValue: condition,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Kondisi',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                    items: widget.conditions.map((cond) {
                      return DropdownMenuItem(value: cond, child: Text(cond, style: const TextStyle(fontSize: 13.5)));
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setSheetState(() => condition = val);
                    },
                  ),
                  const SizedBox(height: 12),

                  // 5. Lokasi COD (Vertikal Penuh, tidak terpotong)
                  DropdownButtonFormField<String>(
                    initialValue: location,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Lokasi COD / Serah Terima',
                      prefixIcon: const Icon(Icons.location_on_outlined, color: Color(0xFF64748B), size: 20),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                    items: widget.campusLocations.map((loc) {
                      return DropdownMenuItem(
                        value: loc,
                        child: Text(loc, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5)),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setSheetState(() => location = val);
                    },
                  ),
                  const SizedBox(height: 12),

                  // 6. Nomor WhatsApp (Vertikal)
                  TextField(
                    controller: waCtrl,
                    keyboardType: TextInputType.phone,
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      labelText: 'Nomor WhatsApp (Opsional)',
                      hintText: 'Contoh: 081234567890',
                      prefixIcon: const Icon(Icons.phone_android_rounded, color: Color(0xFF10B981), size: 20),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 7. Deskripsi & Detail Barang (Vertikal)
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: 'Deskripsi & Detail Barang',
                      hintText: 'Jelaskan kondisi fisik, minus, kelengkapan, dll...',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E40AF), width: 1.5)),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 8. Tombol Simpan Perubahan (Gradasi Blue - Yellow)
                  Container(
                    width: double.infinity,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1E40AF), Color(0xFFF59E0B)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.check_circle_rounded, color: Colors.white),
                      label: Text(
                        isSubmitting ? 'Menyimpan Perubahan...' : 'Simpan Perubahan Iklan',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: Colors.white),
                      ),
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              final title = titleCtrl.text.trim();
                              final priceStr = priceCtrl.text.trim();
                              final description = descCtrl.text.trim();

                              if (title.isEmpty || priceStr.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Judul dan harga wajib diisi!')),
                                );
                                return;
                              }

                              // Filter Validasi Konten Terlarang
                              final badWordInTitle = BumkMarketplaceScreenState.checkProhibitedContent(title);
                              final badWordInDesc = BumkMarketplaceScreenState.checkProhibitedContent(description);
                              final badWord = badWordInTitle ?? badWordInDesc;

                              if (badWord != null) {
                                showDialog(
                                  context: context,
                                  builder: (dCtx) => AlertDialog(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                    title: const Row(
                                      children: [
                                        Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 24),
                                        SizedBox(width: 8),
                                        Text('Barang Dilarang', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                      ],
                                    ),
                                    content: Text(
                                      'Iklan tidak dapat disimpan karena mengandung kata/kategori terlarang: "$badWord".\n\nBUMK STIELM melarang keras penjualan obat-obatan terlarang/keras, rokok/vape/miras, dan alat seksualitas/konten dewasa.',
                                      style: const TextStyle(fontSize: 13.5, height: 1.45),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(dCtx),
                                        child: const Text('Mengerti', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                                      ),
                                    ],
                                  ),
                                );
                                return;
                              }

                              final messenger = ScaffoldMessenger.of(context);
                              setSheetState(() => isSubmitting = true);

                              String cleanWa = waCtrl.text.trim().replaceAll(RegExp(r'[^0-9]'), '');
                              if (cleanWa.startsWith('0')) {
                                cleanWa = '62${cleanWa.substring(1)}';
                              }

                              List<String> finalUrls = List<String>.from(existingUrls);
                              if (newImages.isNotEmpty) {
                                final uploadTasks = newImages.map((img) => widget.uploadProductImage(img, widget.currentUserId));
                                final results = await Future.wait(uploadTasks);
                                finalUrls.addAll(results.whereType<String>());
                              }

                              if (finalUrls.isEmpty) {
                                finalUrls.add('https://images.unsplash.com/photo-1523275335684-37898b6baf30?w=800&auto=format&fit=crop');
                              }

                              final updatedProduct = Map<String, dynamic>.from(_currentItem);
                              updatedProduct['title'] = title;
                              updatedProduct['price'] = num.tryParse(priceStr) ?? 0;
                              updatedProduct['category'] = cat;
                              updatedProduct['condition'] = condition;
                              updatedProduct['location'] = location;
                              updatedProduct['wa_number'] = cleanWa;
                              updatedProduct['description'] = description.isEmpty ? 'Tidak ada catatan tambahan.' : description;
                              updatedProduct['image_url'] = finalUrls.first;
                              updatedProduct['image_urls'] = finalUrls;

                              try {
                                await Supabase.instance.client
                                    .from('bumk_products')
                                    .update({
                                      'title': updatedProduct['title'],
                                      'price': updatedProduct['price'],
                                      'category': updatedProduct['category'],
                                      'condition': updatedProduct['condition'],
                                      'location': updatedProduct['location'],
                                      'wa_number': updatedProduct['wa_number'],
                                      'description': updatedProduct['description'],
                                      'image_url': updatedProduct['image_url'],
                                      'image_urls': updatedProduct['image_urls'],
                                    })
                                    .eq('id', _currentItem['id']);
                              } catch (e) {
                                debugPrint('Info: diperbarui di memori lokal: $e');
                              }

                              if (!mounted) return;
                              setState(() {
                                _currentItem = updatedProduct;
                              });
                              widget.onProductUpdated(updatedProduct);

                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                              }
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('✅ Iklan barang berhasil diperbarui!'),
                                  backgroundColor: Color(0xFF10B981),
                                ),
                              );
                            },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPhotoCollage(List<String> imageUrls, String title) {
    if (imageUrls.isEmpty) {
      return AspectRatio(
        aspectRatio: 1 / 1,
        child: Container(
          color: const Color(0xFFF1F5F9),
          child: const Center(
            child: Icon(Icons.broken_image_rounded, size: 48, color: Colors.grey),
          ),
        ),
      );
    }

    void openViewer(int initialIndex) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MarketplacePhotoViewer(
            imageUrls: imageUrls,
            initialIndex: initialIndex,
            title: title,
          ),
        ),
      );
    }

    Widget photoItem(String url, int index, {bool isLastWithExtra = false, int extraCount = 0}) {
      return Expanded(
        child: GestureDetector(
          onTap: () => openViewer(index),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, __) => Container(color: const Color(0xFFF1F5F9)),
                errorWidget: (_, __, ___) => Container(
                  color: const Color(0xFFF1F5F9),
                  child: const Icon(Icons.broken_image_rounded, size: 32, color: Colors.grey),
                ),
              ),
              if (isLastWithExtra && extraCount > 0)
                Container(
                  color: Colors.black.withValues(alpha: 0.65),
                  alignment: Alignment.center,
                  child: Text(
                    '+$extraCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    const dividerGap = 2.0;

    if (imageUrls.length == 1) {
      return AspectRatio(
        aspectRatio: 1 / 1,
        child: GestureDetector(
          onTap: () => openViewer(0),
          child: CachedNetworkImage(
            imageUrl: imageUrls.first,
            fit: BoxFit.cover,
            placeholder: (_, __) => Container(color: const Color(0xFFF1F5F9)),
            errorWidget: (_, __, ___) => Container(
              color: const Color(0xFFF1F5F9),
              child: const Icon(Icons.broken_image_rounded, size: 48, color: Colors.grey),
            ),
          ),
        ),
      );
    }

    if (imageUrls.length == 2) {
      return AspectRatio(
        aspectRatio: 1 / 1,
        child: Row(
          children: [
            photoItem(imageUrls[0], 0),
            const SizedBox(width: dividerGap),
            photoItem(imageUrls[1], 1),
          ],
        ),
      );
    }

    if (imageUrls.length == 3) {
      return AspectRatio(
        aspectRatio: 1 / 1,
        child: Column(
          children: [
            Expanded(
              flex: 6,
              child: Row(
                children: [
                  photoItem(imageUrls[0], 0),
                  const SizedBox(width: dividerGap),
                  photoItem(imageUrls[1], 1),
                ],
              ),
            ),
            const SizedBox(height: dividerGap),
            Expanded(
              flex: 4,
              child: photoItem(imageUrls[2], 2),
            ),
          ],
        ),
      );
    }

    if (imageUrls.length == 4) {
      return AspectRatio(
        aspectRatio: 1 / 1,
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  photoItem(imageUrls[0], 0),
                  const SizedBox(width: dividerGap),
                  photoItem(imageUrls[1], 1),
                ],
              ),
            ),
            const SizedBox(height: dividerGap),
            Expanded(
              child: Row(
                children: [
                  photoItem(imageUrls[2], 2),
                  const SizedBox(width: dividerGap),
                  photoItem(imageUrls[3], 3),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final extra = imageUrls.length > 5 ? (imageUrls.length - 4) : 0;

    return AspectRatio(
      aspectRatio: 1 / 1,
      child: Column(
        children: [
          Expanded(
            flex: 6,
            child: Row(
              children: [
                photoItem(imageUrls[0], 0),
                const SizedBox(width: dividerGap),
                photoItem(imageUrls[1], 1),
              ],
            ),
          ),
          const SizedBox(height: dividerGap),
          Expanded(
            flex: 4,
            child: Row(
              children: [
                photoItem(imageUrls[2], 2),
                const SizedBox(width: dividerGap),
                photoItem(imageUrls[3], 3),
                const SizedBox(width: dividerGap),
                photoItem(
                  imageUrls[4],
                  4,
                  isLastWithExtra: extra > 0,
                  extraCount: extra,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rawUrls = _currentItem['image_urls'];
    List<String> imageUrls = [];
    if (rawUrls is List && rawUrls.isNotEmpty) {
      imageUrls = rawUrls.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    } else if (_currentItem['image_url'] != null && _currentItem['image_url'].toString().trim().isNotEmpty) {
      imageUrls = [_currentItem['image_url'].toString().trim()];
    }

    final bool isMyProduct = _currentItem['seller_npm'].toString().trim() == widget.currentUserId.trim() ||
        widget.currentUserRole.toLowerCase().contains('admin');
    final String title = (_currentItem['title'] ?? 'Barang Tanpa Judul').toString();
    final num price = _currentItem['price'] is num ? _currentItem['price'] : (num.tryParse(_currentItem['price']?.toString() ?? '0') ?? 0);
    final String category = (_currentItem['category'] ?? 'Umum').toString();
    final String condition = (_currentItem['condition'] ?? 'Bagus').toString();
    final String location = (_currentItem['location'] ?? 'Kampus STIELM').toString();
    final String description = (_currentItem['description'] ?? 'Tidak ada catatan tambahan.').toString();
    final String sellerName = (_currentItem['seller_name'] ?? 'Penjual').toString();
    final String sellerProdi = (_currentItem['seller_prodi'] ?? 'Sivitas STIELM').toString();
    final String sellerNpm = (_currentItem['seller_npm'] ?? '').toString();
    final String waNumber = (_currentItem['wa_number'] ?? '').toString().trim();
    final String timeAgoStr = _formatTimeAgo(_currentItem['created_at']);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        toolbarHeight: 56,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.pop(context),
          splashRadius: 22,
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
            letterSpacing: -0.4,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search_rounded, size: 23, color: Color(0xFF0F172A)),
            onPressed: () => Navigator.pop(context),
            splashRadius: 22,
          ),
          IconButton(
            icon: const Icon(Icons.share_outlined, size: 21, color: Color(0xFF0F172A)),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: '$title - ${_formatRupiah(price)} di BUMK Marketplace'));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Tautan produk berhasil disalin')),
              );
            },
            splashRadius: 22,
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4.0),
          child: Container(
            height: 4.0,
            width: double.infinity,
            color: const Color(0xFF64748B),
          ),
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Kolase Foto Facebook Marketplace (1/1 ratio) menempel rapi tepat di bawah batas abu tua
            _buildPhotoCollage(imageUrls, title),

            // 2. Info Judul, Harga, Waktu & Lokasi
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _formatRupiah(price),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Ditawarkan $timeAgoStr di $location',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 3. Card "Kirim pesan ke penjual" (Gradien Blue-Yellow Elegan + Opsi WhatsApp)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFE2E8F0),
                    width: 1.0,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFF1E40AF), Color(0xFFF59E0B)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.chat_bubble_rounded, size: 14, color: Colors.white),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Kirim pesan ke penjual',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14.5,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Text(
                        'Apa ini masih ada? 😊',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: Color(0xFF1E293B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Tombol Kirim Chat Internal (Gradien Blue - Yellow)
                    Container(
                      width: double.infinity,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF1E40AF), Color(0xFFF59E0B)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ChatRoomScreen(
                                myNpm: widget.currentUserId,
                                myName: widget.currentUserName,
                                targetNpm: sellerNpm,
                                targetName: sellerName,
                              ),
                            ),
                          );
                        },
                        child: const Text(
                          'Kirim',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14.5,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ),

                    // Tombol WhatsApp Langsung (Jika Penjual Mengisi Nomor WA)
                    if (waNumber.isNotEmpty) ...[
                      const SizedBox(height: 9),
                      SizedBox(
                        width: double.infinity,
                        height: 42,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF059669),
                            backgroundColor: const Color(0xFFECFDF5),
                            side: const BorderSide(color: Color(0xFFA7F3D0), width: 1.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.phone_android_rounded, size: 18, color: Color(0xFF10B981)),
                          label: Text(
                            'Hubungi WhatsApp: $waNumber',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Color(0xFF047857),
                            ),
                          ),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: waNumber));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Nomor WhatsApp $waNumber berhasil disalin ke papan klip!'),
                                backgroundColor: const Color(0xFF10B981),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),
            const Divider(height: 1, thickness: 1, color: Color(0xFFCBD5E1)),

            // 4. Keterangan Produk
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Keterangan',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16.5,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    description.trim().isNotEmpty ? description : 'Tidak ada keterangan tambahan.',
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.55,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 1, thickness: 1, color: Color(0xFFCBD5E1)),

            // 5. Rincian Produk (Kondisi, Kategori, Lokasi, WhatsApp)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Rincian Produk',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Kondisi', style: TextStyle(color: Colors.grey, fontSize: 13.5)),
                      Text(condition, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFF0F172A))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Kategori', style: TextStyle(color: Colors.grey, fontSize: 13.5)),
                      Text(category, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFF1769FF))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Lokasi COD', style: TextStyle(color: Colors.grey, fontSize: 13.5)),
                      Text(location, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFF0F172A))),
                    ],
                  ),
                  if (waNumber.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Nomor WhatsApp', style: TextStyle(color: Colors.grey, fontSize: 13.5)),
                        InkWell(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: waNumber));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Nomor WhatsApp $waNumber disalin!'),
                                backgroundColor: const Color(0xFF10B981),
                              ),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFA7F3D0)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.phone_android_rounded, size: 14, color: Color(0xFF059669)),
                                const SizedBox(width: 4),
                                Text(
                                  waNumber,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: Color(0xFF059669),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const Divider(height: 1, thickness: 1, color: Color(0xFFCBD5E1)),

            // 6. Profil Penjual
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: const Color(0xFF0D47A1),
                    child: Text(
                      sellerName.isNotEmpty ? sellerName[0].toUpperCase() : 'U',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                sellerName,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0F172A)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.verified_rounded, size: 15, color: Color(0xFF1769FF)),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '$sellerProdi • $location',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 7. Opsi Kelola (Edit / Hapus)
            if (isMyProduct) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1769FF),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                        label: const Text('Edit Iklan', style: TextStyle(fontWeight: FontWeight.bold)),
                        onPressed: _showEditSheet,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                          side: const BorderSide(color: Color(0xFFFECACA)),
                          backgroundColor: const Color(0xFFFEF2F2),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                        label: const Text('Hapus Iklan', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                        onPressed: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (dCtx) => AlertDialog(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              title: const Text('Hapus Barang?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                              content: const Text('Iklan barang ini akan ditarik dari BUMK Marketplace.'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Batal')),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                                  onPressed: () => Navigator.pop(dCtx, true),
                                  child: const Text('Hapus', style: TextStyle(color: Colors.white)),
                                ),
                              ],
                            ),
                          );

                          if (confirm == true) {
                            try {
                              await Supabase.instance.client
                                  .from('bumk_products')
                                  .delete()
                                  .eq('id', _currentItem['id']);
                            } catch (_) {}

                            widget.onProductDeleted(_currentItem['id'].toString());
                            if (context.mounted) {
                              Navigator.pop(context);
                            }
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

class MarketplacePhotoViewer extends StatefulWidget {
  final List<String> imageUrls;
  final int initialIndex;
  final String title;

  const MarketplacePhotoViewer({
    super.key,
    required this.imageUrls,
    required this.initialIndex,
    required this.title,
  });

  @override
  State<MarketplacePhotoViewer> createState() => _MarketplacePhotoViewerState();
}

class _MarketplacePhotoViewerState extends State<MarketplacePhotoViewer> {
  late int _currentIndex;
  late final PageController _pageCtrl;
  bool _isDownloading = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageCtrl = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _downloadImage() async {
    if (widget.imageUrls.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isDownloading = true);
    try {
      final currentUrl = widget.imageUrls[_currentIndex];
      final res = await http.get(Uri.parse(currentUrl));
      if (res.statusCode == 200) {
        Directory? dir;
        if (Platform.isAndroid) {
          final publicDownload = Directory('/storage/emulated/0/Download');
          if (publicDownload.existsSync()) {
            dir = publicDownload;
          }
        }
        dir ??= await getApplicationDocumentsDirectory();

        final fileName = 'BUMK_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final file = File('${dir.path}/$fileName');
        await file.writeAsBytes(res.bodyBytes);

        if (mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text('Foto berhasil disimpan ke folder Download:\n$fileName'),
              backgroundColor: const Color(0xFF10B981),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Gagal menyimpan foto: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.imageUrls.length > 1
              ? '${_currentIndex + 1} dari ${widget.imageUrls.length}'
              : widget.title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: _isDownloading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.download_rounded),
            onPressed: _isDownloading ? null : _downloadImage,
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pageCtrl,
        itemCount: widget.imageUrls.length,
        onPageChanged: (i) => setState(() => _currentIndex = i),
        itemBuilder: (context, i) {
          return InteractiveViewer(
            minScale: 0.8,
            maxScale: 4.0,
            child: Center(
              child: CachedNetworkImage(
                imageUrl: widget.imageUrls[i],
                fit: BoxFit.contain,
                placeholder: (_, __) => const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
                errorWidget: (_, __, ___) => const Icon(
                  Icons.broken_image_rounded,
                  size: 60,
                  color: Colors.white54,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

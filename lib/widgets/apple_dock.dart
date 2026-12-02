import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

/// Satu ikon di dalam [AppleDock].
class AppleDockItem {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final int badge;
  final bool aktif;

  const AppleDockItem({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
    this.badge = 0,
    this.aktif = false,
  });
}

/// Dock bergaya macOS: kaca buram, ikon membesar saat disentuh kursor, dan
/// tetangganya ikut terangkat sedikit.
///
/// Dibuat tanpa paket tambahan supaya tetap ringan di Web/PWA. Di layar sentuh
/// pembesaran hover tidak berlaku, tetapi ketukannya tetap berjalan.
class AppleDock extends StatefulWidget {
  final List<AppleDockItem> items;

  const AppleDock({super.key, required this.items});

  @override
  State<AppleDock> createState() => _AppleDockState();
}

class _AppleDockState extends State<AppleDock> {
  int? _hover;
  Timer? _timerKetuk;

  @override
  void dispose() {
    _timerKetuk?.cancel();
    super.dispose();
  }

  /// Di layar sentuh tidak ada hover. Mengetuk ikon tetap memunculkan label
  /// dan pembesaran selama sekejap, lalu dock kembali tenang.
  void _ketuk(int i, VoidCallback? onTap) {
    setState(() => _hover = i);
    _timerKetuk?.cancel();
    _timerKetuk = Timer(const Duration(milliseconds: 900), () {
      if (mounted && _hover == i) setState(() => _hover = null);
    });
    onTap?.call();
  }

  double _skala(int i) {
    final hover = _hover;
    if (hover == null) return 1;
    final jarak = (i - hover).abs();
    if (jarak == 0) return 1.30;
    if (jarak == 1) return 1.13;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final gelap = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      height: 106,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 74,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  decoration: BoxDecoration(
                    color: gelap
                        ? Colors.black.withValues(alpha: 0.44)
                        : Colors.white.withValues(alpha: 0.58),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: gelap
                          ? Colors.white.withValues(alpha: 0.13)
                          : Colors.white.withValues(alpha: 0.82),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: gelap ? 0.36 : 0.12,
                        ),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < widget.items.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  _ikon(i, widget.items[i]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ikon(int i, AppleDockItem item) {
    final aktif = _hover == i;
    final mati = item.onTap == null;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = i),
      onExit: (_) => setState(() {
        if (_hover == i) _hover = null;
      }),
      child: Semantics(
        button: !mati,
        label: item.label,
        child: GestureDetector(
          onTap: mati ? null : () => _ketuk(i, item.onTap),
          behavior: HitTestBehavior.opaque,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Label hanya muncul saat hover, jadi lebarnya tidak boleh ikut
              // menentukan lebar dock. Tanpa OverflowBox, label panjang seperti
              // "Belum lulus" membuat ikon melebar dan dock meluber di layar
              // PWA 320–360 px.
              SizedBox(
                width: 46,
                height: 22,
                child: OverflowBox(
                  maxWidth: 160,
                  alignment: Alignment.bottomCenter,
                  child: AnimatedOpacity(
                    opacity: aktif ? 1 : 0,
                    duration: const Duration(milliseconds: 120),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.label,
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Ruang ini menampung ikon yang membesar 1,3x tanpa menabrak
              // label di atasnya (46 x 0,3 = 13,8 px).
              const SizedBox(height: 14),
              AnimatedScale(
                scale: _skala(i),
                alignment: Alignment.bottomCenter,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: mati
                            ? null
                            : LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  item.color.withValues(alpha: 0.22),
                                  item.color.withValues(alpha: 0.10),
                                ],
                              ),
                        color:
                            mati ? Colors.grey.withValues(alpha: 0.12) : null,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: mati
                              ? Colors.grey.withValues(alpha: 0.18)
                              : item.color.withValues(alpha: 0.32),
                        ),
                        boxShadow: aktif && !mati
                            ? [
                                BoxShadow(
                                  color: item.color.withValues(alpha: 0.30),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ]
                            : null,
                      ),
                      child: Icon(
                        item.icon,
                        size: 22,
                        color: mati
                            ? Colors.grey.withValues(alpha: 0.6)
                            : item.color,
                      ),
                    ),
                    if (item.badge > 0)
                      Positioned(
                        top: -5,
                        right: -5,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 18),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF453A),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.9),
                              width: 1.2,
                            ),
                          ),
                          child: Text(
                            item.badge > 99 ? '99+' : '${item.badge}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 9,
                              height: 1,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    if (item.aktif)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: -7,
                        child: Center(
                          child: Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: item.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

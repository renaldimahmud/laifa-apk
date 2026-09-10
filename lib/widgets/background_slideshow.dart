import 'package:flutter/material.dart';
import 'dart:async';

class BackgroundSlideshow extends StatefulWidget {
  final Widget child;
  final List<String> imagePaths;
  final Duration interval;

  const BackgroundSlideshow({
    super.key,
    required this.child,
    required this.imagePaths,
    this.interval = const Duration(seconds: 5),
  });

  @override
  State<BackgroundSlideshow> createState() => _BackgroundSlideshowState();
}

class _BackgroundSlideshowState extends State<BackgroundSlideshow>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  int _currentIndex = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(_controller);
    _controller.forward();
    _startTimer();
  }

  void _startTimer() {
    _timer = Timer.periodic(widget.interval, (timer) {
      if (mounted) {
        _controller.reverse().then((_) {
          setState(() {
            _currentIndex = (_currentIndex + 1) % widget.imagePaths.length;
          });
          _controller.forward();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Background Image dengan Fade
          AnimatedBuilder(
            animation: _fadeAnimation,
            builder: (context, child) {
              return Opacity(
                opacity: _fadeAnimation.value,
                child: Image.asset(
                  widget.imagePaths[_currentIndex],
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      color: Colors.blue.shade900,
                      child: const Icon(
                        Icons.image_not_supported,
                        color: Colors.white30,
                        size: 50,
                      ),
                    );
                  },
                ),
              );
            },
          ),
          // Overlay Gelap (opsional, biar tulisan tetap terbaca)
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.4),
                  Colors.black.withValues(alpha: 0.5),
                ],
              ),
            ),
          ),
          // Konten Anak
          widget.child,
        ],
      ),
    );
  }
}




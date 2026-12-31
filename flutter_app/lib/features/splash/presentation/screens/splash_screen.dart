import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/routes/app_router.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/preferences_service.dart';

/// OrderBhojan Signature Reveal — Animated Startup Screen
/// Stages:
/// 1. Deep burgundy backdrop reveal (0–200ms)
/// 2. Official OrderBhojan master emblem scale & fade (120–500ms)
/// 3. Three subtle steam wisps rising above the food container (250–900ms)
/// 4. Thin golden delivery motion accent beneath the emblem (350–1000ms)
/// 5. Smooth transition to Home / Onboarding once startup checks settle
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Color _burgundyDeep = Color(0xFF240205);
  static const Color _burgundyCore = Color(0xFF3B0408);
  static const Color _goldAccent = Color(0xFFF5B73B);
  static const Color _ivoryText = Color(0xFFFFF7E6);

  late final AnimationController _controller;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<double> _steamProgress;
  late final Animation<double> _motionProgress;
  late final Animation<double> _wordmarkFade;

  Timer? _navigationTimer;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );

    _logoScale = Tween<double>(begin: 0.90, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.08, 0.45, curve: Curves.easeOutCubic),
      ),
    );
    _logoFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.05, 0.38, curve: Curves.easeOut),
      ),
    );
    _steamProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.22, 0.82, curve: Curves.easeOutCubic),
    );
    _motionProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.30, 0.88, curve: Curves.easeInOutCubic),
    );
    _wordmarkFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.35, 0.72, curve: Curves.easeOut),
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _navigateToNext();
        return;
      }
      _controller.forward();
      _navigationTimer = Timer(const Duration(milliseconds: 1200), _navigateToNext);
    });
  }

  void _navigateToNext() {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;

    bool isReturning = false;
    try {
      final user = FirebaseAuth.instance.currentUser;
      final prefs = sl<PreferencesService>();
      final hasCompleted = prefs.hasCompletedOnboarding();
      final savedAddresses = prefs.getSavedAddresses();
      isReturning = user != null || hasCompleted || savedAddresses.isNotEmpty;
    } catch (_) {
      isReturning = true;
    }

    context.go(isReturning ? AppRoutes.home : AppRoutes.onboarding);
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _burgundyCore,
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.15),
            radius: 1.0,
            colors: [_burgundyCore, _burgundyDeep],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Subtle rising steam wisps above the icon
                        SizedBox(
                          width: 96,
                          height: 24,
                          child: CustomPaint(
                            painter: _SteamWispsPainter(
                              progress: _steamProgress.value,
                              color: _ivoryText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        // Official OrderBhojan master emblem
                        ScaleTransition(
                          scale: _logoScale,
                          child: FadeTransition(
                            opacity: _logoFade,
                            child: Container(
                              width: 112,
                              height: 112,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(26),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    blurRadius: 24,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(26),
                                child: Image.asset(
                                  'assets/branding/orderbhojan-icon-master.png',
                                  width: 112,
                                  height: 112,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Thin golden delivery motion accent
                        SizedBox(
                          width: 140,
                          height: 4,
                          child: CustomPaint(
                            painter: _GoldenMotionLinePainter(
                              progress: _motionProgress.value,
                              color: _goldAccent,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                FadeTransition(
                  opacity: _wordmarkFade,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RichText(
                        text: const TextSpan(
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                          children: [
                            TextSpan(
                              text: 'Order',
                              style: TextStyle(color: _ivoryText),
                            ),
                            TextSpan(
                              text: 'Bhojan',
                              style: TextStyle(color: _goldAccent),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Homely food, delivered with love.',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: _ivoryText.withValues(alpha: 0.72),
                          letterSpacing: 0.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SteamWispsPainter extends CustomPainter {
  const _SteamWispsPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01) return;
    // Fade in gently then soften as steam rises
    final opacity = (progress < 0.5 ? progress * 2.0 : (1.0 - (progress - 0.5) * 1.4))
        .clamp(0.0, 0.65);
    if (opacity <= 0.01) return;

    final paint = Paint()
      ..color = color.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final lift = progress * 8.0;
    for (var i = 0; i < 3; i++) {
      final cx = size.width * (0.34 + i * 0.16);
      final baseY = size.height - 2 - lift;
      final path = Path()
        ..moveTo(cx, baseY)
        ..quadraticBezierTo(cx - 3.5, baseY - 6, cx + 1.5, baseY - 12);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_SteamWispsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _GoldenMotionLinePainter extends CustomPainter {
  const _GoldenMotionLinePainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01) return;
    final trackPaint = Paint()
      ..color = color.withValues(alpha: 0.18)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      trackPaint,
    );

    final span = size.width * 0.42;
    final startX = (size.width - span) * progress;
    final accentPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          color.withValues(alpha: 0.0),
          color.withValues(alpha: 0.95),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(startX, 0, span, size.height))
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(startX, size.height / 2),
      Offset(startX + span, size.height / 2),
      accentPaint,
    );
  }

  @override
  bool shouldRepaint(_GoldenMotionLinePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

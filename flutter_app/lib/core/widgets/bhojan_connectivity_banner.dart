import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../services/connectivity_service.dart';

/// Animated offline / online connected banner that slides smoothly from the top of the screen.
class BhojanConnectivityBanner extends StatefulWidget {
  final Widget child;

  const BhojanConnectivityBanner({super.key, required this.child});

  @override
  State<BhojanConnectivityBanner> createState() =>
      _BhojanConnectivityBannerState();
}

class _BhojanConnectivityBannerState extends State<BhojanConnectivityBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;

  bool _isOnline = true;
  bool _hasBeenOffline = false;
  Timer? _dismissTimer;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1.2),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ));

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );

    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      ConnectivityService.instance.startMonitoring();
    }
    _isOnline = ConnectivityService.instance.isOnline;
    ConnectivityService.instance.isOnlineNotifier.addListener(_onConnectivityChanged);
  }

  void _onConnectivityChanged() {
    final nowOnline = ConnectivityService.instance.isOnline;
    if (_isOnline == nowOnline) return;

    setState(() {
      _isOnline = nowOnline;
    });

    if (!_isOnline) {
      _hasBeenOffline = true;
      _dismissTimer?.cancel();
      _animController.forward();
    } else {
      if (_hasBeenOffline) {
        // Show "Back Online" banner, then auto-dismiss
        _animController.forward();
        _dismissTimer?.cancel();
        _dismissTimer = Timer(const Duration(milliseconds: 2500), () {
          if (mounted && _isOnline) {
            _animController.reverse();
          }
        });
      } else {
        _animController.reverse();
      }
    }
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    ConnectivityService.instance.isOnlineNotifier.removeListener(_onConnectivityChanged);
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            child: SlideTransition(
              position: _slideAnimation,
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Material(
                    elevation: 6,
                    borderRadius: BorderRadius.circular(16),
                    color: _isOnline
                        ? const Color(0xFF2E7D32) // Forest Green
                        : const Color(0xFFC62828), // Deep Crimson Red
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _isOnline
                                ? Icons.wifi_rounded
                                : Icons.wifi_off_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _isOnline
                                      ? 'Back Online'
                                      : 'No Internet Connection',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _isOnline
                                      ? 'Live kitchen & tracking sync restored'
                                      : 'Operating offline • Showing saved menu & orders',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    fontSize: 11,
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
              ),
            ),
          ),
        ),
      ],
    );
  }
}

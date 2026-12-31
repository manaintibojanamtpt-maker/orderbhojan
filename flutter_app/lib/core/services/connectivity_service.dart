import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Lightweight, dependable network connectivity monitor for OrderBhojan.
/// Does not depend on fragile native plugins; uses direct DNS/socket reachability.
class ConnectivityService {
  static final ConnectivityService _instance = ConnectivityService._internal();
  static ConnectivityService get instance => _instance;

  ConnectivityService._internal();

  final ValueNotifier<bool> isOnlineNotifier = ValueNotifier<bool>(true);
  Timer? _timer;
  bool _isChecking = false;

  bool get isOnline => isOnlineNotifier.value;

  void startMonitoring({Duration interval = const Duration(seconds: 5)}) {
    _timer?.cancel();
    _checkReachability();
    _timer = Timer.periodic(interval, (_) => _checkReachability());
  }

  void stopMonitoring() {
    _timer?.cancel();
    _timer = null;
  }

  Future<bool> checkNow() async {
    return _checkReachability();
  }

  Future<bool> _checkReachability() async {
    if (_isChecking) return isOnlineNotifier.value;
    _isChecking = true;

    bool online = false;
    try {
      final result = await InternetAddress.lookup('google.com')
          .timeout(const Duration(milliseconds: 2500));
      online = result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } catch (_) {
      // Secondary fallback check to Cloudflare / OpenDNS
      try {
        final fallback = await InternetAddress.lookup('one.one.one.one')
            .timeout(const Duration(milliseconds: 2000));
        online = fallback.isNotEmpty && fallback[0].rawAddress.isNotEmpty;
      } catch (_) {
        online = false;
      }
    } finally {
      _isChecking = false;
    }

    if (isOnlineNotifier.value != online) {
      isOnlineNotifier.value = online;
    }
    return online;
  }
}

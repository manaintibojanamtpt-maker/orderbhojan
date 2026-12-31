import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ActiveDeliveryLocation {
  final String? addressId;
  final String displayLabel;
  final String formattedAddress;
  final double? latitude;
  final double? longitude;
  final String source; // 'saved' | 'gps' | 'manual'
  final String geocodingStatus; // 'verified' | 'unverified'
  final DateTime selectedAt;

  const ActiveDeliveryLocation({
    this.addressId,
    required this.displayLabel,
    required this.formattedAddress,
    this.latitude,
    this.longitude,
    required this.source,
    required this.geocodingStatus,
    required this.selectedAt,
  });

  bool get hasValidCoordinates =>
      PreferencesService.isValidCoordinatePair(latitude, longitude);

  Map<String, dynamic> toJson() => {
        if (addressId != null) 'addressId': addressId,
        'displayLabel': displayLabel,
        'formattedAddress': formattedAddress,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        'source': source,
        'geocodingStatus': geocodingStatus,
        'selectedAt': selectedAt.toIso8601String(),
      };

  factory ActiveDeliveryLocation.fromJson(Map<String, dynamic> json) {
    return ActiveDeliveryLocation(
      addressId: json['addressId'] as String?,
      displayLabel: (json['displayLabel'] ?? '').toString(),
      formattedAddress: (json['formattedAddress'] ?? '').toString(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      source: (json['source'] ?? 'manual').toString(),
      geocodingStatus: (json['geocodingStatus'] ?? 'unverified').toString(),
      selectedAt: DateTime.tryParse((json['selectedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class PreferencesService {
  final SharedPreferences _prefs;

  static const String _keyActiveAddress = 'ob_active_address';
  static const String _keyActiveLat = 'ob_active_lat';
  static const String _keyActiveLng = 'ob_active_lng';
  static const String _keyActiveLocationMeta = 'ob_active_location_meta';
  static const String _keySavedAddresses = 'ob_saved_addresses';
  static const String _keyPureVeg = 'ob_pure_veg_filter';
  static const String _keyLanguage = 'ob_app_language';
  static const String _keyFavKitchens = 'ob_fav_kitchens';
  static const String _keyFavDishes = 'ob_fav_dishes';
  static const String _keyHasCompletedOnboarding = 'ob_has_completed_onboarding';

  PreferencesService(this._prefs);

  // No dummy mock addresses - user starts clean and adds/imports their real address
  static final List<Map<String, String>> defaultAddresses = const [];

  static bool isValidCoordinatePair(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    if (!lat.isFinite || !lng.isFinite) return false;
    if (lat == 0.0 && lng == 0.0) return false;
    if (lat < -90.0 || lat > 90.0 || lng < -180.0 || lng > 180.0) return false;
    return true;
  }

  Map<String, double>? getActiveCoordinates() {
    final lat = _prefs.getDouble(_keyActiveLat);
    final lng = _prefs.getDouble(_keyActiveLng);
    if (isValidCoordinatePair(lat, lng)) {
      return {'lat': lat!, 'lng': lng!};
    }
    // Self-heal ONLY from a saved address that explicitly matches activeAddress
    try {
      final active = getActiveAddress();
      if (active.isEmpty) return null;
      final saved = getSavedAddresses();
      for (final s in saved) {
        if (s['address'] == active || s['title'] == active) {
          final slat = double.tryParse(s['lat'] ?? '');
          final slng = double.tryParse(s['lng'] ?? '');
          if (isValidCoordinatePair(slat, slng)) {
            _prefs.setDouble(_keyActiveLat, slat!);
            _prefs.setDouble(_keyActiveLng, slng!);
            return {'lat': slat, 'lng': slng};
          }
          break;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> setActiveCoordinates(double lat, double lng) async {
    if (!isValidCoordinatePair(lat, lng)) {
      await clearActiveCoordinates();
      return;
    }
    await _prefs.setDouble(_keyActiveLat, lat);
    await _prefs.setDouble(_keyActiveLng, lng);
  }

  Future<void> clearActiveCoordinates() async {
    await _prefs.remove(_keyActiveLat);
    await _prefs.remove(_keyActiveLng);
  }

  /// Atomically updates active address and its coordinates (clearing stale coords if absent).
  Future<void> setActiveLocation({
    required String address,
    double? lat,
    double? lng,
    String? addressId,
    String? displayLabel,
    String source = 'manual',
  }) async {
    final cleanAddr = address.trim();
    final hasValidCoords = isValidCoordinatePair(lat, lng);
    await _prefs.setString(_keyActiveAddress, cleanAddr);
    if (hasValidCoords) {
      await _prefs.setDouble(_keyActiveLat, lat!);
      await _prefs.setDouble(_keyActiveLng, lng!);
    } else {
      await clearActiveCoordinates();
    }
    final meta = ActiveDeliveryLocation(
      addressId: addressId,
      displayLabel: (displayLabel?.trim().isNotEmpty == true)
          ? displayLabel!.trim()
          : cleanAddr,
      formattedAddress: cleanAddr,
      latitude: hasValidCoords ? lat : null,
      longitude: hasValidCoords ? lng : null,
      source: source,
      geocodingStatus: hasValidCoords ? 'verified' : 'unverified',
      selectedAt: DateTime.now(),
    );
    await _prefs.setString(_keyActiveLocationMeta, jsonEncode(meta.toJson()));
  }

  ActiveDeliveryLocation? getActiveDeliveryLocation() {
    final raw = _prefs.getString(_keyActiveLocationMeta);
    if (raw != null && raw.isNotEmpty) {
      try {
        return ActiveDeliveryLocation.fromJson(
            Map<String, dynamic>.from(jsonDecode(raw) as Map));
      } catch (_) {}
    }
    final addr = getActiveAddress();
    if (addr.isEmpty) return null;
    final coords = getActiveCoordinates();
    return ActiveDeliveryLocation(
      displayLabel: addr,
      formattedAddress: addr,
      latitude: coords?['lat'],
      longitude: coords?['lng'],
      source: 'manual',
      geocodingStatus: coords != null ? 'verified' : 'unverified',
      selectedAt: DateTime.now(),
    );
  }

  bool hasCompletedOnboarding() {
    return _prefs.getBool(_keyHasCompletedOnboarding) ?? false;
  }

  Future<void> setCompletedOnboarding(bool completed) async {
    await _prefs.setBool(_keyHasCompletedOnboarding, completed);
  }

  String getActiveAddress() {
    final active = _prefs.getString(_keyActiveAddress);
    if (active != null &&
        active.isNotEmpty &&
        !active.contains('Indiranagar') &&
        !active.contains('Bengaluru')) {
      return active;
    }
    return '';
  }

  Future<void> setActiveAddress(String address) async {
    await _prefs.setString(_keyActiveAddress, address);
  }

  List<Map<String, String>> getSavedAddresses() {
    final raw = _prefs.getString(_keySavedAddresses);
    if (raw == null || raw.isEmpty) {
      return [];
    }
    try {
      final decoded = jsonDecode(raw) as List;
      final list = decoded
          .map((e) => Map<String, String>.from(e as Map))
          .where((m) =>
              !(m['address']?.contains('Indiranagar') ?? false) &&
              !(m['address']?.contains('Bengaluru') ?? false))
          .toList();
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveAddresses(List<Map<String, String>> addresses) async {
    await _prefs.setString(_keySavedAddresses, jsonEncode(addresses));
  }

  Future<void> addSavedAddress(Map<String, String> address) async {
    final list = getSavedAddresses();
    final normAddr = (address['address'] ?? '').trim().toLowerCase();
    final id = (address['id'] ?? '').trim();
    list.removeWhere((existing) {
      final existingId = (existing['id'] ?? '').trim();
      final existingAddr = (existing['address'] ?? '').trim().toLowerCase();
      if (id.isNotEmpty && existingId == id) return true;
      return normAddr.isNotEmpty && existingAddr == normAddr;
    });
    list.insert(0, address);
    await saveAddresses(list);
  }

  /// Imports saved addresses from Firebase across all user devices upon Google/Auth login
  Future<void> syncAddressesFromFirestore({
    required String uid,
    required FirebaseFirestore firestore,
  }) async {
    try {
      final snapshot = await firestore
          .collection('customers')
          .doc(uid)
          .collection('addresses')
          .get();

      if (snapshot.docs.isNotEmpty) {
        final List<Map<String, String>> imported = [];
        String? defaultAddressId;
        String? defaultAddress;
        double? defaultLat;
        double? defaultLng;

        for (final doc in snapshot.docs) {
          final data = doc.data();
          final tag = data['label'] as String? ?? 'Home';
          final isDef = data['isDefault'] as bool? ?? false;
          String fullAddr = '';
          double? lat;
          double? lng;

          if (data['address'] is Map) {
            final a = data['address'] as Map<String, dynamic>;
            final formatted = a['formattedAddress'] as String?;
            if (formatted != null && formatted.trim().isNotEmpty) {
              fullAddr = formatted.trim();
            } else {
              final parts = [
                a['flat'] ?? a['building'],
                a['street'] ?? a['landmark'],
                a['areaName'] ?? a['area'],
                a['cityName'] ?? a['city'],
                a['stateName'] ?? a['state'],
                a['pincode'],
              ].where((p) => p != null && p.toString().trim().isNotEmpty).toList();
              fullAddr = parts.join(', ');
            }

            if (a['coordinates'] is Map) {
              final coords = a['coordinates'] as Map<String, dynamic>;
              lat = (coords['lat'] as num?)?.toDouble();
              lng = (coords['lng'] as num?)?.toDouble();
            }
          } else if (data['address'] is String) {
            fullAddr = data['address'] as String;
          }

          if (lat == null && data['lat'] != null) {
            lat = (data['lat'] as num?)?.toDouble();
          }
          if (lng == null && data['lng'] != null) {
            lng = (data['lng'] as num?)?.toDouble();
          }

          if (fullAddr.isNotEmpty &&
              !fullAddr.contains('Indiranagar') &&
              !fullAddr.contains('Bengaluru')) {
            final item = {
              'id': doc.id,
              'tag': tag,
              'title': '$tag, ${fullAddr.split(',').first}',
              'address': fullAddr,
              'eta': '25-35 mins',
              if (lat != null) 'lat': lat.toString(),
              if (lng != null) 'lng': lng.toString(),
            };
            imported.add(item);
            // Only honor explicit isDefault; never silently select the first saved address
            if (isDef && defaultAddress == null) {
              defaultAddressId = doc.id;
              defaultAddress = fullAddr;
              if (lat != null && lng != null) {
                defaultLat = lat;
                defaultLng = lng;
              }
            }
          }
        }

        if (imported.isNotEmpty) {
          await saveAddresses(imported);
          if (defaultAddress != null && getActiveAddress().isEmpty) {
            await setActiveLocation(
              addressId: defaultAddressId,
              address: defaultAddress,
              lat: defaultLat,
              lng: defaultLng,
              source: 'saved',
            );
          }
        }
      }
    } catch (_) {}
  }

  bool isPureVeg() {
    return _prefs.getBool(_keyPureVeg) ?? false;
  }

  Future<void> setPureVeg(bool val) async {
    await _prefs.setBool(_keyPureVeg, val);
  }

  String getLanguage() {
    return _prefs.getString(_keyLanguage) ?? 'English';
  }

  Future<void> setLanguage(String lang) async {
    await _prefs.setString(_keyLanguage, lang);
  }

  Set<String> getFavoriteKitchens() {
    final list = _prefs.getStringList(_keyFavKitchens) ?? [];
    return list.toSet();
  }

  Future<bool> toggleFavoriteKitchen(String kitchenId) async {
    final favs = getFavoriteKitchens();
    final bool isFavNow;
    if (favs.contains(kitchenId)) {
      favs.remove(kitchenId);
      isFavNow = false;
    } else {
      favs.add(kitchenId);
      isFavNow = true;
    }
    await _prefs.setStringList(_keyFavKitchens, favs.toList());
    return isFavNow;
  }

  bool isKitchenFavorite(String kitchenId) {
    return getFavoriteKitchens().contains(kitchenId);
  }

  Set<String> getFavoriteDishes() {
    final list = _prefs.getStringList(_keyFavDishes) ?? [];
    return list.toSet();
  }

  Future<bool> toggleFavoriteDish(String dishId) async {
    final favs = getFavoriteDishes();
    final bool isFavNow;
    if (favs.contains(dishId)) {
      favs.remove(dishId);
      isFavNow = false;
    } else {
      favs.add(dishId);
      isFavNow = true;
    }
    await _prefs.setStringList(_keyFavDishes, favs.toList());
    return isFavNow;
  }

  bool isDishFavorite(String dishId) {
    return getFavoriteDishes().contains(dishId);
  }

  // ── Checkout Idempotency & Attempt Tracking ─────────────────────────────
  // A persistent UUID persisted per device and session so retries of the same checkout
  // (network blip, timeout, 503/504) hit the backend's atomic CAS and return the
  // existing order instead of creating a duplicate. Only cleared after confirmed
  // server placement and successful local persistence.

  static const String keyCheckoutAttemptId = 'ob_checkout_attempt_id';

  String? getCheckoutAttemptId() => _prefs.getString(keyCheckoutAttemptId);

  Future<void> setCheckoutAttemptId(String value) =>
      _prefs.setString(keyCheckoutAttemptId, value);

  Future<void> clearCheckoutAttemptId() =>
      _prefs.remove(keyCheckoutAttemptId);

  // ── Offline Discovery & Menus Persistence ──────────────────────────────
  static const String keyCachedKitchens = 'ob_cached_kitchens_v2';
  static const String keyCachedDishesPrefix = 'ob_cached_dishes_v2_';
  static const String keyLastSyncRevision = 'ob_last_sync_revision';

  String? getCachedKitchensJson() => _prefs.getString(keyCachedKitchens);

  Future<void> setCachedKitchensJson(String json) =>
      _prefs.setString(keyCachedKitchens, json);

  String? getCachedDishesJson(String kitchenId) =>
      _prefs.getString('$keyCachedDishesPrefix$kitchenId');

  Future<void> setCachedDishesJson(String kitchenId, String json) =>
      _prefs.setString('$keyCachedDishesPrefix$kitchenId', json);

  int getLastSyncRevision() => _prefs.getInt(keyLastSyncRevision) ?? 0;

  Future<void> setLastSyncRevision(int revision) =>
      _prefs.setInt(keyLastSyncRevision, revision);
}

/// Lifecycle events for the persisted checkout attempt id (guest & authenticated).
///
/// The id is a dedup key, not a secret, so the decision to clear it is a pure
/// function of how the checkout request resolved — which keeps it
/// unit-testable without spinning up the checkout widget.
enum GuestCheckoutAttemptEvent {
  /// /checkout/place returned 200 and the canonical order was persisted locally.
  confirmedAndPersisted,

  /// Network error, timeout, non-200 or ambiguous response — retry safely.
  failedOrAmbiguous,

  /// The customer navigated away while the request was unresolved.
  abandoned,
}

typedef CheckoutAttemptEvent = GuestCheckoutAttemptEvent;

/// Whether the persisted checkout attempt id should be removed now.
///
/// The id must survive failures and ambiguity so a retry hits the backend's
/// atomic CAS instead of creating a duplicate order. It is cleared only once
/// the order is confirmed and persisted, or — on explicit abandon — only when
/// no checkout request is still unresolved, because an in-flight request may
/// already have created the order on the server.
bool shouldClearGuestCheckoutAttemptId({
  required bool inFlight,
  required GuestCheckoutAttemptEvent event,
}) {
  switch (event) {
    case GuestCheckoutAttemptEvent.confirmedAndPersisted:
      return true;
    case GuestCheckoutAttemptEvent.failedOrAmbiguous:
      return false;
    case GuestCheckoutAttemptEvent.abandoned:
      return !inFlight;
  }
}

bool shouldClearCheckoutAttemptId({
  required bool inFlight,
  required CheckoutAttemptEvent event,
}) =>
    shouldClearGuestCheckoutAttemptId(inFlight: inFlight, event: event);

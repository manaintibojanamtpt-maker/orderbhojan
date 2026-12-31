import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../../core/config/environment_config.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/preferences_service.dart';
import '../../domain/entities/dietary_classification.dart';
import '../../domain/entities/kitchen.dart';
import '../models/dish_item.dart';

/// Thrown/returned when the live backend cannot be reached. Callers use it to
/// show a user-visible error instead of fabricating static data.
class KitchenApiFailure implements Exception {
  final String message;
  KitchenApiFailure(this.message);

  @override
  String toString() => 'KitchenApiFailure: $message';
}

class KitchenFetchResult {
  final List<Kitchen> kitchens;
  final KitchenApiFailure? failure;
  final bool isStale;
  final String? syncRevision;

  const KitchenFetchResult(
    this.kitchens, [
    this.failure,
    this.isStale = false,
    this.syncRevision,
  ]);

  bool get hasFailure => failure != null;
  bool get isFromRemote => failure == null;
}

class DishFetchResult {
  final List<DishItem> dishes;
  final KitchenApiFailure? failure;
  final bool isStale;
  final String? menuSyncRevision;

  const DishFetchResult(
    this.dishes, [
    this.failure,
    this.isStale = false,
    this.menuSyncRevision,
  ]);

  bool get hasFailure => failure != null;
}

class _CachedKitchenEntry {
  final List<Kitchen> kitchens;
  final DateTime timestamp;
  final String? syncRevision;

  const _CachedKitchenEntry({
    required this.kitchens,
    required this.timestamp,
    this.syncRevision,
  });
}

class KitchenRepository {
  final FirebaseFirestore? _firestore;
  final Dio? _dio;
  static final Map<String, String> _contextTokens = {};
  static final Map<String, _CachedKitchenEntry> _cachedKitchensByLocation = {};
  static final Map<String, List<DishItem>> _cachedDishes = {};
  static final Map<String, DateTime> _cachedDishesTimestamp = {};
  static final Map<String, String> _cachedMenuRevisions = {};
  static String? _lastKnownPoolSyncRevision;
  static DateTime? _lastRevisionCheckAt;

  static String? getContextToken(String kitchenId) {
    return _contextTokens[kitchenId];
  }

  @visibleForTesting
  static void clearCacheForTesting() {
    _contextTokens.clear();
    _cachedKitchensByLocation.clear();
    _cachedDishes.clear();
    _cachedDishesTimestamp.clear();
    _cachedMenuRevisions.clear();
    _lastKnownPoolSyncRevision = null;
    _lastRevisionCheckAt = null;
  }

  /// Checks `/api/marketplace/sync/revision` and immediately clears local
  /// kitchen/menu caches if an owner updated settings on bhojanos.com.
  Future<bool> syncWithServerRevision({bool force = false}) async {
    if (_dio == null) return false;
    final now = DateTime.now();
    if (!force &&
        _lastRevisionCheckAt != null &&
        now.difference(_lastRevisionCheckAt!) < const Duration(seconds: 5)) {
      return false;
    }
    _lastRevisionCheckAt = now;
    try {
      final res = await _dio.get(
        '/api/marketplace/sync/revision',
        options: Options(
          receiveTimeout: const Duration(seconds: 6),
          headers: const {'Cache-Control': 'no-cache'},
        ),
      );
      if (res.statusCode == 200 && res.data is Map) {
        final root = Map<String, dynamic>.from(res.data as Map);
        final value = root['value'] is Map
            ? Map<String, dynamic>.from(root['value'] as Map)
            : root;
        final nextRev = value['poolSyncRevision']?.toString();
        if (nextRev != null && nextRev.isNotEmpty) {
          final changed = _lastKnownPoolSyncRevision != null &&
              _lastKnownPoolSyncRevision != nextRev;
          _lastKnownPoolSyncRevision = nextRev;
          if (changed) {
            _cachedKitchensByLocation.clear();
            _cachedDishes.clear();
            _cachedDishesTimestamp.clear();
            _cachedMenuRevisions.clear();
            return true;
          }
        }
      }
    } catch (_) {
      // Non-blocking: fall back to short TTL if offline.
    }
    return false;
  }

  KitchenRepository({
    FirebaseFirestore? firestore,
    Dio? dio,
  })  : _firestore = firestore,
        _dio = dio;

  static String _locationCacheKey(double? lat, double? lng) {
    if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) {
      return 'no_coords';
    }
    return '${lat.toStringAsFixed(3)}:${lng.toStringAsFixed(3)}';
  }

  Future<KitchenFetchResult> getKitchens({
    bool? vegOnly,
    String? searchQuery,
    double? userLat,
    double? userLng,
    bool forceRefresh = false,
  }) async {
    double? activeLat = userLat;
    double? activeLng = userLng;
    if (activeLat == null || activeLng == null) {
      if (sl.isRegistered<PreferencesService>()) {
        final coords = sl<PreferencesService>().getActiveCoordinates();
        activeLat = coords?['lat'];
        activeLng = coords?['lng'];
      }
    }

    final locKey = _locationCacheKey(activeLat, activeLng);
    if (!forceRefresh && _cachedKitchensByLocation.containsKey(locKey)) {
      await syncWithServerRevision();
    }
    final cachedEntry = _cachedKitchensByLocation[locKey];

    // Warm cache-first return ONLY for the exact same location key & short TTL
    if (!forceRefresh &&
        cachedEntry != null &&
        DateTime.now().difference(cachedEntry.timestamp) <
            const Duration(seconds: 30) &&
        (searchQuery == null || searchQuery.isEmpty)) {
      return KitchenFetchResult(
        _filterKitchens(cachedEntry.kitchens, vegOnly, searchQuery),
        null,
        false,
        cachedEntry.syncRevision,
      );
    }

    final KitchenFetchResult remoteResult =
        await _fetchRemoteKitchens(activeLat, activeLng);

    if (!remoteResult.hasFailure) {
      final deduped = _dedupeKitchens(remoteResult.kitchens);
      _cachedKitchensByLocation[locKey] = _CachedKitchenEntry(
        kitchens: deduped,
        timestamp: DateTime.now(),
        syncRevision: remoteResult.syncRevision,
      );
      return KitchenFetchResult(
        _filterKitchens(deduped, vegOnly, searchQuery),
        null,
        false,
        remoteResult.syncRevision,
      );
    }

    // Backend failed: return same-location cache ONLY with explicit isStale=true,
    // never cross-location cache and never fabricated static kitchens.
    if (cachedEntry != null && cachedEntry.kitchens.isNotEmpty) {
      return KitchenFetchResult(
        _filterKitchens(cachedEntry.kitchens, vegOnly, searchQuery),
        remoteResult.failure,
        true,
        cachedEntry.syncRevision,
      );
    }

    return KitchenFetchResult(const [], remoteResult.failure);
  }

  Future<KitchenFetchResult> _fetchRemoteKitchens(
    double? activeLat,
    double? activeLng,
  ) async {
    if (_dio == null) {
      return KitchenFetchResult(const [], KitchenApiFailure('No HTTP client.'));
    }

    final List<Kitchen> remoteList = [];
    KitchenApiFailure? lastFailure;
    bool any200 = false;
    String? syncRevision;

    Future<void> attempt() async {
      lastFailure = null;
      try {
        final hasCoords = activeLat != null &&
            activeLng != null &&
            activeLat.isFinite &&
            activeLng.isFinite;

        final discoveryParams = hasCoords
            ? <String, dynamic>{'lat': activeLat, 'lng': activeLng}
            : null;

        final futures = <Future<Response<dynamic>?>>[
          _dio
              .get(
                '/api/marketplace/discovery',
                queryParameters: discoveryParams,
                options: Options(receiveTimeout: const Duration(seconds: 12)),
              )
              .then<Response<dynamic>?>((r) => r)
              .catchError((e) {
            lastFailure ??= KitchenApiFailure('Discovery API: $e');
            return null;
          }),
          if (hasCoords)
            _dio
                .get(
                  '/api/marketplace/discovery/featured',
                  queryParameters: discoveryParams,
                  options: Options(receiveTimeout: const Duration(seconds: 12)),
                )
                .then<Response<dynamic>?>((r) => r)
                .catchError((e) {
              lastFailure ??= KitchenApiFailure('Featured API: $e');
              return null;
            }),
        ];

        final responses = await Future.wait(futures);
        final discoveryResponse = responses[0];
        final featResponse = responses.length > 1 ? responses[1] : null;

        if (featResponse != null &&
            featResponse.statusCode == 200 &&
            featResponse.data is Map) {
          any200 = true;
          Map<String, dynamic> data =
              Map<String, dynamic>.from(featResponse.data as Map);
          if (data['value'] is Map) {
            data = Map<String, dynamic>.from(data['value'] as Map);
          }
          final collection = data['collection'];
          final restaurants =
              collection is Map ? collection['restaurants'] as List? : null;
          if (restaurants != null) {
            for (final r in restaurants) {
              if (r is Map) {
                _parseAndAddRemoteRestaurant(
                    Map<String, dynamic>.from(r), remoteList);
              }
            }
          } else if (data['restaurant'] is Map) {
            _parseAndAddRemoteRestaurant(
                Map<String, dynamic>.from(data['restaurant'] as Map),
                remoteList);
          }
        }

        if (discoveryResponse != null &&
            discoveryResponse.statusCode == 200 &&
            discoveryResponse.data is Map) {
          any200 = true;
          final rawRoot =
              Map<String, dynamic>.from(discoveryResponse.data as Map);
          final meta = rawRoot['meta'];
          if (meta is Map) {
            final rev = meta['poolSyncRevision'] ?? meta['tenantSyncRevision'];
            if (rev is String && rev.isNotEmpty) {
              syncRevision = rev;
            }
          }
          Map<String, dynamic> data = rawRoot;
          if (data['value'] is Map) {
            data = Map<String, dynamic>.from(data['value'] as Map);
          }
          if (syncRevision == null && data['poolSyncRevision'] is String) {
            syncRevision = data['poolSyncRevision'] as String;
          }
          final collections = data['collections'] as List<dynamic>?;
          if (collections != null) {
            for (final col in collections) {
              if (col is Map && col['restaurants'] is List) {
                for (final r in col['restaurants'] as List) {
                  if (r is Map) {
                    _parseAndAddRemoteRestaurant(
                        Map<String, dynamic>.from(r), remoteList);
                  }
                }
              }
            }
          }
          final directRestaurants = data['restaurants'] as List<dynamic>?;
          if (directRestaurants != null) {
            for (final r in directRestaurants) {
              if (r is Map) {
                _parseAndAddRemoteRestaurant(
                    Map<String, dynamic>.from(r), remoteList);
              }
            }
          }
        }
      } catch (e) {
        lastFailure ??= KitchenApiFailure('Discovery API: $e');
      }
    }

    await attempt();
    if (!any200 && lastFailure != null) {
      remoteList.clear();
      await attempt();
    }

    if (!any200) {
      return KitchenFetchResult(
        const [],
        lastFailure ?? KitchenApiFailure('Marketplace discovery unavailable.'),
      );
    }

    return KitchenFetchResult(remoteList, null, false, syncRevision);
  }

  Future<Kitchen?> getKitchenById(String id) async {
    final target = id.trim();
    if (target.isEmpty) return null;

    for (final entry in _cachedKitchensByLocation.values) {
      for (final k in entry.kitchens) {
        if (k.id == target || k.slug == target) {
          return k;
        }
      }
    }

    if (_dio != null) {
      try {
        final res = await _dio.get(
          '/api/marketplace/restaurants/${Uri.encodeComponent(target)}',
          options: Options(receiveTimeout: const Duration(seconds: 12)),
        );
        if (res.statusCode == 200 && res.data is Map) {
          Map<String, dynamic> data = Map<String, dynamic>.from(res.data as Map);
          if (data['value'] is Map) {
            data = Map<String, dynamic>.from(data['value'] as Map);
          }
          final exp = data['experience'] ?? data['restaurant'] ?? data;
          if (exp is Map) {
            final parsed = <Kitchen>[];
            _parseAndAddRemoteRestaurant(Map<String, dynamic>.from(exp), parsed);
            if (parsed.isNotEmpty) return parsed.first;
          }
        }
      } catch (e) {
        debugPrint('[KitchenRepository] getKitchenById error for $target: $e');
      }
    }

    return null;
  }

  List<Kitchen> _dedupeKitchens(List<Kitchen> list) {
    final seenIds = <String>{};
    final seenSlugs = <String>{};
    final out = <Kitchen>[];
    for (final k in list) {
      if (seenIds.contains(k.id) || (k.slug.isNotEmpty && seenSlugs.contains(k.slug))) {
        continue;
      }
      seenIds.add(k.id);
      if (k.slug.isNotEmpty) seenSlugs.add(k.slug);
      out.add(k);
    }
    return out;
  }

  void _parseAndAddRemoteRestaurant(
      Map<String, dynamic> map, List<Kitchen> targetList) {
    final id = (map['restaurantId'] ?? map['id'] ?? '').toString().trim();
    final slug = (map['restaurantSlug'] ?? map['slug'] ?? id).toString().trim();
    final name = (map['displayName'] ?? map['name'] ?? '').toString().trim();
    if (id.isEmpty || name.isEmpty) return;

    if (targetList.any((k) => k.id == id || (slug.isNotEmpty && k.slug == slug))) {
      return;
    }

    bool isOpen = true;
    if (map['openStatus'] != null) {
      isOpen = map['openStatus'].toString().toLowerCase() == 'open';
    } else if (map['isOpen'] is bool) {
      isOpen = map['isOpen'] as bool;
    }

    String eta = '';
    if (map['etaMinutes'] is Map) {
      final minEta = map['etaMinutes']['min'];
      final maxEta = map['etaMinutes']['max'];
      if (minEta != null && maxEta != null) {
        eta = '$minEta-$maxEta min';
      }
    } else if (map['etaText'] is String) {
      eta = (map['etaText'] as String).trim();
    }

    String cover = (map['coverUrl'] ??
            map['coverImage'] ??
            map['imageUrl'] ??
            map['logoUrl'] ??
            '')
        .toString()
        .trim();
    if (cover.startsWith('data:') || (cover.isNotEmpty && !cover.startsWith('http'))) {
      cover = '';
    }

    final logoUrl = (map['logoUrl'] as String?)?.trim();
    final rating = (map['rating'] as num?)?.toDouble() ?? 0.0;
    final ratingCount = (map['ratingCount'] as num?)?.toInt() ?? 0;
    final dist = (map['distanceKm'] as num?)?.toDouble() ?? 0.0;
    final priceForTwo = (map['priceForTwo'] as num?)?.toInt() ?? 0;
    final deliveryFee = (map['deliveryFee'] as num?)?.toInt() ?? 0;
    final double? kitchenLat =
        (map['lat'] as num?)?.toDouble() ?? (map['latitude'] as num?)?.toDouble();
    final double? kitchenLng =
        (map['lng'] as num?)?.toDouble() ?? (map['longitude'] as num?)?.toDouble();
    final double? maxRadius = (map['maxDeliveryRadiusKm'] as num?)?.toDouble();

    final dietaryType = DietaryClassifier.parseKitchenDietary(map);
    final isPureVeg = dietaryType == KitchenDietaryType.pureVeg;
    final parsedCuisines = (map['cuisines'] as List<dynamic>?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];

    final kitchenFormat = map['kitchenFormat']?.toString().toLowerCase();
    final isHomeKitchen = kitchenFormat == null || kitchenFormat == 'home_kitchen';

    targetList.add(
      Kitchen(
        id: id,
        name: name,
        slug: slug,
        rating: rating,
        ratingCount: ratingCount,
        cuisines: parsedCuisines,
        etaText: eta,
        distanceKm: dist,
        priceForTwo: priceForTwo,
        deliveryFee: deliveryFee,
        isOpen: isOpen,
        isPureVeg: isPureVeg,
        dietaryType: dietaryType,
        isHomeKitchen: isHomeKitchen,
        chefName: (map['chefName'] as String?)?.trim(),
        offer: (map['offer'] as String?)?.trim(),
        imageUrl: cover,
        logoUrl: (logoUrl != null && logoUrl.isNotEmpty) ? logoUrl : null,
        badgeText: isPureVeg
            ? '100% Pure Veg Kitchen'
            : (isHomeKitchen ? 'Home Kitchen' : null),
        lat: kitchenLat,
        lng: kitchenLng,
        maxDeliveryRadiusKm: maxRadius,
      ),
    );
  }

  Future<DishFetchResult> getDishesForKitchen(
    String kitchenId, {
    bool forceRefresh = false,
  }) async {
    final targetId = kitchenId.trim();
    if (targetId.isEmpty) {
      return DishFetchResult(const [], KitchenApiFailure('Invalid kitchen ID.'));
    }

    if (!forceRefresh && _cachedDishes.containsKey(targetId)) {
      await syncWithServerRevision();
    }
    if (!forceRefresh && _cachedDishes.containsKey(targetId)) {
      final ts = _cachedDishesTimestamp[targetId];
      if (ts != null &&
          DateTime.now().difference(ts) < const Duration(seconds: 30)) {
        return DishFetchResult(
          _cachedDishes[targetId]!,
          null,
          false,
          _cachedMenuRevisions[targetId],
        );
      }
    }

    if (_dio == null) {
      return DishFetchResult(const [], KitchenApiFailure('No HTTP client.'));
    }

    KitchenApiFailure? lastFailure;
    final slug = await _resolveSlugFromKnownKitchens(targetId);

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await _dio.get(
          '/api/marketplace/restaurants/${Uri.encodeComponent(slug)}/menu',
          options: Options(receiveTimeout: EnvironmentConfig.receiveTimeout),
        );
        if (response.statusCode == 200 && response.data is Map) {
          final rawRoot = Map<String, dynamic>.from(response.data as Map);
          final meta = rawRoot['meta'];
          final revision = meta is Map && meta['tenantSyncRevision'] is String
              ? meta['tenantSyncRevision'] as String
              : null;

          Map<String, dynamic> data = rawRoot;
          if (data['value'] is Map) {
            data = Map<String, dynamic>.from(data['value'] as Map);
          }

          if (data['contextToken'] is String) {
            final token = data['contextToken'] as String;
            _contextTokens[targetId] = token;
            _contextTokens[slug] = token;
          }

          final List<DishItem> remoteDishes = [];
          final items = data['items'] as List<dynamic>?;
          if (items != null) {
            for (final item in items) {
              if (item is Map) {
                final parsed =
                    _parseMenuDish(Map<String, dynamic>.from(item), targetId);
                if (parsed != null) remoteDishes.add(parsed);
              }
            }
          } else if (data['categories'] is List) {
            for (final cat in data['categories'] as List) {
              if (cat is Map && cat['items'] is List) {
                final catName = (cat['name'] ?? '').toString().trim();
                for (final item in cat['items'] as List) {
                  if (item is Map) {
                    final parsed = _parseMenuDish(
                      Map<String, dynamic>.from(item),
                      targetId,
                      categoryOverride: catName,
                    );
                    if (parsed != null) remoteDishes.add(parsed);
                  }
                }
              }
            }
          }

          _cachedDishes[targetId] = remoteDishes;
          _cachedDishesTimestamp[targetId] = DateTime.now();
          if (revision != null) {
            _cachedMenuRevisions[targetId] = revision;
          }
          return DishFetchResult(remoteDishes, null, false, revision);
        }
      } catch (e) {
        lastFailure ??= KitchenApiFailure('Menu API: $e');
      }
    }

    if (_cachedDishes.containsKey(targetId)) {
      return DishFetchResult(
        _cachedDishes[targetId]!,
        lastFailure ?? KitchenApiFailure('Menu API unavailable.'),
        true,
        _cachedMenuRevisions[targetId],
      );
    }

    return DishFetchResult(
      const [],
      lastFailure ?? KitchenApiFailure('Menu API unavailable.'),
    );
  }

  DishItem? _parseMenuDish(
    Map<String, dynamic> map,
    String kitchenId, {
    String? categoryOverride,
  }) {
    final itemId =
        (map['foodId'] ?? map['itemId'] ?? map['id'] ?? '').toString().trim();
    final name = (map['name'] ?? '').toString().trim();
    final rawPrice = map['price'];
    if (itemId.isEmpty || name.isEmpty || rawPrice is! num) return null;

    final desc = (map['description'] ?? '').toString().trim();
    final price = rawPrice.toInt();
    final dishDietary = DietaryClassifier.parseDishDietary(map);
    final isVeg = dishDietary == DishDietaryType.veg;
    final category =
        (categoryOverride?.isNotEmpty == true ? categoryOverride : map['category'])
                ?.toString()
                .trim() ??
            'Menu';
    final isAvailable = map['availability'] is bool
        ? map['availability'] as bool
        : (map['isAvailable'] as bool? ?? true);

    String img = '';
    if (map['media'] is Map &&
        map['media']['hero'] is Map &&
        map['media']['hero']['url'] is String) {
      img = (map['media']['hero']['url'] as String).trim();
    } else {
      img = (map['image'] ?? map['imageUrl'] ?? '').toString().trim();
    }
    if (!img.startsWith('http')) {
      img = '';
    }

    return DishItem(
      id: itemId,
      kitchenId: kitchenId,
      name: name,
      description: desc,
      price: price,
      isVeg: isVeg,
      dietaryType: dishDietary,
      imageUrl: img,
      isBestseller: map['isBestseller'] as bool? ?? false,
      category: category,
      isAvailable: isAvailable,
    );
  }

  Future<String> _resolveSlugFromKnownKitchens(String kitchenId) async {
    for (final entry in _cachedKitchensByLocation.values) {
      for (final k in entry.kitchens) {
        if ((k.id == kitchenId || k.slug == kitchenId) && k.slug.isNotEmpty) {
          return k.slug;
        }
      }
    }
    return kitchenId;
  }

  Stream<Kitchen?> watchKitchen(String kitchenId) {
    if (_firestore != null) {
      return _firestore
          .collection('restaurants')
          .doc(kitchenId)
          .snapshots()
          .map((snapshot) {
        if (snapshot.exists && snapshot.data() != null) {
          return Kitchen.fromFirestore(snapshot.data()!, snapshot.id);
        }
        return null;
      }).handleError((e) {
        debugPrint('[KitchenRepository] watchKitchen stream error: $e');
        return null;
      });
    }
    return Stream.value(null);
  }

  Stream<List<DishItem>> watchDishesForKitchen(String kitchenId) {
    if (_firestore != null) {
      return _firestore
          .collection('restaurants')
          .doc(kitchenId)
          .collection('dishes')
          .snapshots()
          .map((snapshot) {
        if (snapshot.docs.isNotEmpty) {
          return snapshot.docs
              .map((doc) =>
                  DishItem.fromFirestore(doc.data(), doc.id, kitchenId))
              .toList();
        }
        return <DishItem>[];
      }).handleError((e) {
        debugPrint(
            '[KitchenRepository] watchDishesForKitchen stream error: $e');
        return <DishItem>[];
      });
    }
    return Stream.value(<DishItem>[]);
  }

  Future<DishItem?> getDishById(String dishId, {String? kitchenId}) async {
    final targetDish = dishId.trim();
    if (targetDish.isEmpty) return null;

    if (kitchenId != null && kitchenId.trim().isNotEmpty) {
      final res = await getDishesForKitchen(kitchenId.trim());
      for (final d in res.dishes) {
        if (d.id == targetDish) return d;
      }
      return null;
    }

    for (final list in _cachedDishes.values) {
      for (final d in list) {
        if (d.id == targetDish) return d;
      }
    }
    return null;
  }

  List<Kitchen> _filterKitchens(
      List<Kitchen> list, bool? vegOnly, String? query) {
    return list.where((k) {
      if (vegOnly == true && !k.isStrictlyPureVeg) return false;
      if (query != null && query.isNotEmpty) {
        final q = query.toLowerCase();
        final matchesName = k.name.toLowerCase().contains(q);
        final matchesCuisine =
            k.cuisines.any((c) => c.toLowerCase().contains(q));
        if (!matchesName && !matchesCuisine) return false;
      }
      return true;
    }).toList();
  }
}

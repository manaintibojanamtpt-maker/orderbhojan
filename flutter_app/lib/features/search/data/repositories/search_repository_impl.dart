import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../domain/models/search_result.dart';
import '../../domain/repositories/search_repository.dart';
import '../../../kitchen/domain/entities/dietary_classification.dart';

class SearchRepositoryImpl implements SearchRepository {
  final Dio? _dio;

  SearchRepositoryImpl({
    Dio? dio,
  }) : _dio = dio;

  @override
  Future<GlobalSearchResponse> search({
    required String query,
    double? latitude,
    double? longitude,
    bool? vegOnly,
    SearchProvider? providerFilter,
  }) async {
    final stopwatch = Stopwatch()..start();
    final cleanQuery = query.trim();

    if (cleanQuery.isEmpty) {
      return GlobalSearchResponse(
        query: cleanQuery,
        directResults: const [],
        totalResults: 0,
        tookMs: 0,
      );
    }

    final lat = latitude ?? 17.4401;
    final lng = longitude ?? 78.3489;

    List<SearchResultItem> directItems = [];
    bool isDirectFailed = false;
    String? directError;

    Future<void> runDirectSearch() async {
      if (_dio != null) {
        try {
          final res = await _dio.get(
            '/api/marketplace/search',
            queryParameters: {
              'q': cleanQuery,
              'lat': lat,
              'lng': lng,
              if (vegOnly == true) 'vegOnly': 'true',
            },
          );

          if (res.statusCode == 200 && res.data is Map) {
            final val = res.data['value'] ?? res.data;
            if (val is Map && val['sections'] is List) {
              final sections = val['sections'] as List;
              for (final sec in sections) {
                if (sec is Map && sec['items'] is List) {
                  final secId = sec['id'] as String? ?? '';
                  final items = sec['items'] as List;

                  for (final item in items) {
                    if (item is Map) {
                      final id = item['id']?.toString() ?? '';
                      final label = item['label']?.toString() ?? '';
                      final subtitle = item['subtitle']?.toString() ?? '';
                      final imageUrl = item['imageUrl']?.toString();
                      final slug = item['slug']?.toString() ?? id;
                      final meta = item['meta'] is Map
                          ? Map<String, dynamic>.from(item['meta'] as Map)
                          : <String, dynamic>{};

                      if (secId == 'restaurants' || item['type'] == 'restaurant') {
                        final restData = item['restaurant'] is Map
                            ? Map<String, dynamic>.from(item['restaurant'] as Map)
                            : <String, dynamic>{};
                        final rating = (restData['rating'] as num?)?.toDouble() ?? 4.5;
                        final cuisines = restData['cuisines'] is List
                            ? List<String>.from(restData['cuisines'] as List)
                            : <String>[];
                        final isPureVeg =
                            DietaryClassifier.parseKitchenDietary(restData) ==
                                KitchenDietaryType.pureVeg;

                        if (vegOnly == true && !isPureVeg) continue;

                        directItems.add(SearchResultItem(
                          id: id,
                          type: SearchItemType.restaurant,
                          name: label,
                          subtitle: subtitle.isNotEmpty ? subtitle : 'BhojanOS Direct Kitchen',
                          imageUrl: imageUrl,
                          rating: rating,
                          ratingCount: '500+ ratings',
                          costOrPrice: '₹300 for two',
                          deliveryTime: '25-30 mins',
                          provider: SearchProvider.direct,
                          isSimulated: false,
                          isVeg: isPureVeg,
                          slug: slug,
                          destinationRoute: '/restaurant/$slug',
                          cuisineTags: cuisines,
                        ));
                      } else if (secId == 'foods' || item['type'] == 'food') {
                        final price = (meta['price'] as num?)?.toInt() ?? 250;
                        final isItemVeg =
                            DietaryClassifier.parseDishDietary(meta) ==
                                DishDietaryType.veg;
                        final restName = meta['restaurantName']?.toString() ?? subtitle;

                        if (vegOnly == true && !isItemVeg) continue;

                        directItems.add(SearchResultItem(
                          id: id,
                          type: SearchItemType.dish,
                          name: label,
                          subtitle: restName.isNotEmpty ? restName : 'BhojanOS Direct Dish',
                          imageUrl: imageUrl,
                          rating: 4.6,
                          costOrPrice: '₹$price',
                          deliveryTime: '20-25 mins',
                          provider: SearchProvider.direct,
                          isSimulated: false,
                          isVeg: isItemVeg,
                          slug: slug,
                          destinationRoute: '/dish/$id',
                          parentRestaurantName: restName,
                        ));
                      }
                    }
                  }
                }
              }
            }
          }
        } catch (e) {
          debugPrint('[SearchRepo] Direct search error: $e');
          isDirectFailed = true;
          directError = 'BhojanOS Direct search temporarily unavailable';
        }
      } else {
        isDirectFailed = true;
        directError = 'Network client unavailable';
      }
    }

    await runDirectSearch();

    stopwatch.stop();

    return GlobalSearchResponse(
      query: cleanQuery,
      directResults: directItems,
      isDirectFailed: isDirectFailed,
      directErrorMessage: directError,
      totalResults: directItems.length,
      tookMs: stopwatch.elapsedMilliseconds,
    );
  }
}

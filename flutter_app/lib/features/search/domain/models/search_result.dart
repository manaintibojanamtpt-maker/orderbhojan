import 'package:equatable/equatable.dart';

enum SearchProvider { direct }

enum SearchItemType { restaurant, dish }

class SearchResultItem extends Equatable {
  final String id;
  final SearchItemType type;
  final String name;
  final String subtitle;
  final String? imageUrl;
  final double? rating;
  final String? ratingCount;
  final String costOrPrice;
  final String deliveryTime;
  final SearchProvider provider;
  final bool isSimulated;
  final bool isVeg;
  final String slug;
  final String destinationRoute;
  final List<String> cuisineTags;
  final String? parentRestaurantName;

  const SearchResultItem({
    required this.id,
    required this.type,
    required this.name,
    required this.subtitle,
    this.imageUrl,
    this.rating,
    this.ratingCount,
    required this.costOrPrice,
    required this.deliveryTime,
    required this.provider,
    this.isSimulated = false,
    this.isVeg = false,
    required this.slug,
    required this.destinationRoute,
    this.cuisineTags = const [],
    this.parentRestaurantName,
  });

  String get providerBadgeText {
    switch (provider) {
      case SearchProvider.direct:
        return '[BHOJANOS DIRECT]';
    }
  }

  @override
  List<Object?> get props => [
        id,
        type,
        name,
        subtitle,
        imageUrl,
        rating,
        ratingCount,
        costOrPrice,
        deliveryTime,
        provider,
        isSimulated,
        isVeg,
        slug,
        destinationRoute,
        cuisineTags,
        parentRestaurantName,
      ];
}

class GlobalSearchResponse extends Equatable {
  final String query;
  final List<SearchResultItem> directResults;
  final bool isDirectFailed;
  final String? directErrorMessage;
  final int totalResults;
  final int tookMs;

  const GlobalSearchResponse({
    required this.query,
    this.directResults = const [],
    this.isDirectFailed = false,
    this.directErrorMessage,
    required this.totalResults,
    this.tookMs = 0,
  });

  List<SearchResultItem> get allResults => directResults;

  bool get hasPartialFailure => isDirectFailed;
  bool get hasCompleteFailure => isDirectFailed;

  @override
  List<Object?> get props => [
        query,
        directResults,
        isDirectFailed,
        directErrorMessage,
        totalResults,
        tookMs,
      ];
}

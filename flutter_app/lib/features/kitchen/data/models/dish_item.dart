import 'package:equatable/equatable.dart';
import '../../domain/entities/dietary_classification.dart';

class CustomizationOption extends Equatable {
  final String id;
  final String name;
  final String? subtitle;
  final int extraPrice;

  const CustomizationOption({
    required this.id,
    required this.name,
    this.subtitle,
    this.extraPrice = 0,
  });

  factory CustomizationOption.fromMap(Map<String, dynamic> map) {
    return CustomizationOption(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      subtitle: map['subtitle'] as String?,
      extraPrice: (map['extraPrice'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'subtitle': subtitle,
        'extraPrice': extraPrice,
      };

  @override
  List<Object?> get props => [id, name, subtitle, extraPrice];
}

class DishItem extends Equatable {
  final String id;
  final String kitchenId;
  final String name;
  final String description;
  final int price;
  final int? originalPrice;
  final bool isVeg;
  final DishDietaryType dietaryType;
  final String imageUrl;
  final bool isBestseller;
  final bool isAvailable;
  final int inStock;
  final int prepTimeMinutes;
  final String category;
  final List<CustomizationOption> portionOptions;
  final List<CustomizationOption> riceOptions;
  final List<CustomizationOption> addOnOptions;
  final double? averageRating;
  final int verifiedRatingCount;
  final bool highlyReordered;

  static const int minVerifiedRatingsForPublic = 5;

  const DishItem({
    required this.id,
    required this.kitchenId,
    required this.name,
    required this.description,
    required this.price,
    this.originalPrice,
    required this.isVeg,
    DishDietaryType? dietaryType,
    required this.imageUrl,
    this.isBestseller = false,
    this.isAvailable = true,
    this.inStock = 999,
    this.prepTimeMinutes = 20,
    required this.category,
    this.portionOptions = const [],
    this.riceOptions = const [],
    this.addOnOptions = const [],
    this.averageRating,
    this.verifiedRatingCount = 0,
    this.highlyReordered = false,
  }) : dietaryType = dietaryType ??
            (isVeg ? DishDietaryType.veg : DishDietaryType.nonVeg);

  /// Fails closed: returns true ONLY when the dish is authoritatively
  /// classified as [DishDietaryType.veg]. Unknown and non-veg return false.
  bool get isStrictlyVeg => dietaryType == DishDietaryType.veg && isVeg;

  /// Public star rating is shown ONLY once >= 5 distinct verified customers
  /// have rated the dish.
  bool get hasPublicRating =>
      verifiedRatingCount >= minVerifiedRatingsForPublic &&
      averageRating != null &&
      averageRating! > 0;

  /// Highly Reordered badge is shown ONLY when backed by >= 5 distinct
  /// verified ratings AND server-verified repeat purchase evidence.
  bool get showHighlyReorderedBadge =>
      highlyReordered && verifiedRatingCount >= minVerifiedRatingsForPublic;

  static (double?, int, bool) _parseRatingFields(Map<String, dynamic> map) {
    final summary = map['ratingSummary'] is Map<String, dynamic>
        ? map['ratingSummary'] as Map<String, dynamic>
        : null;
    final count = (map['verifiedRatingCount'] as num?)?.toInt() ??
        (map['distinctRaterCount'] as num?)?.toInt() ??
        (summary?['verifiedRatingCount'] as num?)?.toInt() ??
        (summary?['distinctRaterCount'] as num?)?.toInt() ??
        0;
    final avg = (map['averageRating'] as num?)?.toDouble() ??
        (summary?['averageRating'] as num?)?.toDouble();
    final highlyReordered = (map['highlyReordered'] as bool?) ??
        (summary?['highlyReordered'] as bool?) ??
        false;
    if (count < minVerifiedRatingsForPublic) {
      return (null, count, false);
    }
    return (avg, count, highlyReordered);
  }

  factory DishItem.fromFirestore(
      Map<String, dynamic> data, String id, String kitchenId) {
    List<CustomizationOption> parseOptions(dynamic rawList) {
      if (rawList is List) {
        return rawList
            .whereType<Map<String, dynamic>>()
            .map(CustomizationOption.fromMap)
            .toList();
      }
      return const [];
    }

    final dietaryType = DietaryClassifier.parseDishDietary(data);

    return DishItem(
      id: id,
      kitchenId: kitchenId,
      name: data['name'] as String? ?? 'Special Dish',
      description: data['description'] as String? ?? '',
      price: (data['price'] as num?)?.toInt() ?? 199,
      originalPrice: (data['originalPrice'] as num?)?.toInt(),
      isVeg: dietaryType == DishDietaryType.veg,
      dietaryType: dietaryType,
      imageUrl: data['imageUrl'] as String? ??
          'https://images.unsplash.com/photo-1589301760014-d929f3979dbc?w=800&auto=format&fit=crop&q=80',
      isBestseller: data['isBestseller'] as bool? ?? false,
      isAvailable:
          data['isAvailable'] as bool? ?? data['available'] as bool? ?? true,
      inStock: (data['inStock'] as num?)?.toInt() ??
          (data['stock'] as num?)?.toInt() ??
          999,
      prepTimeMinutes: (data['prepTimeMinutes'] as num?)?.toInt() ?? 20,
      category: data['category'] as String? ?? 'Main Course',
      portionOptions: parseOptions(data['portionOptions']),
      riceOptions: parseOptions(data['riceOptions']),
      addOnOptions: parseOptions(data['addOnOptions']),
      averageRating: _parseRatingFields(data).$1,
      verifiedRatingCount: _parseRatingFields(data).$2,
      highlyReordered: _parseRatingFields(data).$3,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kitchenId': kitchenId,
        'name': name,
        'description': description,
        'price': price,
        'originalPrice': originalPrice,
        'isVeg': isVeg,
        'dietaryType': dietaryType.name,
        'imageUrl': imageUrl,
        'isBestseller': isBestseller,
        'isAvailable': isAvailable,
        'inStock': inStock,
        'prepTimeMinutes': prepTimeMinutes,
        'category': category,
        'portionOptions': portionOptions.map((o) => o.toMap()).toList(),
        'riceOptions': riceOptions.map((o) => o.toMap()).toList(),
        'addOnOptions': addOnOptions.map((o) => o.toMap()).toList(),
        'averageRating': averageRating,
        'verifiedRatingCount': verifiedRatingCount,
        'highlyReordered': highlyReordered,
      };

  factory DishItem.fromJson(Map<String, dynamic> json) {
    List<CustomizationOption> parseOptions(dynamic rawList) {
      if (rawList is List) {
        return rawList
            .whereType<Map<String, dynamic>>()
            .map(CustomizationOption.fromMap)
            .toList();
      }
      return const [];
    }

    final dietaryType = DietaryClassifier.parseDishDietary(json);

    return DishItem(
      id: json['id'] as String? ?? '',
      kitchenId: json['kitchenId'] as String? ?? '',
      name: json['name'] as String? ?? 'Special Dish',
      description: json['description'] as String? ?? '',
      price: (json['price'] as num?)?.toInt() ?? 199,
      originalPrice: (json['originalPrice'] as num?)?.toInt(),
      isVeg: dietaryType == DishDietaryType.veg,
      dietaryType: dietaryType,
      imageUrl: json['imageUrl'] as String? ?? '',
      isBestseller: json['isBestseller'] as bool? ?? false,
      isAvailable: json['isAvailable'] as bool? ?? true,
      inStock: (json['inStock'] as num?)?.toInt() ?? 999,
      prepTimeMinutes: (json['prepTimeMinutes'] as num?)?.toInt() ?? 20,
      category: json['category'] as String? ?? 'Main Course',
      portionOptions: parseOptions(json['portionOptions']),
      riceOptions: parseOptions(json['riceOptions']),
      addOnOptions: parseOptions(json['addOnOptions']),
      averageRating: _parseRatingFields(json).$1,
      verifiedRatingCount: _parseRatingFields(json).$2,
      highlyReordered: _parseRatingFields(json).$3,
    );
  }

  @override
  List<Object?> get props => [
        id,
        kitchenId,
        name,
        description,
        price,
        originalPrice,
        isVeg,
        imageUrl,
        isBestseller,
        isAvailable,
        inStock,
        prepTimeMinutes,
        category,
        portionOptions,
        riceOptions,
        addOnOptions,
        averageRating,
        verifiedRatingCount,
        highlyReordered,
      ];
}

import 'package:equatable/equatable.dart';
import 'dietary_classification.dart';

class Kitchen extends Equatable {
  final String id;
  final String name;
  final String slug;
  final String description;
  final double rating;
  final int ratingCount;
  final List<String> cuisines;
  final String etaText;
  final double distanceKm;
  final int priceForTwo;
  final int deliveryFee;
  final int minOrder;
  final bool isOpen;
  final bool isPureVeg;
  final KitchenDietaryType dietaryType;
  final bool isHomeKitchen;
  final String? chefName;
  final String? offer;
  final String imageUrl;
  final String? logoUrl;
  final List<String> gallery;
  final String todayHours;
  final bool fssaiCertified;
  final String? badgeText;
  final String? address;
  final double? lat;
  final double? lng;
  final int? gstPercent;
  final int? packagingFee;
  final int? baseDeliveryFee;
  final double? freeDeliveryRadiusKm;
  final double? baseDeliveryRadiusKm;
  final double? maxDeliveryRadiusKm;
  final int? additionalFeePerKm;
  final String? upiVpa;
  final String? upiPayeeName;
  final String? phone;

  const Kitchen({
    required this.id,
    required this.name,
    required this.slug,
    this.description =
        'Authentic homestyle Indian kitchen preparing meals with traditional hospitality and fresh ingredients.',
    required this.rating,
    required this.ratingCount,
    required this.cuisines,
    required this.etaText,
    required this.distanceKm,
    required this.priceForTwo,
    this.deliveryFee = 20,
    this.minOrder = 99,
    this.isOpen = true,
    this.isPureVeg = false,
    KitchenDietaryType? dietaryType,
    this.isHomeKitchen = true,
    this.chefName,
    this.offer,
    required this.imageUrl,
    this.logoUrl,
    this.gallery = const [],
    this.todayHours = '11:00 AM – 11:00 PM',
    this.fssaiCertified = true,
    this.badgeText,
    this.address,
    this.lat,
    this.lng,
    this.gstPercent,
    this.packagingFee,
    this.baseDeliveryFee,
    this.freeDeliveryRadiusKm,
    this.baseDeliveryRadiusKm,
    this.maxDeliveryRadiusKm,
    this.additionalFeePerKm,
    this.upiVpa,
    this.upiPayeeName,
    this.phone,
  }) : dietaryType = dietaryType ??
            (isPureVeg ? KitchenDietaryType.pureVeg : KitchenDietaryType.unknown);

  /// Fails closed: returns true ONLY when the kitchen is authoritatively
  /// classified as [KitchenDietaryType.pureVeg]. Mixed, non-veg, and unknown
  /// kitchens return false.
  bool get isStrictlyPureVeg => dietaryType == KitchenDietaryType.pureVeg;

  factory Kitchen.fromFirestore(Map<String, dynamic> data, String id) {
    final String todayHours =
        data['todayHours'] as String? ?? '11:00 AM – 11:00 PM';

    // Authoritative openStatus check:
    // If explicit openStatus is provided, 'open' is required.
    // If openStatus is 'closed' or isOpen == false, the kitchen is closed.
    bool isOpen = true;
    if (data['openStatus'] != null) {
      isOpen = (data['openStatus'] as String).toLowerCase() == 'open';
    } else if (data['isOpen'] != null) {
      isOpen = data['isOpen'] == true;
    }

    // Verify against current IST time if todayHours is provided
    if (isOpen && todayHours.isNotEmpty && !todayHours.toLowerCase().contains('closed')) {
      isOpen = _isWithinOperatingHours(todayHours);
    }

    List<String> parseGallery(dynamic raw) {
      if (raw is List) {
        return raw
            .map((e) {
              if (e is Map) return e['url']?.toString() ?? '';
              return e.toString();
            })
            .where((url) => url.isNotEmpty)
            .toList();
      }
      return const [];
    }

    final dietaryType = DietaryClassifier.parseKitchenDietary(data);

    return Kitchen(
      id: id,
      name: data['displayName'] as String? ??
          data['name'] as String? ??
          'Home Kitchen',
      slug: data['restaurantSlug'] as String? ?? data['slug'] as String? ?? id,
      description: data['description'] as String? ??
          'Authentic homestyle Indian kitchen preparing meals with traditional hospitality and fresh ingredients.',
      rating: (data['rating'] as num?)?.toDouble() ?? 4.8,
      ratingCount: (data['ratingCount'] as num?)?.toInt() ?? 120,
      cuisines: (data['cuisines'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['Homestyle'],
      etaText: data['etaMinutes'] is Map
          ? '${(data['etaMinutes'] as Map)['min'] ?? 25}-${(data['etaMinutes'] as Map)['max'] ?? 35} min'
          : data['etaText'] as String? ?? '25-35 min',
      distanceKm: (data['distanceKm'] as num?)?.toDouble() ??
          (data['distance'] as num?)?.toDouble() ??
          1.8,
      priceForTwo: (data['priceForTwo'] as num?)?.toInt() ?? 350,
      deliveryFee: (data['deliveryFee'] as num?)?.toInt() ?? 20,
      minOrder: (data['minOrder'] as num?)?.toInt() ?? 99,
      isOpen: isOpen,
      isPureVeg: dietaryType == KitchenDietaryType.pureVeg,
      dietaryType: dietaryType,
      isHomeKitchen: data['kitchenFormat'] == 'home_kitchen' ||
          (data['kitchenFormat'] as String? ?? '').contains('home'),
      chefName: data['chefName'] as String?,
      offer: data['offer'] as String?,
      imageUrl: data['coverUrl'] as String? ??
          data['coverImage'] as String? ??
          data['imageUrl'] as String? ??
          'https://images.unsplash.com/photo-1585937421612-70a008356fbe?w=1200&auto=format&fit=crop&q=85',
      logoUrl: data['logoUrl'] as String? ?? data['logo'] as String?,
      gallery: parseGallery(data['gallery']),
      todayHours: data['todayHours'] as String? ?? '11:00 AM – 11:00 PM',
      badgeText: data['badgeText'] as String?,
      address: data['address'] as String? ?? data['kitchenAddress'] as String?,
      lat: (data['lat'] as num?)?.toDouble() ??
          (data['latitude'] as num?)?.toDouble(),
      lng: (data['lng'] as num?)?.toDouble() ??
          (data['longitude'] as num?)?.toDouble(),
      gstPercent: (data['gstPercent'] as num?)?.toInt() ??
          (data['gst'] as num?)?.toInt(),
      packagingFee: (data['packagingFee'] as num?)?.toInt(),
      baseDeliveryFee: (data['baseDeliveryFee'] as num?)?.toInt(),
      freeDeliveryRadiusKm: (data['freeDeliveryRadiusKm'] as num?)?.toDouble(),
      baseDeliveryRadiusKm: (data['baseDeliveryRadiusKm'] as num?)?.toDouble(),
      maxDeliveryRadiusKm: (data['maxDeliveryRadiusKm'] as num?)?.toDouble(),
      additionalFeePerKm: (data['additionalFeePerKm'] as num?)?.toInt(),
      upiVpa: data['upiVpa'] as String? ?? data['paymentVpa'] as String?,
      upiPayeeName: data['upiPayeeName'] as String? ??
          data['payeeName'] as String?,
    );
  }

  bool get hasLocation => lat != null && lng != null;
  String? get canonicalAddress => address;
  String? get canonicalVpa => upiVpa;
  String? get canonicalPayeeName => upiPayeeName ?? name;
  bool isServiceableAtDistance(double distanceKm) {
    final r = maxDeliveryRadiusKm ?? 15.0;
    return distanceKm <= r;
  }

  static bool _isWithinOperatingHours(String hoursStr) {
    try {
      final normalized = hoursStr.replaceAll('–', '-').trim();
      final parts = normalized.split('-');
      if (parts.length != 2) return true;

      int? parseTimeToMinutes(String t) {
        final clean = t.trim().toUpperCase();
        final isPm = clean.endsWith('PM');
        final isAm = clean.endsWith('AM');
        final timeOnly = clean.replaceAll('AM', '').replaceAll('PM', '').trim();
        final tParts = timeOnly.split(':');
        if (tParts.isEmpty) return null;
        int hour = int.parse(tParts[0].trim());
        int minute = tParts.length > 1 ? int.parse(tParts[1].trim()) : 0;
        if (isPm && hour < 12) hour += 12;
        if (isAm && hour == 12) hour = 0;
        return hour * 60 + minute;
      }

      final startMin = parseTimeToMinutes(parts[0]);
      final endMin = parseTimeToMinutes(parts[1]);
      if (startMin == null || endMin == null) return true;

      // Current IST time (UTC + 5:30)
      final nowIst =
          DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
      final currentMin = nowIst.hour * 60 + nowIst.minute;

      if (endMin >= startMin) {
        return currentMin >= startMin && currentMin <= endMin;
      } else {
        // Crosses midnight (e.g. 9:00 AM to 12:00 AM or 1:00 AM)
        return currentMin >= startMin || currentMin <= endMin;
      }
    } catch (_) {
      return true;
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'slug': slug,
        'description': description,
        'rating': rating,
        'ratingCount': ratingCount,
        'cuisines': cuisines,
        'etaText': etaText,
        'distanceKm': distanceKm,
        'priceForTwo': priceForTwo,
        'deliveryFee': deliveryFee,
        'minOrder': minOrder,
        'isOpen': isOpen,
        'isPureVeg': isPureVeg,
        'dietaryType': dietaryType.name,
        'isHomeKitchen': isHomeKitchen,
        'chefName': chefName,
        'offer': offer,
        'imageUrl': imageUrl,
        'logoUrl': logoUrl,
        'gallery': gallery,
        'todayHours': todayHours,
        'fssaiCertified': fssaiCertified,
        'badgeText': badgeText,
        'address': address,
        'lat': lat,
        'lng': lng,
        'gstPercent': gstPercent,
        'packagingFee': packagingFee,
        'baseDeliveryFee': baseDeliveryFee,
        'freeDeliveryRadiusKm': freeDeliveryRadiusKm,
        'baseDeliveryRadiusKm': baseDeliveryRadiusKm,
        'maxDeliveryRadiusKm': maxDeliveryRadiusKm,
        'additionalFeePerKm': additionalFeePerKm,
        'upiVpa': upiVpa,
        'upiPayeeName': upiPayeeName,
        'phone': phone,
      };

  factory Kitchen.fromJson(Map<String, dynamic> json) => Kitchen(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        slug: json['slug'] as String? ?? '',
        description: json['description'] as String? ?? '',
        rating: (json['rating'] as num?)?.toDouble() ?? 4.5,
        ratingCount: (json['ratingCount'] as num?)?.toInt() ?? 10,
        cuisines: (json['cuisines'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        etaText: json['etaText'] as String? ?? '25-35 mins',
        distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 2.0,
        priceForTwo: (json['priceForTwo'] as num?)?.toInt() ?? 200,
        deliveryFee: (json['deliveryFee'] as num?)?.toInt() ?? 20,
        minOrder: (json['minOrder'] as num?)?.toInt() ?? 99,
        isOpen: json['isOpen'] as bool? ?? true,
        isPureVeg: DietaryClassifier.parseKitchenDietary(json) ==
            KitchenDietaryType.pureVeg,
        dietaryType: DietaryClassifier.parseKitchenDietary(json),
        isHomeKitchen: json['isHomeKitchen'] as bool? ?? true,
        chefName: json['chefName'] as String?,
        offer: json['offer'] as String?,
        imageUrl: json['imageUrl'] as String? ?? '',
        logoUrl: json['logoUrl'] as String?,
        gallery: (json['gallery'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        todayHours: json['todayHours'] as String? ?? '11:00 AM – 11:00 PM',
        fssaiCertified: json['fssaiCertified'] as bool? ?? true,
        badgeText: json['badgeText'] as String?,
        address: json['address'] as String?,
        lat: (json['lat'] as num?)?.toDouble(),
        lng: (json['lng'] as num?)?.toDouble(),
        gstPercent: (json['gstPercent'] as num?)?.toInt(),
        packagingFee: (json['packagingFee'] as num?)?.toInt(),
        baseDeliveryFee: (json['baseDeliveryFee'] as num?)?.toInt(),
        freeDeliveryRadiusKm: (json['freeDeliveryRadiusKm'] as num?)?.toDouble(),
        baseDeliveryRadiusKm: (json['baseDeliveryRadiusKm'] as num?)?.toDouble(),
        maxDeliveryRadiusKm: (json['maxDeliveryRadiusKm'] as num?)?.toDouble(),
        additionalFeePerKm: (json['additionalFeePerKm'] as num?)?.toInt(),
        upiVpa: json['upiVpa'] as String?,
        upiPayeeName: json['upiPayeeName'] as String?,
        phone: json['phone'] as String? ??
            json['contactPhone'] as String? ??
            json['phoneNumber'] as String?,
      );

  @override
  List<Object?> get props => [
        id,
        name,
        slug,
        description,
        rating,
        ratingCount,
        cuisines,
        etaText,
        distanceKm,
        priceForTwo,
        deliveryFee,
        minOrder,
        isOpen,
        isPureVeg,
        isHomeKitchen,
        chefName,
        offer,
        imageUrl,
        logoUrl,
        gallery,
        todayHours,
      ];
}

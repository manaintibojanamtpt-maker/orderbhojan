import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class HomeHeroSlide {
  final String id;
  final String headline;
  final String subline;
  final String? offerBadge;
  final String? imageUrl;
  final String? cta;
  final String? ctaPath;
  final String? restaurantSlug;

  const HomeHeroSlide({
    required this.id,
    required this.headline,
    required this.subline,
    this.offerBadge,
    this.imageUrl,
    this.cta,
    this.ctaPath,
    this.restaurantSlug,
  });

  factory HomeHeroSlide.fromJson(Map<String, dynamic> json) {
    String? img = json['imageUrl'] as String?;
    if (img == null || img.isEmpty) {
      final assetId = json['assetId'] as String?;
      if (assetId != null) {
        if (assetId.contains('biryani')) {
          img = 'https://images.unsplash.com/photo-1563379091339-03b21ab4a4f8?w=800&auto=format&fit=crop&q=80';
        } else if (assetId.contains('thali')) {
          img = 'https://images.unsplash.com/photo-1610057099443-fde8c4d50f91?w=800&auto=format&fit=crop&q=80';
        } else {
          img = 'https://images.unsplash.com/photo-1668236543090-82eba5ee5976?w=800&auto=format&fit=crop&q=80';
        }
      }
    }

    return HomeHeroSlide(
      id: json['id'] as String? ?? 'slide',
      headline: json['headline'] as String? ?? 'Homestyle Feast',
      subline: json['subline'] as String? ?? 'Slow-simmered, small-batch recipes',
      offerBadge: json['offerBadge'] as String?,
      imageUrl: img,
      cta: json['cta'] as String?,
      ctaPath: json['ctaPath'] as String?,
      restaurantSlug: json['restaurantSlug'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'headline': headline,
        'subline': subline,
        'offerBadge': offerBadge,
        'imageUrl': imageUrl,
        'cta': cta,
        'ctaPath': ctaPath,
        'restaurantSlug': restaurantSlug,
      };
}

class HomeHeroConfig {
  final String eyebrow;
  final String headline;
  final int rotationIntervalMs;
  final List<HomeHeroSlide> slides;

  const HomeHeroConfig({
    required this.eyebrow,
    required this.headline,
    this.rotationIntervalMs = 8000,
    required this.slides,
  });

  static const defaultFallback = HomeHeroConfig(
    eyebrow: 'Home kitchens · delivered hot',
    headline: 'What are you craving tonight?',
    rotationIntervalMs: 8000,
    slides: [
      HomeHeroSlide(
        id: 'biryani',
        headline: 'Dum-Sealed Biryani',
        subline: 'Hot, fragrant Hyderabadi dum biryani prepared fresh',
        offerBadge: 'POPULAR',
        imageUrl:
            'https://images.unsplash.com/photo-1563379091339-03b21ab4a4f8?w=800&auto=format&fit=crop&q=80',
        cta: 'Order Now',
        ctaPath: '/search?q=biryani',
      ),
      HomeHeroSlide(
        id: 'thali',
        headline: 'Authentic Royal Thali',
        subline: 'Complete 7-course homestyle meal with fresh ghee rotis',
        offerBadge: 'HOMESTYLE',
        imageUrl:
            'https://images.unsplash.com/photo-1610057099443-fde8c4d50f91?w=800&auto=format&fit=crop&q=80',
        cta: 'Explore Thalis',
        ctaPath: '/search?q=thali',
      ),
    ],
  );
}

class HomeHeroService {
  final Dio? _dio;
  HomeHeroConfig? _cachedConfig;

  HomeHeroService({Dio? dio}) : _dio = dio;

  HomeHeroConfig get currentConfig => _cachedConfig ?? HomeHeroConfig.defaultFallback;

  Future<HomeHeroConfig> fetchHeroConfig() async {
    if (_dio == null) return HomeHeroConfig.defaultFallback;

    try {
      final response = await _dio.get(
        '/api/marketplace/platform/home-hero',
        options: Options(receiveTimeout: const Duration(seconds: 4)),
      );

      if (response.statusCode == 200 && response.data is Map) {
        final data = response.data['data'] ?? response.data['value'] ?? response.data;
        if (data is Map && data['slides'] is List) {
          final List<HomeHeroSlide> slides = [];
          for (final s in data['slides']) {
            if (s is Map) {
              slides.add(HomeHeroSlide.fromJson(Map<String, dynamic>.from(s)));
            }
          }

          if (slides.isNotEmpty) {
            _cachedConfig = HomeHeroConfig(
              eyebrow: data['eyebrow'] as String? ?? 'Home kitchens · delivered hot',
              headline: data['headline'] as String? ?? 'What are you craving tonight?',
              rotationIntervalMs: (data['rotationIntervalMs'] as num?)?.toInt() ?? 8000,
              slides: slides,
            );
            return _cachedConfig!;
          }
        }
      }
    } catch (e) {
      debugPrint('[HomeHeroService] Notice fetching home hero: $e');
    }

    _cachedConfig ??= HomeHeroConfig.defaultFallback;
    return _cachedConfig!;
  }
}

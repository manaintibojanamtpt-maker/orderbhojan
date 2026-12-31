/// Authoritative structured dietary classification for kitchens and dishes.
/// Never relies on restaurant names, dish names, or marketing text alone.
enum KitchenDietaryType {
  pureVeg,
  mixed,
  nonVeg,
  unknown,
}

enum DishDietaryType {
  veg,
  nonVeg,
  unknown,
}

class DietaryClassifier {
  const DietaryClassifier._();

  /// Parses structured kitchen dietary metadata.
  /// Distinguishes pure vegetarian, mixed, non-vegetarian, and unknown.
  /// Fails closed to [KitchenDietaryType.unknown] when metadata is absent.
  static KitchenDietaryType parseKitchenDietary(Map<String, dynamic> data) {
    final dietaryRaw = (data['dietaryType'] ??
            data['dietaryClassification'] ??
            data['dietary'] ??
            '')
        .toString()
        .trim()
        .toLowerCase();

    if (dietaryRaw == 'pure_veg' || dietaryRaw == 'pureveg' || dietaryRaw == 'pure-veg') {
      return KitchenDietaryType.pureVeg;
    }
    if (dietaryRaw == 'mixed' || dietaryRaw == 'both' || dietaryRaw == 'veg_nonveg') {
      return KitchenDietaryType.mixed;
    }
    if (dietaryRaw == 'non_veg' || dietaryRaw == 'nonveg' || dietaryRaw == 'non-veg') {
      return KitchenDietaryType.nonVeg;
    }

    final badges = (data['badges'] as List<dynamic>?)
            ?.map((e) => e.toString().trim().toLowerCase())
            .toSet() ??
        const <String>{};

    if (badges.contains('non_veg') || badges.contains('non-veg')) {
      return KitchenDietaryType.nonVeg;
    }
    if (badges.contains('mixed')) {
      return KitchenDietaryType.mixed;
    }
    if (badges.contains('pure_veg') || badges.contains('pure-veg')) {
      return KitchenDietaryType.pureVeg;
    }

    if (data['isPureVeg'] is bool) {
      return (data['isPureVeg'] as bool)
          ? KitchenDietaryType.pureVeg
          : KitchenDietaryType.mixed;
    }

    // Note: Backend `veg: true` without `pure_veg` badge (e.g. `badges: ['veg', 'offer']`)
    // indicates a kitchen that serves vegetarian options alongside non-veg (mixed).
    if (data['veg'] is bool) {
      if (data['veg'] == false) {
        return KitchenDietaryType.nonVeg;
      }
      if (badges.contains('veg')) {
        return KitchenDietaryType.mixed;
      }
      return KitchenDietaryType.unknown;
    }

    return KitchenDietaryType.unknown;
  }

  /// Parses structured dish dietary metadata.
  /// Fails closed to [DishDietaryType.unknown] when metadata is missing or unrecognized.
  static DishDietaryType parseDishDietary(Map<String, dynamic> data) {
    final dietaryRaw = (data['dietary'] ??
            data['dietaryType'] ??
            data['dietaryClassification'] ??
            '')
        .toString()
        .trim()
        .toLowerCase();

    if (dietaryRaw == 'veg' ||
        dietaryRaw == 'pure_veg' ||
        dietaryRaw == 'vegetarian') {
      return DishDietaryType.veg;
    }
    if (dietaryRaw == 'nonveg' ||
        dietaryRaw == 'non_veg' ||
        dietaryRaw == 'non-veg' ||
        dietaryRaw == 'non_vegetarian' ||
        dietaryRaw == 'egg') {
      return DishDietaryType.nonVeg;
    }

    if (data['isVeg'] is bool) {
      return (data['isVeg'] as bool)
          ? DishDietaryType.veg
          : DishDietaryType.nonVeg;
    }
    if (data['veg'] is bool) {
      return (data['veg'] as bool)
          ? DishDietaryType.veg
          : DishDietaryType.nonVeg;
    }

    return DishDietaryType.unknown;
  }
}

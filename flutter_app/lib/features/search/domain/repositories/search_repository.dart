import '../models/search_result.dart';

abstract class SearchRepository {
  /// Searches BhojanOS Direct kitchens and dishes.
  /// Handles provider failures gracefully.
  Future<GlobalSearchResponse> search({
    required String query,
    double? latitude,
    double? longitude,
    bool? vegOnly,
    SearchProvider? providerFilter,
  });
}

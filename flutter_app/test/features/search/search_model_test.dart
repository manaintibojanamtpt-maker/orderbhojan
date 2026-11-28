import 'package:flutter_test/flutter_test.dart';
import 'package:orderbhojan/features/search/domain/models/search_result.dart';

void main() {
  group('SearchResultItem & GlobalSearchResponse Tests', () {
    test('SearchResultItem provider attribution badges', () {
      const directItem = SearchResultItem(
        id: 'k1',
        type: SearchItemType.restaurant,
        name: 'Amma Vantalu',
        subtitle: 'Authentic Telugu Meals',
        costOrPrice: '₹150 for one',
        deliveryTime: '25-30 mins',
        provider: SearchProvider.direct,
        slug: 'amma-vantalu',
        destinationRoute: '/restaurant/k1',
      );

      expect(directItem.providerBadgeText, '[BHOJANOS DIRECT]');
    });

    test('GlobalSearchResponse failure and aggregation', () {
      const directItem = SearchResultItem(
        id: 'k1',
        type: SearchItemType.restaurant,
        name: 'Amma Vantalu',
        subtitle: 'Authentic Telugu Meals',
        costOrPrice: '₹150 for one',
        deliveryTime: '25-30 mins',
        provider: SearchProvider.direct,
        slug: 'amma-vantalu',
        destinationRoute: '/restaurant/k1',
      );

      final response = GlobalSearchResponse(
        query: 'biryani',
        directResults: const [directItem],
        isDirectFailed: false,
        totalResults: 1,
      );

      expect(response.hasPartialFailure, isFalse);
      expect(response.hasCompleteFailure, isFalse);
      expect(response.allResults.length, 1);
      expect(response.allResults.first.name, 'Amma Vantalu');
    });
  });
}

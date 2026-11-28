import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:orderbhojan/core/services/preferences_service.dart';
import 'package:orderbhojan/features/search/domain/models/search_result.dart';
import 'package:orderbhojan/features/search/domain/repositories/search_repository.dart';
import 'package:orderbhojan/features/search/presentation/bloc/search_bloc.dart';
import 'package:orderbhojan/features/search/presentation/bloc/search_event.dart';
import 'package:orderbhojan/features/search/presentation/bloc/search_state.dart';

class MockSearchRepository implements SearchRepository {
  bool failDirect = false;

  @override
  Future<GlobalSearchResponse> search({
    required String query,
    double? latitude,
    double? longitude,
    bool? vegOnly,
    SearchProvider? providerFilter,
  }) async {
    final isVegOnly = vegOnly ?? false;
    final direct = failDirect
        ? <SearchResultItem>[]
        : [
            const SearchResultItem(
              id: 'k_direct_1',
              type: SearchItemType.dish,
              name: 'Gongura Mutton',
              subtitle: 'Spicy traditional delicacy',
              costOrPrice: '₹320',
              deliveryTime: '30 mins',
              provider: SearchProvider.direct,
              isVeg: false,
              slug: 'gongura-mutton',
              destinationRoute: '/dish/k_direct_1',
            ),
            const SearchResultItem(
              id: 'k_direct_2',
              type: SearchItemType.restaurant,
              name: 'Rayalaseema Ruchulu',
              subtitle: 'Authentic Andhra Meals',
              costOrPrice: '₹200 for one',
              deliveryTime: '25 mins',
              provider: SearchProvider.direct,
              isVeg: true,
              slug: 'rayalaseema-ruchulu',
              destinationRoute: '/restaurant/k_direct_2',
            ),
          ];

    List<SearchResultItem> filteredDirect = direct;

    if (isVegOnly) {
      filteredDirect = filteredDirect.where((item) => item.isVeg).toList();
    }

    return GlobalSearchResponse(
      query: query,
      directResults: filteredDirect,
      isDirectFailed: failDirect,
      directErrorMessage: failDirect ? 'Direct backend timeout' : null,
      totalResults: filteredDirect.length,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SearchBloc State Management Tests', () {
    late MockSearchRepository mockRepo;
    late PreferencesService prefsService;
    late SearchBloc bloc;

    setUp(() async {
      SharedPreferences.setMockInitialValues({'ob_pure_veg_filter': false});
      final prefs = await SharedPreferences.getInstance();
      prefsService = PreferencesService(prefs);
      mockRepo = MockSearchRepository();
      bloc = SearchBloc(
        repository: mockRepo,
        prefs: prefsService,
      );
    });

    tearDown(() {
      bloc.close();
    });

    test('initial state has default pure veg setting from preferences', () {
      expect(bloc.state, isA<SearchInitial>());
      expect(bloc.state.vegOnly, isFalse);
    });

    test('SearchQuerySubmitted queries repository and emits SearchLoaded', () async {
      bloc.add(const SearchQuerySubmitted('biryani'));

      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<SearchLoaded>()
              .having((s) => s.query, 'query', 'biryani')
              .having((s) => s.displayedResults.length, 'displayedResults.length', 2)
              .having((s) => s.response.hasPartialFailure, 'hasPartialFailure', isFalse),
        ),
      );
    });

    test('SearchProviderFilterChanged filters displayed results by provider', () async {
      bloc.add(const SearchQuerySubmitted('biryani'));
      await bloc.stream.firstWhere((s) => s is SearchLoaded);

      bloc.add(const SearchProviderFilterChanged(SearchProvider.direct));

      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<SearchLoaded>()
              .having((s) => s.providerFilter, 'providerFilter', SearchProvider.direct)
              .having((s) => s.displayedResults.length, 'displayedResults.length', 2),
        ),
      );
    });

    test('Direct provider failure emits SearchError', () async {
      mockRepo.failDirect = true;

      bloc.add(const SearchQuerySubmitted('gongura'));

      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<SearchError>()
              .having((s) => s.message, 'message', 'Direct backend timeout'),
        ),
      );
    });

    test('SearchDietaryFilterToggled filters veg only items', () async {
      bloc.add(const SearchQuerySubmitted('food'));
      await bloc.stream.firstWhere((s) => s is SearchLoaded);

      bloc.add(const SearchDietaryFilterToggled(true));

      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<SearchLoaded>()
              .having((s) => s.vegOnly, 'vegOnly', isTrue)
              .having((s) => s.displayedResults.length, 'displayedResults.length', 1)
              .having((s) => s.displayedResults.first.name, 'name', 'Rayalaseema Ruchulu'),
        ),
      );
    });

    test('ClearSearchQuery resets state to SearchInitial', () async {
      bloc.add(const SearchQuerySubmitted('biryani'));
      await bloc.stream.firstWhere((s) => s is SearchLoaded);

      bloc.add(const ClearSearchQuery());

      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<SearchInitial>(),
        ),
      );
    });
  });
}

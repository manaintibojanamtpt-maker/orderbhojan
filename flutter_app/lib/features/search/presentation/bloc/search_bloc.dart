import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/services/preferences_service.dart';
import '../../domain/repositories/search_repository.dart';
import 'search_event.dart';
import 'search_state.dart';

class SearchBloc extends Bloc<SearchEvent, SearchState> {
  final SearchRepository _repository;
  final PreferencesService _prefs;

  SearchBloc({
    required SearchRepository repository,
    required PreferencesService prefs,
  })  : _repository = repository,
        _prefs = prefs,
        super(SearchInitial(vegOnly: prefs.isPureVeg())) {
    on<SearchQuerySubmitted>(_onSearchQuerySubmitted);
    on<SearchProviderFilterChanged>(_onSearchProviderFilterChanged);
    on<SearchDietaryFilterToggled>(_onSearchDietaryFilterToggled);
    on<ClearSearchQuery>(_onClearSearchQuery);
  }

  Future<void> _onSearchQuerySubmitted(
    SearchQuerySubmitted event,
    Emitter<SearchState> emit,
  ) async {
    final q = event.query.trim();
    if (q.isEmpty) {
      emit(SearchInitial(
        query: '',
        providerFilter: state.providerFilter,
        vegOnly: state.vegOnly,
      ));
      return;
    }

    emit(SearchLoading(
      query: q,
      providerFilter: state.providerFilter,
      vegOnly: state.vegOnly,
    ));

    final coords = _prefs.getActiveCoordinates();

    try {
      final res = await _repository.search(
        query: q,
        latitude: coords?['lat'],
        longitude: coords?['lng'],
        vegOnly: state.vegOnly,
        providerFilter: state.providerFilter,
      );

      if (res.hasCompleteFailure) {
        emit(SearchError(
          message: res.directErrorMessage ?? 'Search failed across all providers',
          query: q,
          providerFilter: state.providerFilter,
          vegOnly: state.vegOnly,
        ));
      } else if (res.totalResults == 0) {
        emit(SearchEmpty(
          query: q,
          providerFilter: state.providerFilter,
          vegOnly: state.vegOnly,
        ));
      } else {
        emit(SearchLoaded(
          response: res,
          query: q,
          providerFilter: state.providerFilter,
          vegOnly: state.vegOnly,
        ));
      }
    } catch (e) {
      emit(SearchError(
        message: 'Could not complete search: $e',
        query: q,
        providerFilter: state.providerFilter,
        vegOnly: state.vegOnly,
      ));
    }
  }

  Future<void> _onSearchProviderFilterChanged(
    SearchProviderFilterChanged event,
    Emitter<SearchState> emit,
  ) async {
    final currentQ = state.query;
    final newFilter = event.provider;

    if (state is SearchLoaded) {
      final loaded = state as SearchLoaded;
      emit(SearchLoaded(
        response: loaded.response,
        query: currentQ,
        providerFilter: newFilter,
        vegOnly: state.vegOnly,
      ));
      return;
    }

    if (currentQ.isEmpty) {
      emit(SearchInitial(
        query: '',
        providerFilter: newFilter,
        vegOnly: state.vegOnly,
      ));
      return;
    }

    add(SearchQuerySubmitted(currentQ));
  }

  Future<void> _onSearchDietaryFilterToggled(
    SearchDietaryFilterToggled event,
    Emitter<SearchState> emit,
  ) async {
    final currentQ = state.query;
    final newVeg = event.vegOnly;

    if (state is SearchLoaded) {
      final loaded = state as SearchLoaded;
      emit(SearchLoaded(
        response: loaded.response,
        query: currentQ,
        providerFilter: state.providerFilter,
        vegOnly: newVeg,
      ));
      return;
    }

    if (currentQ.isEmpty) {
      emit(SearchInitial(
        query: '',
        providerFilter: state.providerFilter,
        vegOnly: newVeg,
      ));
      return;
    }

    add(SearchQuerySubmitted(currentQ));
  }

  void _onClearSearchQuery(
    ClearSearchQuery event,
    Emitter<SearchState> emit,
  ) {
    emit(SearchInitial(
      query: '',
      providerFilter: state.providerFilter,
      vegOnly: state.vegOnly,
    ));
  }
}

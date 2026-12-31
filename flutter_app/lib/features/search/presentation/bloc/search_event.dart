import 'package:equatable/equatable.dart';
import '../../domain/models/search_result.dart';

abstract class SearchEvent extends Equatable {
  const SearchEvent();

  @override
  List<Object?> get props => [];
}

class SearchQuerySubmitted extends SearchEvent {
  final String query;

  const SearchQuerySubmitted(this.query);

  @override
  List<Object?> get props => [query];
}

class SearchProviderFilterChanged extends SearchEvent {
  final SearchProvider? provider;

  const SearchProviderFilterChanged(this.provider);

  @override
  List<Object?> get props => [provider];
}

class SearchDietaryFilterToggled extends SearchEvent {
  final bool vegOnly;

  const SearchDietaryFilterToggled(this.vegOnly);

  @override
  List<Object?> get props => [vegOnly];
}

class ClearSearchQuery extends SearchEvent {
  const ClearSearchQuery();
}

import 'package:equatable/equatable.dart';
import '../../domain/models/search_result.dart';

abstract class SearchState extends Equatable {
  final String query;
  final SearchProvider? providerFilter;
  final bool vegOnly;

  const SearchState({
    this.query = '',
    this.providerFilter,
    this.vegOnly = false,
  });

  @override
  List<Object?> get props => [query, providerFilter, vegOnly];
}

class SearchInitial extends SearchState {
  const SearchInitial({
    super.query,
    super.providerFilter,
    super.vegOnly,
  });
}

class SearchLoading extends SearchState {
  const SearchLoading({
    required super.query,
    super.providerFilter,
    super.vegOnly,
  });
}

class SearchLoaded extends SearchState {
  final GlobalSearchResponse response;

  const SearchLoaded({
    required this.response,
    required super.query,
    super.providerFilter,
    super.vegOnly,
  });

  List<SearchResultItem> get displayedResults {
    final List<SearchResultItem> items = response.directResults;

    if (vegOnly) {
      return items.where((item) => item.isVeg).toList();
    }
    return items;
  }

  @override
  List<Object?> get props => [
        ...super.props,
        response,
      ];
}

class SearchEmpty extends SearchState {
  const SearchEmpty({
    required super.query,
    super.providerFilter,
    super.vegOnly,
  });
}

class SearchError extends SearchState {
  final String message;

  const SearchError({
    required this.message,
    required super.query,
    super.providerFilter,
    super.vegOnly,
  });

  @override
  List<Object?> get props => [
        ...super.props,
        message,
      ];
}

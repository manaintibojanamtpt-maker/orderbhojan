enum HomeProviderFilter {
  all,
  kitchens;

  String get displayName {
    switch (this) {
      case HomeProviderFilter.all:
        return 'All Food';
      case HomeProviderFilter.kitchens:
        return 'Home Kitchens';
    }
  }

  String get subtitle {
    switch (this) {
      case HomeProviderFilter.all:
        return 'All local kitchens';
      case HomeProviderFilter.kitchens:
        return 'Direct kitchens';
    }
  }
}

import '../models/delivery_location.dart';

abstract class LocationRepository {
  /// Resolves current GPS coordinates using native Android location manager.
  /// Throws PlatformException on PERMISSION_DENIED or GPS_DISABLED.
  Future<DeliveryLocation> getCurrentGpsLocation();

  /// Reverse geocodes coordinates into a human-readable Indian street address.
  /// Probes `POST /api/location/reverse-geocode`, falls back to `GET /api/location/reverse`.
  Future<String> reverseGeocode({
    required double lat,
    required double lng,
    String? language,
  });

  /// Forward geocodes an address/locality query via `GET /api/location/search`.
  Future<List<DeliveryLocation>> searchLocations(String query);

  /// Lists saved addresses for current user.
  /// Isolated: Authenticated users fetch from Firestore; guests fetch from local storage.
  Future<List<SavedAddress>> getSavedAddresses();

  /// Saves a new address. If authenticated, persists to Firestore `customers/{uid}/addresses`.
  Future<SavedAddress> saveAddress(SavedAddress address);

  /// Deletes a saved address by ID.
  Future<void> deleteAddress(String id);

  /// Sets an address as the default active delivery address.
  Future<void> setDefaultAddress(String id);
}

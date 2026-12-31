import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/services/preferences_service.dart';
import '../../domain/models/delivery_location.dart';
import '../../domain/repositories/location_repository.dart';

class LocationRepositoryImpl implements LocationRepository {
  final MethodChannel _platformChannel;
  final Dio? _dio;
  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  final PreferencesService _prefs;
  final Uuid _uuid;

  LocationRepositoryImpl({
    MethodChannel? platformChannel,
    Dio? dio,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    required PreferencesService prefs,
    Uuid? uuid,
  })  : _platformChannel = platformChannel ??
            const MethodChannel('com.bhojanos.customer/platform'),
        _dio = dio,
        _firestore = firestore,
        _auth = auth,
        _prefs = prefs,
        _uuid = uuid ?? const Uuid();

  @override
  Future<List<DeliveryLocation>> searchLocations(String query) async {
    final trimmed = query.trim();
    if (_dio == null || trimmed.length < 3) return [];
    try {
      final resp = await _dio.get(
        '/api/location/search',
        queryParameters: {'q': trimmed, 'limit': 5, 'countryCodes': 'in'},
        options: Options(receiveTimeout: const Duration(seconds: 10)),
      );
      if (resp.statusCode == 200 && resp.data is Map) {
        final raw = resp.data as Map;
        final list = raw['value'] ?? raw['results'] ?? raw['data'];
        if (list is List) {
          final results = <DeliveryLocation>[];
          for (final item in list) {
            if (item is Map) {
              final lat = (item['lat'] as num?)?.toDouble();
              final lng = (item['lng'] as num?)?.toDouble();
              final display = (item['displayName'] ??
                      item['displayLabel'] ??
                      item['formattedAddress'] ??
                      '')
                  .toString()
                  .trim();
              if (lat != null &&
                  lng != null &&
                  PreferencesService.isValidCoordinatePair(lat, lng) &&
                  display.isNotEmpty) {
                results.add(DeliveryLocation(
                  formattedAddress: display,
                  latitude: lat,
                  longitude: lng,
                  isGps: false,
                ));
              }
            }
          }
          return results;
        }
      }
    } catch (e) {
      debugPrint('[LocationRepo] searchLocations notice: $e');
    }
    return [];
  }

  @override
  Future<DeliveryLocation> getCurrentGpsLocation() async {
    try {
      final res = await _platformChannel.invokeMethod('getCurrentLocation');
      if (res is Map) {
        final lat = (res['lat'] as num).toDouble();
        final lng = (res['lng'] as num).toDouble();

        // Update active coordinates in persistent preferences
        await _prefs.setActiveCoordinates(lat, lng);

        // Reverse geocode into human-readable Indian address
        String formatted = '';
        try {
          formatted = await reverseGeocode(lat: lat, lng: lng);
        } catch (e) {
          debugPrint('[LocationRepo] Reverse geocode fallback: $e');
          formatted = 'Current Location (${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)})';
        }

        return DeliveryLocation(
          formattedAddress: formatted,
          latitude: lat,
          longitude: lng,
          isGps: true,
        );
      }
      throw PlatformException(
        code: 'GPS_UNAVAILABLE',
        message: 'Could not obtain valid GPS coordinates',
      );
    } on PlatformException {
      rethrow;
    } catch (e) {
      throw PlatformException(
        code: 'LOCATION_ERROR',
        message: e.toString(),
      );
    }
  }

  @override
  Future<String> reverseGeocode({
    required double lat,
    required double lng,
    String? language,
  }) async {
    if (_dio == null) {
      return 'Location ($lat, $lng)';
    }

    // 1. Probe POST /api/location/reverse-geocode as specified in contract
    try {
      final postRes = await _dio.post(
        '/api/location/reverse-geocode',
        data: {
          'lat': lat,
          'lng': lng,
          if (language != null) 'language': language,
        },
      );
      if (postRes.statusCode == 200 && postRes.data is Map) {
        final val = postRes.data['value'] ?? postRes.data;
        if (val is Map) {
          final addr = val['formattedAddress'] ??
              val['displayLabel'] ??
              val['text']?['formatted'] ??
              val['address'];
          if (addr != null && addr.toString().isNotEmpty) {
            return addr.toString();
          }
        }
      }
    } catch (e) {
      debugPrint('[LocationRepo] POST /api/location/reverse-geocode notice: $e');
    }

    // 2. Probe GET /api/location/reverse (standard backend endpoint)
    try {
      final getRes = await _dio.get(
        '/api/location/reverse',
        queryParameters: {
          'lat': lat,
          'lng': lng,
          if (language != null) 'language': language,
        },
      );
      if (getRes.statusCode == 200 && getRes.data is Map) {
        final val = getRes.data['value'];
        if (val is Map) {
          final display = val['displayLabel'] as String?;
          final formatted = val['text']?['formatted'] as String?;
          if (display != null && display.isNotEmpty) return display;
          if (formatted != null && formatted.isNotEmpty) return formatted;
        }
      }
    } catch (e) {
      debugPrint('[LocationRepo] GET /api/location/reverse notice: $e');
    }

    // 3. Fallback to GET /api/marketplace/location/reverse
    try {
      final mktRes = await _dio.get(
        '/api/marketplace/location/reverse',
        queryParameters: {'lat': lat, 'lng': lng},
      );
      if (mktRes.statusCode == 200 && mktRes.data is Map) {
        final val = mktRes.data['value'];
        if (val is Map) {
          final label = val['displayLabel'] as String? ??
              val['text']?['formatted'] as String?;
          if (label != null && label.isNotEmpty) return label;
        }
      }
    } catch (e) {
      debugPrint('[LocationRepo] GET /api/marketplace/location/reverse notice: $e');
    }

    return 'Resolved Location ($lat, $lng)';
  }

  @override
  Future<List<SavedAddress>> getSavedAddresses() async {
    final user = _auth?.currentUser;

    // Authenticated customer: fetch from Firestore customers/{uid}/addresses
    if (user != null && !user.isAnonymous && _firestore != null) {
      try {
        final snapshot = await _firestore
            .collection('customers')
            .doc(user.uid)
            .collection('addresses')
            .get();

        if (snapshot.docs.isNotEmpty) {
          final addresses = snapshot.docs.map((doc) {
            final data = doc.data();
            final tagStr = data['label'] as String? ?? 'Home';
            final isDef = data['isDefault'] as bool? ?? false;
            final inst = data['deliveryInstructions'] as String?;

            String flat = '';
            String street = '';
            String? area;
            String? city;
            String? pincode;
            double? lat;
            double? lng;

            if (data['address'] is Map) {
              final a = data['address'] as Map<String, dynamic>;
              flat = (a['flat'] ?? a['building'] ?? '').toString();
              street = (a['street'] ?? a['landmark'] ?? '').toString();
              area = a['areaName']?.toString() ?? a['area']?.toString();
              city = a['cityName']?.toString() ?? a['city']?.toString();
              pincode = a['pincode']?.toString();
              if (a['coordinates'] is Map) {
                final coords = a['coordinates'] as Map<String, dynamic>;
                lat = (coords['lat'] as num?)?.toDouble();
                lng = (coords['lng'] as num?)?.toDouble();
              }
            } else if (data['address'] is String) {
              street = data['address'] as String;
            }

            if (lat == null && data['lat'] != null) {
              lat = (data['lat'] as num?)?.toDouble();
            }
            if (lng == null && data['lng'] != null) {
              lng = (data['lng'] as num?)?.toDouble();
            }

            return SavedAddress(
              id: doc.id,
              label: AddressLabelExtension.fromString(tagStr),
              flat: flat,
              street: street,
              area: area,
              city: city,
              pincode: pincode,
              latitude: lat,
              longitude: lng,
              isDefault: isDef,
              deliveryInstructions: inst,
            );
          }).toList();

          return addresses;
        }
      } catch (e) {
        debugPrint('[LocationRepo] Firestore getSavedAddresses notice: $e');
      }
    }

    // Guest / local fallback: isolated from other users
    final localList = _prefs.getSavedAddresses();
    return localList.map((m) {
      return SavedAddress(
        id: m['id'] ?? _uuid.v4(),
        label: AddressLabelExtension.fromString(m['tag']),
        flat: m['flat'] ?? '',
        street: m['address'] ?? m['title'] ?? '',
        area: m['area'],
        city: m['city'],
        pincode: m['pincode'],
        latitude: m['lat'] != null ? double.tryParse(m['lat']!) : null,
        longitude: m['lng'] != null ? double.tryParse(m['lng']!) : null,
        isDefault: m['isDefault'] == 'true',
        deliveryInstructions: m['deliveryInstructions'],
      );
    }).toList();
  }

  @override
  Future<SavedAddress> saveAddress(SavedAddress address) async {
    final user = _auth?.currentUser;
    final id = address.id.isNotEmpty ? address.id : _uuid.v4();
    final addressToSave = SavedAddress(
      id: id,
      label: address.label,
      customLabel: address.customLabel,
      flat: address.flat,
      street: address.street,
      area: address.area,
      city: address.city,
      pincode: address.pincode,
      latitude: address.latitude,
      longitude: address.longitude,
      isDefault: address.isDefault,
      deliveryInstructions: address.deliveryInstructions,
    );

    // If authenticated, persist to Firestore customers/{uid}/addresses
    if (user != null && !user.isAnonymous && _firestore != null) {
      try {
        final docRef = _firestore
            .collection('customers')
            .doc(user.uid)
            .collection('addresses')
            .doc(id);

        if (addressToSave.isDefault) {
          // Clear any other default
          final existing = await _firestore
              .collection('customers')
              .doc(user.uid)
              .collection('addresses')
              .where('isDefault', isEqualTo: true)
              .get();
          for (final d in existing.docs) {
            if (d.id != id) {
              await d.reference.update({'isDefault': false});
            }
          }
        }

        await docRef.set({
          'label': addressToSave.label.name,
          if (addressToSave.customLabel != null)
            'customLabel': addressToSave.customLabel,
          'isDefault': addressToSave.isDefault,
          if (addressToSave.deliveryInstructions != null)
            'deliveryInstructions': addressToSave.deliveryInstructions,
          'address': {
            'country': 'IN',
            'flat': addressToSave.flat,
            'street': addressToSave.street,
            if (addressToSave.area != null) 'areaName': addressToSave.area,
            if (addressToSave.city != null) 'cityName': addressToSave.city,
            if (addressToSave.pincode != null)
              'pincode': addressToSave.pincode,
            if (addressToSave.latitude != null &&
                addressToSave.longitude != null)
              'coordinates': {
                'lat': addressToSave.latitude,
                'lng': addressToSave.longitude,
              },
          },
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('[LocationRepo] Firestore saveAddress notice: $e');
      }
    }

    // Always update local cache & preferences
    final localMap = {
      'id': id,
      'tag': addressToSave.label.displayName,
      'title': addressToSave.displayTitle,
      'address': addressToSave.formattedAddress,
      'flat': addressToSave.flat,
      if (addressToSave.area != null) 'area': addressToSave.area!,
      if (addressToSave.city != null) 'city': addressToSave.city!,
      if (addressToSave.pincode != null) 'pincode': addressToSave.pincode!,
      if (addressToSave.latitude != null)
        'lat': addressToSave.latitude.toString(),
      if (addressToSave.longitude != null)
        'lng': addressToSave.longitude.toString(),
      'isDefault': addressToSave.isDefault ? 'true' : 'false',
      if (addressToSave.deliveryInstructions != null)
        'deliveryInstructions': addressToSave.deliveryInstructions!,
    };

    await _prefs.addSavedAddress(localMap);
    if (addressToSave.isDefault) {
      await _prefs.setActiveAddress(addressToSave.formattedAddress);
      if (addressToSave.latitude != null && addressToSave.longitude != null) {
        await _prefs.setActiveCoordinates(
            addressToSave.latitude!, addressToSave.longitude!);
      }
    }

    return addressToSave;
  }

  @override
  Future<void> deleteAddress(String id) async {
    final user = _auth?.currentUser;
    if (user != null && !user.isAnonymous && _firestore != null) {
      try {
        await _firestore
            .collection('customers')
            .doc(user.uid)
            .collection('addresses')
            .doc(id)
            .delete();
      } catch (e) {
        debugPrint('[LocationRepo] Firestore deleteAddress notice: $e');
      }
    }

    final saved = _prefs.getSavedAddresses();
    saved.removeWhere((item) => item['id'] == id);
    await _prefs.saveAddresses(saved);
  }

  @override
  Future<void> setDefaultAddress(String id) async {
    final addresses = await getSavedAddresses();
    for (final addr in addresses) {
      if (addr.id == id) {
        await saveAddress(SavedAddress(
          id: addr.id,
          label: addr.label,
          customLabel: addr.customLabel,
          flat: addr.flat,
          street: addr.street,
          area: addr.area,
          city: addr.city,
          pincode: addr.pincode,
          latitude: addr.latitude,
          longitude: addr.longitude,
          isDefault: true,
          deliveryInstructions: addr.deliveryInstructions,
        ));
        break;
      }
    }
  }
}

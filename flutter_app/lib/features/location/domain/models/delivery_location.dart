import 'package:equatable/equatable.dart';

enum AddressLabel { home, work, other }

extension AddressLabelExtension on AddressLabel {
  String get displayName {
    switch (this) {
      case AddressLabel.home:
        return 'Home';
      case AddressLabel.work:
        return 'Work';
      case AddressLabel.other:
        return 'Other';
    }
  }

  static AddressLabel fromString(String? val) {
    final lower = (val ?? '').toLowerCase().trim();
    if (lower == 'work') return AddressLabel.work;
    if (lower == 'other') return AddressLabel.other;
    return AddressLabel.home;
  }
}

class DeliveryLocation extends Equatable {
  final String formattedAddress;
  final String? flat;
  final String? street;
  final String? area;
  final String? city;
  final String? pincode;
  final double? latitude;
  final double? longitude;
  final bool isGps;
  final AddressLabel label;

  const DeliveryLocation({
    required this.formattedAddress,
    this.flat,
    this.street,
    this.area,
    this.city,
    this.pincode,
    this.latitude,
    this.longitude,
    this.isGps = false,
    this.label = AddressLabel.home,
  });

  @override
  List<Object?> get props => [
        formattedAddress,
        flat,
        street,
        area,
        city,
        pincode,
        latitude,
        longitude,
        isGps,
        label,
      ];
}

class SavedAddress extends Equatable {
  final String id;
  final AddressLabel label;
  final String? customLabel;
  final String flat;
  final String street;
  final String? area;
  final String? city;
  final String? pincode;
  final double? latitude;
  final double? longitude;
  final bool isDefault;
  final String? deliveryInstructions;

  const SavedAddress({
    required this.id,
    this.label = AddressLabel.home,
    this.customLabel,
    required this.flat,
    required this.street,
    this.area,
    this.city,
    this.pincode,
    this.latitude,
    this.longitude,
    this.isDefault = false,
    this.deliveryInstructions,
  });

  String get formattedAddress {
    final parts = [flat, street, area, city, pincode]
        .where((p) => p != null && p.trim().isNotEmpty)
        .toList();
    return parts.join(', ');
  }

  String get displayTitle {
    if (customLabel != null && customLabel!.trim().isNotEmpty) {
      return customLabel!;
    }
    final prefix = label.displayName;
    if (area != null && area!.isNotEmpty) {
      return '$prefix, $area';
    }
    return prefix;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'label': label.name,
      if (customLabel != null) 'customLabel': customLabel,
      'flat': flat,
      'street': street,
      if (area != null) 'area': area,
      if (city != null) 'city': city,
      if (pincode != null) 'pincode': pincode,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      'isDefault': isDefault,
      if (deliveryInstructions != null)
        'deliveryInstructions': deliveryInstructions,
    };
  }

  factory SavedAddress.fromJson(Map<String, dynamic> json) {
    return SavedAddress(
      id: json['id'] as String? ?? '',
      label: AddressLabelExtension.fromString(json['label'] as String?),
      customLabel: json['customLabel'] as String?,
      flat: json['flat'] as String? ?? '',
      street: json['street'] as String? ?? '',
      area: json['area'] as String?,
      city: json['city'] as String?,
      pincode: json['pincode'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble() ??
          (json['lat'] != null ? double.tryParse(json['lat'].toString()) : null),
      longitude: (json['longitude'] as num?)?.toDouble() ??
          (json['lng'] != null ? double.tryParse(json['lng'].toString()) : null),
      isDefault: json['isDefault'] as bool? ?? false,
      deliveryInstructions: json['deliveryInstructions'] as String?,
    );
  }

  @override
  List<Object?> get props => [
        id,
        label,
        customLabel,
        flat,
        street,
        area,
        city,
        pincode,
        latitude,
        longitude,
        isDefault,
        deliveryInstructions,
      ];
}

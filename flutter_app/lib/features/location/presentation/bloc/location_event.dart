import 'package:equatable/equatable.dart';
import '../../domain/models/delivery_location.dart';

abstract class LocationEvent extends Equatable {
  const LocationEvent();

  @override
  List<Object?> get props => [];
}

class LoadLocationAndAddresses extends LocationEvent {
  const LoadLocationAndAddresses();
}

class DetectGpsLocation extends LocationEvent {
  const DetectGpsLocation();
}

class SelectDeliveryAddress extends LocationEvent {
  final SavedAddress address;

  const SelectDeliveryAddress(this.address);

  @override
  List<Object?> get props => [address];
}

class SaveNewAddress extends LocationEvent {
  final SavedAddress address;

  const SaveNewAddress(this.address);

  @override
  List<Object?> get props => [address];
}

class DeleteSavedAddress extends LocationEvent {
  final String id;

  const DeleteSavedAddress(this.id);

  @override
  List<Object?> get props => [id];
}

class SetDefaultDeliveryAddress extends LocationEvent {
  final String id;

  const SetDefaultDeliveryAddress(this.id);

  @override
  List<Object?> get props => [id];
}

class ManualAddressSelected extends LocationEvent {
  final String address;
  final double? latitude;
  final double? longitude;

  const ManualAddressSelected({
    required this.address,
    this.latitude,
    this.longitude,
  });

  @override
  List<Object?> get props => [address, latitude, longitude];
}

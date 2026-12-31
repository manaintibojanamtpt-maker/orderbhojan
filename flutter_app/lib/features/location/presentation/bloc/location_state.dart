import 'package:equatable/equatable.dart';
import '../../domain/models/delivery_location.dart';

abstract class LocationState extends Equatable {
  final String activeAddress;
  final double? activeLat;
  final double? activeLng;
  final List<SavedAddress> savedAddresses;

  const LocationState({
    this.activeAddress = '',
    this.activeLat,
    this.activeLng,
    this.savedAddresses = const [],
  });

  @override
  List<Object?> get props => [
        activeAddress,
        activeLat,
        activeLng,
        savedAddresses,
      ];
}

class LocationInitial extends LocationState {
  const LocationInitial();
}

class LocationLoading extends LocationState {
  const LocationLoading({
    super.activeAddress,
    super.activeLat,
    super.activeLng,
    super.savedAddresses,
  });
}

class LocationLoaded extends LocationState {
  final bool isGpsDetecting;
  final String? statusMessage;

  const LocationLoaded({
    required super.activeAddress,
    super.activeLat,
    super.activeLng,
    required super.savedAddresses,
    this.isGpsDetecting = false,
    this.statusMessage,
  });

  LocationLoaded copyWith({
    String? activeAddress,
    double? activeLat,
    double? activeLng,
    List<SavedAddress>? savedAddresses,
    bool? isGpsDetecting,
    String? statusMessage,
  }) {
    return LocationLoaded(
      activeAddress: activeAddress ?? this.activeAddress,
      activeLat: activeLat ?? this.activeLat,
      activeLng: activeLng ?? this.activeLng,
      savedAddresses: savedAddresses ?? this.savedAddresses,
      isGpsDetecting: isGpsDetecting ?? this.isGpsDetecting,
      statusMessage: statusMessage,
    );
  }

  @override
  List<Object?> get props => [
        ...super.props,
        isGpsDetecting,
        statusMessage,
      ];
}

class LocationPermissionDenied extends LocationState {
  final String message;

  const LocationPermissionDenied({
    required this.message,
    super.activeAddress,
    super.activeLat,
    super.activeLng,
    super.savedAddresses,
  });

  @override
  List<Object?> get props => [...super.props, message];
}

class LocationGpsDisabled extends LocationState {
  final String message;

  const LocationGpsDisabled({
    required this.message,
    super.activeAddress,
    super.activeLat,
    super.activeLng,
    super.savedAddresses,
  });

  @override
  List<Object?> get props => [...super.props, message];
}

class LocationError extends LocationState {
  final String message;

  const LocationError({
    required this.message,
    super.activeAddress,
    super.activeLat,
    super.activeLng,
    super.savedAddresses,
  });

  @override
  List<Object?> get props => [...super.props, message];
}

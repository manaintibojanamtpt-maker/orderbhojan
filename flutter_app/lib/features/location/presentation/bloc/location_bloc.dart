import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/services/preferences_service.dart';
import '../../domain/repositories/location_repository.dart';
import 'location_event.dart';
import 'location_state.dart';

class LocationBloc extends Bloc<LocationEvent, LocationState> {
  final LocationRepository _repository;
  final PreferencesService _prefs;

  LocationBloc({
    required LocationRepository repository,
    required PreferencesService prefs,
  })  : _repository = repository,
        _prefs = prefs,
        super(const LocationInitial()) {
    on<LoadLocationAndAddresses>(_onLoadLocationAndAddresses);
    on<DetectGpsLocation>(_onDetectGpsLocation);
    on<SelectDeliveryAddress>(_onSelectDeliveryAddress);
    on<SaveNewAddress>(_onSaveNewAddress);
    on<DeleteSavedAddress>(_onDeleteSavedAddress);
    on<SetDefaultDeliveryAddress>(_onSetDefaultDeliveryAddress);
    on<ManualAddressSelected>(_onManualAddressSelected);
  }

  Future<void> _onLoadLocationAndAddresses(
    LoadLocationAndAddresses event,
    Emitter<LocationState> emit,
  ) async {
    emit(LocationLoading(
      activeAddress: _prefs.getActiveAddress(),
      activeLat: _prefs.getActiveCoordinates()?['lat'],
      activeLng: _prefs.getActiveCoordinates()?['lng'],
    ));

    try {
      final saved = await _repository.getSavedAddresses();
      final active = _prefs.getActiveAddress();
      final coords = _prefs.getActiveCoordinates();

      emit(LocationLoaded(
        activeAddress: active,
        activeLat: coords?['lat'],
        activeLng: coords?['lng'],
        savedAddresses: saved,
      ));
    } catch (e) {
      emit(LocationLoaded(
        activeAddress: _prefs.getActiveAddress(),
        activeLat: _prefs.getActiveCoordinates()?['lat'],
        activeLng: _prefs.getActiveCoordinates()?['lng'],
        savedAddresses: const [],
        statusMessage: 'Loaded from local preferences',
      ));
    }
  }

  Future<void> _onDetectGpsLocation(
    DetectGpsLocation event,
    Emitter<LocationState> emit,
  ) async {
    final currentState = state;
    emit(LocationLoaded(
      activeAddress: currentState.activeAddress,
      activeLat: currentState.activeLat,
      activeLng: currentState.activeLng,
      savedAddresses: currentState.savedAddresses,
      isGpsDetecting: true,
    ));

    try {
      final location = await _repository.getCurrentGpsLocation();

      await _prefs.setActiveAddress(location.formattedAddress);
      if (location.latitude != null && location.longitude != null) {
        await _prefs.setActiveCoordinates(
            location.latitude!, location.longitude!);
      }

      final saved = await _repository.getSavedAddresses();

      emit(LocationLoaded(
        activeAddress: location.formattedAddress,
        activeLat: location.latitude,
        activeLng: location.longitude,
        savedAddresses: saved,
        isGpsDetecting: false,
        statusMessage: 'Location detected successfully',
      ));
    } on PlatformException catch (e) {
      if (e.code == 'PERMISSION_DENIED') {
        emit(LocationPermissionDenied(
          message: 'Location permission was denied. Enter address manually.',
          activeAddress: currentState.activeAddress,
          activeLat: currentState.activeLat,
          activeLng: currentState.activeLng,
          savedAddresses: currentState.savedAddresses,
        ));
      } else if (e.code == 'GPS_DISABLED') {
        emit(LocationGpsDisabled(
          message: 'GPS location service is disabled on device.',
          activeAddress: currentState.activeAddress,
          activeLat: currentState.activeLat,
          activeLng: currentState.activeLng,
          savedAddresses: currentState.savedAddresses,
        ));
      } else {
        emit(LocationError(
          message: e.message ?? 'Failed to get GPS location.',
          activeAddress: currentState.activeAddress,
          activeLat: currentState.activeLat,
          activeLng: currentState.activeLng,
          savedAddresses: currentState.savedAddresses,
        ));
      }
    } catch (e) {
      emit(LocationError(
        message: 'Could not obtain location: $e',
        activeAddress: currentState.activeAddress,
        activeLat: currentState.activeLat,
        activeLng: currentState.activeLng,
        savedAddresses: currentState.savedAddresses,
      ));
    }
  }

  Future<void> _onSelectDeliveryAddress(
    SelectDeliveryAddress event,
    Emitter<LocationState> emit,
  ) async {
    final addr = event.address;
    await _prefs.setActiveAddress(addr.formattedAddress);
    if (addr.latitude != null && addr.longitude != null) {
      await _prefs.setActiveCoordinates(addr.latitude!, addr.longitude!);
    }

    emit(LocationLoaded(
      activeAddress: addr.formattedAddress,
      activeLat: addr.latitude,
      activeLng: addr.longitude,
      savedAddresses: state.savedAddresses,
      statusMessage: 'Delivering to ${addr.displayTitle}',
    ));
  }

  Future<void> _onSaveNewAddress(
    SaveNewAddress event,
    Emitter<LocationState> emit,
  ) async {
    emit(LocationLoading(
      activeAddress: state.activeAddress,
      activeLat: state.activeLat,
      activeLng: state.activeLng,
      savedAddresses: state.savedAddresses,
    ));

    try {
      final savedAddress = await _repository.saveAddress(event.address);
      final updatedList = await _repository.getSavedAddresses();

      await _prefs.setActiveAddress(savedAddress.formattedAddress);
      if (savedAddress.latitude != null && savedAddress.longitude != null) {
        await _prefs.setActiveCoordinates(
            savedAddress.latitude!, savedAddress.longitude!);
      }

      emit(LocationLoaded(
        activeAddress: savedAddress.formattedAddress,
        activeLat: savedAddress.latitude,
        activeLng: savedAddress.longitude,
        savedAddresses: updatedList,
        statusMessage: 'Address saved successfully',
      ));
    } catch (e) {
      emit(LocationError(
        message: 'Failed to save address: $e',
        activeAddress: state.activeAddress,
        activeLat: state.activeLat,
        activeLng: state.activeLng,
        savedAddresses: state.savedAddresses,
      ));
    }
  }

  Future<void> _onDeleteSavedAddress(
    DeleteSavedAddress event,
    Emitter<LocationState> emit,
  ) async {
    try {
      await _repository.deleteAddress(event.id);
      final updated = await _repository.getSavedAddresses();

      emit(LocationLoaded(
        activeAddress: state.activeAddress,
        activeLat: state.activeLat,
        activeLng: state.activeLng,
        savedAddresses: updated,
      ));
    } catch (e) {
      emit(LocationError(
        message: 'Failed to delete address: $e',
        activeAddress: state.activeAddress,
        activeLat: state.activeLat,
        activeLng: state.activeLng,
        savedAddresses: state.savedAddresses,
      ));
    }
  }

  Future<void> _onSetDefaultDeliveryAddress(
    SetDefaultDeliveryAddress event,
    Emitter<LocationState> emit,
  ) async {
    try {
      await _repository.setDefaultAddress(event.id);
      final updated = await _repository.getSavedAddresses();
      final defaultAddr = updated.firstWhere(
        (a) => a.id == event.id,
        orElse: () => updated.first,
      );

      await _prefs.setActiveAddress(defaultAddr.formattedAddress);
      if (defaultAddr.latitude != null && defaultAddr.longitude != null) {
        await _prefs.setActiveCoordinates(
            defaultAddr.latitude!, defaultAddr.longitude!);
      }

      emit(LocationLoaded(
        activeAddress: defaultAddr.formattedAddress,
        activeLat: defaultAddr.latitude,
        activeLng: defaultAddr.longitude,
        savedAddresses: updated,
        statusMessage: 'Default address updated',
      ));
    } catch (e) {
      emit(LocationError(
        message: 'Failed to set default address: $e',
        activeAddress: state.activeAddress,
        activeLat: state.activeLat,
        activeLng: state.activeLng,
        savedAddresses: state.savedAddresses,
      ));
    }
  }

  Future<void> _onManualAddressSelected(
    ManualAddressSelected event,
    Emitter<LocationState> emit,
  ) async {
    await _prefs.setActiveAddress(event.address);
    if (event.latitude != null && event.longitude != null) {
      await _prefs.setActiveCoordinates(event.latitude!, event.longitude!);
    }

    emit(LocationLoaded(
      activeAddress: event.address,
      activeLat: event.latitude,
      activeLng: event.longitude,
      savedAddresses: state.savedAddresses,
      statusMessage: 'Manual location set',
    ));
  }
}

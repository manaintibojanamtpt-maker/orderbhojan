import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../../core/config/environment_config.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/preferences_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/widgets/bhojan_button.dart';
import '../../../location/domain/models/delivery_location.dart';
import '../../../location/domain/repositories/location_repository.dart';

/// Location confirmation sheet backed by real GPS & backend geocoding.
/// Interactive map tile rendering is intentionally omitted until a map SDK
/// (e.g. google_maps_flutter or flutter_map) is configured in pubspec.yaml.
class MapPinPickerSheet extends StatefulWidget {
  final ValueChanged<String> onLocationConfirmed;

  const MapPinPickerSheet({super.key, required this.onLocationConfirmed});

  static Future<void> show(
    BuildContext context, {
    required ValueChanged<String> onLocationConfirmed,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) =>
          MapPinPickerSheet(onLocationConfirmed: onLocationConfirmed),
    );
  }

  @override
  State<MapPinPickerSheet> createState() => _MapPinPickerSheetState();
}

class _MapPinPickerSheetState extends State<MapPinPickerSheet> {
  double? _lat;
  double? _lng;
  String _selectedTag = 'Home';
  bool _isDetecting = false;
  bool _isSearching = false;
  String? _statusMessage;
  List<DeliveryLocation> _candidates = [];
  GoogleMapController? _mapController;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _flatController = TextEditingController();
  final TextEditingController _landmarkController = TextEditingController();
  late final TextEditingController _areaController;

  @override
  void initState() {
    super.initState();
    final prefs = sl<PreferencesService>();
    final activeCoords = prefs.getActiveCoordinates();
    if (activeCoords != null &&
        PreferencesService.isValidCoordinatePair(
            activeCoords['lat'], activeCoords['lng'])) {
      _lat = activeCoords['lat'];
      _lng = activeCoords['lng'];
    }
    final activeAddr = prefs.getActiveAddress();
    _areaController = TextEditingController(text: activeAddr);
  }

  @override
  void dispose() {
    _mapController?.dispose();
    _searchController.dispose();
    _flatController.dispose();
    _landmarkController.dispose();
    _areaController.dispose();
    super.dispose();
  }

  Future<void> _detectCurrentGps() async {
    setState(() {
      _isDetecting = true;
      _statusMessage = null;
    });
    try {
      final loc = await sl<LocationRepository>().getCurrentGpsLocation();
      if (!mounted) return;
      setState(() {
        _lat = loc.latitude;
        _lng = loc.longitude;
        _areaController.text = loc.formattedAddress;
        _candidates = [];
        _statusMessage = 'GPS fix verified';
      });
      if (loc.latitude != null && loc.longitude != null) {
        await _mapController?.animateCamera(
          CameraUpdate.newLatLngZoom(
            LatLng(loc.latitude!, loc.longitude!),
            16,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage =
            'Could not obtain GPS fix. Search your locality below.';
      });
    } finally {
      if (mounted) setState(() => _isDetecting = false);
    }
  }

  Future<void> _searchGeocode() async {
    final query = _searchController.text.trim();
    if (query.length < 3) return;
    setState(() {
      _isSearching = true;
      _statusMessage = null;
    });
    try {
      final results = await sl<LocationRepository>().searchLocations(query);
      if (!mounted) return;
      setState(() {
        _candidates = results;
        if (results.isEmpty) {
          _statusMessage = 'No matching locations found. Try adding city/PIN.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Geocoding lookup failed. Please retry.';
      });
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  Future<void> _saveAddress() async {
    final flat = _flatController.text.trim();
    final landmark = _landmarkController.text.trim();
    final area = _areaController.text.trim();

    if (area.isEmpty && flat.isEmpty) {
      setState(() {
        _statusMessage = 'Please detect GPS or search and select a locality.';
      });
      return;
    }

    final parts = [
      if (flat.isNotEmpty) flat,
      if (landmark.isNotEmpty) 'Near $landmark',
      if (area.isNotEmpty) area,
    ];
    final fullAddress = parts.join(', ');
    final prefs = sl<PreferencesService>();
    final hasValidCoords = PreferencesService.isValidCoordinatePair(_lat, _lng);

    await prefs.setActiveLocation(
      address: fullAddress,
      lat: hasValidCoords ? _lat : null,
      lng: hasValidCoords ? _lng : null,
    );

    await prefs.addSavedAddress({
      'title': '$_selectedTag: ${flat.isNotEmpty ? flat : area}',
      'address': fullAddress,
      'tag': _selectedTag,
      if (hasValidCoords) 'lat': _lat.toString(),
      if (hasValidCoords) 'lng': _lng.toString(),
    });

    if (mounted) {
      widget.onLocationConfirmed(fullAddress);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final hasCoords = PreferencesService.isValidCoordinatePair(_lat, _lng);

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: BhojanColors.scaffoldBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: BhojanColors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Confirm Delivery Location',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: BhojanColors.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _searchGeocode(),
                      decoration: InputDecoration(
                        hintText: 'Search area, street, city or PIN...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        filled: true,
                        fillColor: BhojanColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _isSearching ? null : _searchGeocode,
                    icon: _isSearching
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.arrow_forward),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _isDetecting ? null : _detectCurrentGps,
                icon: _isDetecting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location, size: 18),
                label: Text(_isDetecting
                    ? 'Acquiring GPS...'
                    : 'Use Current GPS Location'),
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _statusMessage!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: BhojanColors.onSurfaceVariant,
                  ),
                ),
              ],
              if (_candidates.isNotEmpty) ...[
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.separated(
                    itemCount: _candidates.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final c = _candidates[idx];
                      return ListTile(
                        leading: const Icon(Icons.location_on_outlined),
                        title: Text(c.formattedAddress, maxLines: 2),
                        subtitle: Text(
                            '${c.latitude?.toStringAsFixed(5) ?? "—"}, ${c.longitude?.toStringAsFixed(5) ?? "—"}'),
                        onTap: () {
                          setState(() {
                            _lat = c.latitude;
                            _lng = c.longitude;
                            _areaController.text = c.formattedAddress;
                            _candidates = [];
                            _statusMessage = 'Location selected';
                          });
                        },
                      );
                    },
                  ),
                ),
              ] else ...[
                const SizedBox(height: 10),
                if (EnvironmentConfig.googleMapsFlutterEnabled && hasCoords) ...[
                  SizedBox(
                    height: 180,
                    child: ClipRRect(
                      borderRadius: BhojanDimens.roundedCard,
                      child: GoogleMap(
                        initialCameraPosition: CameraPosition(
                          target: LatLng(_lat!, _lng!),
                          zoom: 16,
                        ),
                        myLocationEnabled: true,
                        myLocationButtonEnabled: false,
                        zoomControlsEnabled: true,
                        onMapCreated: (c) => _mapController = c,
                        markers: {
                          Marker(
                            markerId: const MarkerId('delivery_pin'),
                            position: LatLng(_lat!, _lng!),
                            draggable: true,
                            onDragEnd: (pos) async {
                              setState(() {
                                _lat = pos.latitude;
                                _lng = pos.longitude;
                                _statusMessage = 'Updating address for pin...';
                              });
                              try {
                                final addr = await sl<LocationRepository>()
                                    .reverseGeocode(
                                        lat: pos.latitude, lng: pos.longitude);
                                if (!mounted) return;
                                setState(() {
                                  _areaController.text = addr;
                                  _statusMessage = 'Pin updated';
                                });
                              } catch (_) {
                                if (!mounted) return;
                                setState(() => _statusMessage = 'Pin updated');
                              }
                            },
                          ),
                        },
                        onTap: (pos) async {
                          setState(() {
                            _lat = pos.latitude;
                            _lng = pos.longitude;
                            _statusMessage = 'Updating address for pin...';
                          });
                          try {
                            final addr = await sl<LocationRepository>()
                                .reverseGeocode(
                                    lat: pos.latitude, lng: pos.longitude);
                            if (!mounted) return;
                            setState(() {
                              _areaController.text = addr;
                              _statusMessage = 'Pin updated';
                            });
                          } catch (_) {
                            if (!mounted) return;
                            setState(() => _statusMessage = 'Pin updated');
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: BhojanColors.surface,
                    borderRadius: BhojanDimens.roundedCard,
                    border: Border.all(color: BhojanColors.outline),
                  ),
                  child: Text(
                    hasCoords
                        ? 'Verified coordinates: ${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)}'
                        : 'No verified coordinates yet (delivery requires GPS or geocoded selection).',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: hasCoords
                          ? BhojanColors.vegGreen
                          : BhojanColors.terracotta,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _flatController,
                  decoration: const InputDecoration(
                    labelText: 'Flat / House / Building',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _landmarkController,
                  decoration: const InputDecoration(
                    labelText: 'Street / Landmark',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _areaController,
                  decoration: const InputDecoration(
                    labelText: 'Area / Locality / City',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: ['Home', 'Work', 'Other']
                      .map((tag) => ChoiceChip(
                            label: Text(tag),
                            selected: _selectedTag == tag,
                            onSelected: (_) =>
                                setState(() => _selectedTag = tag),
                          ))
                      .toList(),
                ),
                const Spacer(),
                BhojanButton(
                  label: 'Confirm Location',
                  onPressed: _saveAddress,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

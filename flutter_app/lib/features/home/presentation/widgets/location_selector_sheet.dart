import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/preferences_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/widgets/bhojan_button.dart';
import '../../../location/domain/models/delivery_location.dart';
import '../../../location/domain/repositories/location_repository.dart';
import 'map_pin_picker_sheet.dart';

enum _LocationStep { list, detecting, enterDetails }

class LocationSelectorSheet extends StatefulWidget {
  final String currentAddress;
  final ValueChanged<String> onAddressSelected;

  const LocationSelectorSheet({
    super.key,
    required this.currentAddress,
    required this.onAddressSelected,
  });

  static Future<void> show(
    BuildContext context, {
    required String currentAddress,
    required ValueChanged<String> onAddressSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: BhojanColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BhojanDimens.roundedSheet,
      ),
      builder: (context) => LocationSelectorSheet(
        currentAddress: currentAddress,
        onAddressSelected: onAddressSelected,
      ),
    );
  }

  @override
  State<LocationSelectorSheet> createState() => _LocationSelectorSheetState();
}

class _LocationSelectorSheetState extends State<LocationSelectorSheet> {
  static const MethodChannel _platformChannel =
      MethodChannel('com.bhojanos.customer/platform');

  _LocationStep _step = _LocationStep.list;
  late String _selected;
  double? _activeLat;
  double? _activeLng;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _flatController = TextEditingController();
  final TextEditingController _streetController = TextEditingController();
  final TextEditingController _areaController = TextEditingController();
  final TextEditingController _instructionsController = TextEditingController();
  String _addressTag = 'Home';
  String _searchQuery = '';

  List<Map<String, String>> _addresses = [];

  @override
  void initState() {
    super.initState();
    _selected = widget.currentAddress;
    final activeCoords = sl<PreferencesService>().getActiveCoordinates();
    _activeLat = activeCoords?['lat'];
    _activeLng = activeCoords?['lng'];
    _loadSavedAddresses();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _flatController.dispose();
    _streetController.dispose();
    _areaController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedAddresses() async {
    List<Map<String, String>> list = [];
    try {
      final repo = sl<LocationRepository>();
      final saved = await repo.getSavedAddresses();
      list = saved.map((s) => {
        'id': s.id,
        'tag': s.label.displayName,
        'title': s.displayTitle,
        'address': s.formattedAddress,
        if (s.latitude != null) 'lat': s.latitude.toString(),
        if (s.longitude != null) 'lng': s.longitude.toString(),
        'isDefault': s.isDefault ? 'true' : 'false',
        if (s.deliveryInstructions != null)
          'instructions': s.deliveryInstructions!,
      }).toList();
    } catch (_) {
      try {
        final prefs = sl<PreferencesService>();
        list = List<Map<String, String>>.from(prefs.getSavedAddresses());
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _addresses = list;
      });
    }
  }

  void _startGpsDetection() async {
    setState(() {
      _step = _LocationStep.detecting;
    });

    try {
      final repo = sl<LocationRepository>();
      final location = await repo.getCurrentGpsLocation();
      _activeLat = location.latitude;
      _activeLng = location.longitude;

      if (!mounted) return;
      setState(() {
        _areaController.text = location.formattedAddress;
        _step = _LocationStep.enterDetails;
      });
      return;
    } on PlatformException catch (e) {
      debugPrint('[LocationSelector] GPS detection platform exception: ${e.code} - ${e.message}');
      if (!mounted) return;
      setState(() {
        _step = _LocationStep.list;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.code == 'PERMISSION_PERMANENTLY_DENIED'
                ? 'Location permission permanently denied. Open Settings or enter address manually.'
                : e.code == 'PERMISSION_DENIED'
                    ? 'Location permission denied. Please enter address manually.'
                    : e.code == 'GPS_DISABLED'
                        ? 'Location services are off. Turn on GPS or enter address manually.'
                        : 'GPS is unavailable. Please enter address manually.',
          ),
          action: e.code == 'PERMISSION_PERMANENTLY_DENIED'
              ? SnackBarAction(
                  label: 'Settings',
                  textColor: Colors.white,
                  onPressed: () {
                    const MethodChannel('com.bhojanos.customer/platform')
                        .invokeMethod('openAppSettings');
                  },
                )
              : null,
          backgroundColor: BhojanColors.terracotta,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    } catch (e) {
      debugPrint('[LocationSelector] GPS detection note: $e');
    }

    if (!mounted) return;
    setState(() {
      _step = _LocationStep.enterDetails;
    });
  }

  void _saveDetailedAddress() async {
    final flat = _flatController.text.trim();
    final street = _streetController.text.trim();
    final area = _areaController.text.trim();
    final instructions = _instructionsController.text.trim();

    if (flat.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your Flat / House / Floor number'),
          backgroundColor: BhojanColors.terracotta,
        ),
      );
      return;
    }

    if (street.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your Street / Landmark'),
          backgroundColor: BhojanColors.terracotta,
        ),
      );
      return;
    }

    final fullAddress = area.isNotEmpty ? '$flat, $street, $area' : '$flat, $street';
    double? resolvedLat = _activeLat;
    double? resolvedLng = _activeLng;

    final repo = sl<LocationRepository>();
    if (!PreferencesService.isValidCoordinatePair(resolvedLat, resolvedLng)) {
      try {
        final query = area.isNotEmpty ? '$street, $area' : fullAddress;
        final matches = await repo.searchLocations(query);
        if (matches.length == 1 &&
            PreferencesService.isValidCoordinatePair(
                matches.first.latitude, matches.first.longitude)) {
          resolvedLat = matches.first.latitude;
          resolvedLng = matches.first.longitude;
        }
      } catch (e) {
        debugPrint('[LocationSelector] Manual geocode lookup notice: $e');
      }
    }

    await sl<PreferencesService>().setActiveLocation(
      address: fullAddress,
      lat: resolvedLat,
      lng: resolvedLng,
    );

    try {
      final newAddr = SavedAddress(
        id: '',
        label: AddressLabelExtension.fromString(_addressTag),
        flat: flat,
        street: street,
        area: area.isNotEmpty ? area : null,
        latitude: resolvedLat,
        longitude: resolvedLng,
        isDefault: true,
        deliveryInstructions: instructions.isNotEmpty ? instructions : null,
      );
      await repo.saveAddress(newAddr);
    } catch (e) {
      debugPrint('[LocationSelector] saveAddress notice: $e');
    }

    widget.onAddressSelected(fullAddress);
    if (!mounted) return;
    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Delivering to: $fullAddress'),
        backgroundColor: BhojanColors.primary,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _confirmDeleteAddress(String id, String label) async {
    if (id.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Saved Address?'),
        content: Text('Remove "$label" from your saved delivery addresses?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: BhojanColors.terracotta),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _deleteAddress(id);
    }
  }

  Future<void> _deleteAddress(String id) async {
    if (id.isEmpty) return;
    try {
      await sl<LocationRepository>().deleteAddress(id);
      await _loadSavedAddresses();
    } catch (e) {
      debugPrint('[LocationSelector] deleteAddress error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final maxSheetHeight = (screenHeight - viewInsetsBottom) * 0.9;

    return SafeArea(
      top: false,
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.only(
          left: BhojanDimens.space20,
          right: BhojanDimens.space20,
          top: BhojanDimens.space12,
          bottom: viewInsetsBottom + BhojanDimens.space16,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: maxSheetHeight > 220 ? maxSheetHeight : 220,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: BhojanColors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: BhojanDimens.space12),

              // Scrollable Step Content
              Flexible(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: _step == _LocationStep.list
                      ? _buildLocationList()
                      : _step == _LocationStep.detecting
                          ? _buildDetectingView()
                          : _buildAddressEntryForm(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLocationList() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header Title
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: BhojanColors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.location_on,
                size: 20,
                color: BhojanColors.primary,
              ),
            ),
            const SizedBox(width: BhojanDimens.space12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Select Delivery Location',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: BhojanColors.onSurface,
                    ),
                  ),
                  Text(
                    'Serviceability depends on each kitchen\'s delivery radius',
                    style: TextStyle(
                      fontSize: 12,
                      color: BhojanColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close,
                  size: 20, color: BhojanColors.onSurfaceVariant),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        const SizedBox(height: BhojanDimens.space16),

        // Real Search Filter Field
        TextField(
          controller: _searchController,
          onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
          decoration: InputDecoration(
            hintText: 'Search saved area, apartment, street...',
            hintStyle: const TextStyle(
              fontSize: 13,
              color: BhojanColors.textMuted,
            ),
            prefixIcon: const Icon(Icons.search,
                size: 20, color: BhojanColors.onSurfaceVariant),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            filled: true,
            fillColor: BhojanColors.surfaceContainerLow,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: BhojanColors.outline, width: 0.8),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: BhojanColors.outline, width: 0.8),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: BhojanColors.primary, width: 1.2),
            ),
          ),
        ),
        const SizedBox(height: BhojanDimens.space16),

        // Use Current GPS Location Tile
        InkWell(
          onTap: _startGpsDetection,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: BhojanColors.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: BhojanColors.outline, width: 0.8),
            ),
            child: const Row(
              children: [
                Icon(Icons.my_location, size: 20, color: BhojanColors.primary),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Use Current GPS Location',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: BhojanColors.primaryDark,
                        ),
                      ),
                      Text(
                        'Detect GPS coordinates & enter flat / house details',
                        style: TextStyle(
                          fontSize: 11,
                          color: BhojanColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right,
                    size: 20, color: BhojanColors.primary),
              ],
            ),
          ),
        ),
        const SizedBox(height: BhojanDimens.space16),

        const Text(
          'SAVED ADDRESSES',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: BhojanColors.onSurfaceVariant,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: BhojanDimens.space8),

        // Saved Addresses List (filtered by search query)
        ..._addresses.where((item) {
          if (_searchQuery.isEmpty) return true;
          final hay = '${item['title'] ?? ''} ${item['tag'] ?? ''} ${item['address'] ?? ''}'.toLowerCase();
          return hay.contains(_searchQuery);
        }).map((item) {
          final itemAddr = item['address'] ?? '';
          final itemTitle = item['title'] ?? '';
          final isSelected = (_selected.isNotEmpty &&
                  (itemAddr == _selected || itemTitle == _selected)) ||
              (_selected.isEmpty && item['isDefault'] == 'true');
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: isSelected
                  ? BhojanColors.surfaceContainerLow
                  : BhojanColors.surface,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? BhojanColors.primary : BhojanColors.outline,
                    width: isSelected ? 1.4 : 0.8,
                  ),
                ),
                child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? BhojanColors.primary
                      : BhojanColors.surfaceContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  item['tag'] == 'Home'
                      ? Icons.home
                      : item['tag'] == 'Work'
                          ? Icons.work
                          : Icons.location_on,
                  size: 18,
                  color:
                      isSelected ? Colors.white : BhojanColors.onSurfaceVariant,
                ),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      item['title'] ?? item['tag'] ?? 'Address',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: BhojanColors.onSurface,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (item['eta'] != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: BhojanColors.primaryContainer,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        item['eta']!,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: BhojanColors.primaryDark,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  item['address'] ?? '',
                  style: const TextStyle(
                    fontSize: 12,
                    color: BhojanColors.onSurfaceVariant,
                    height: 1.3,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (item['id'] != null && item['id']!.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          size: 18, color: BhojanColors.textMuted),
                      tooltip: 'Delete saved address',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => _confirmDeleteAddress(
                        item['id']!,
                        item['title'] ?? item['tag'] ?? 'Saved Address',
                      ),
                    ),
                  const SizedBox(width: 6),
                  Icon(
                    isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: isSelected
                        ? BhojanColors.primary
                        : BhojanColors.outlineVariant,
                    size: 20,
                  ),
                ],
              ),
              onTap: () async {
                final addr = item['address'] ?? item['title']!;
                setState(() => _selected = addr);
                final lat = double.tryParse(item['lat'] ?? '');
                final lng = double.tryParse(item['lng'] ?? '');
                await sl<PreferencesService>().setActiveLocation(
                  address: addr,
                  lat: lat,
                  lng: lng,
                );
                widget.onAddressSelected(addr);
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ),
        ),
      );
    }),

        const SizedBox(height: BhojanDimens.space12),

        // Add New Address Button
        ElevatedButton.icon(
          onPressed: () {
            setState(() {
              _activeLat = null;
              _activeLng = null;
              _step = _LocationStep.enterDetails;
            });
          },
          icon: const Icon(Icons.add_location_alt_outlined, size: 18),
          label: const Text('Add New Address'),
          style: ElevatedButton.styleFrom(
            backgroundColor: BhojanColors.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
        const SizedBox(height: BhojanDimens.space8),

        // Pin on Map Button
        OutlinedButton.icon(
          onPressed: () {
            Navigator.pop(context);
            MapPinPickerSheet.show(
              context,
              onLocationConfirmed: widget.onAddressSelected,
            );
          },
          icon: const Icon(Icons.map_outlined, size: 18),
          label: const Text('Choose on Interactive Map'),
          style: OutlinedButton.styleFrom(
            foregroundColor: BhojanColors.primary,
            side: const BorderSide(color: BhojanColors.outline, width: 1.0),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ],
    );
  }

  Widget _buildDetectingView() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: BhojanColors.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: const CircularProgressIndicator(
              strokeWidth: 3,
              valueColor: AlwaysStoppedAnimation<Color>(BhojanColors.primary),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Detecting your location...',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: BhojanColors.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Acquiring high-accuracy GPS coordinates & locality',
            style: TextStyle(
              fontSize: 12,
              color: BhojanColors.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildAddressEntryForm() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header with Back Button
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, size: 20),
              onPressed: () => setState(() => _step = _LocationStep.list),
            ),
            const SizedBox(width: 4),
            const Expanded(
              child: Text(
                'Enter Complete Address',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: BhojanColors.onSurface,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close,
                  size: 20, color: BhojanColors.onSurfaceVariant),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Verified Location Banner
        if (_areaController.text.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: BhojanColors.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: BhojanColors.outline, width: 0.8),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle,
                    color: BhojanColors.vegGreen, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _activeLat != null
                        ? 'GPS Verified: ${_areaController.text}'
                        : 'Area: ${_areaController.text}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: BhojanColors.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Flat / House / Floor
        TextField(
          controller: _flatController,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Flat / House / Floor / Building *',
            hintText: 'e.g. Flat 402, Block B, Palm Heights',
            labelStyle: const TextStyle(
                fontSize: 13, color: BhojanColors.onSurfaceVariant),
            hintStyle:
                const TextStyle(fontSize: 12, color: BhojanColors.textMuted),
            prefixIcon: const Icon(Icons.apartment,
                size: 20, color: BhojanColors.primary),
            filled: true,
            fillColor: BhojanColors.surfaceContainerLow,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: BhojanColors.outline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: BhojanColors.outline),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  const BorderSide(color: BhojanColors.primary, width: 1.5),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),

        // Street / Landmark
        TextField(
          controller: _streetController,
          decoration: InputDecoration(
            labelText: 'Street / Road / Landmark *',
            hintText: 'e.g. North Main Road, Near D-Mart',
            labelStyle: const TextStyle(
                fontSize: 13, color: BhojanColors.onSurfaceVariant),
            hintStyle:
                const TextStyle(fontSize: 12, color: BhojanColors.textMuted),
            prefixIcon: const Icon(Icons.add_road,
                size: 20, color: BhojanColors.primary),
            filled: true,
            fillColor: BhojanColors.surfaceContainerLow,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: BhojanColors.outline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: BhojanColors.outline),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  const BorderSide(color: BhojanColors.primary, width: 1.5),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),

        // Area / City
        TextField(
          controller: _areaController,
          decoration: InputDecoration(
            labelText: 'Area / Locality / City',
            labelStyle: const TextStyle(
                fontSize: 13, color: BhojanColors.onSurfaceVariant),
            prefixIcon: const Icon(Icons.location_city,
                size: 20, color: BhojanColors.primary),
            filled: true,
            fillColor: BhojanColors.surfaceContainerLow,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: BhojanColors.outline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: BhojanColors.outline),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),

        // Delivery Instructions
        TextField(
          controller: _instructionsController,
          decoration: InputDecoration(
            labelText: 'Delivery Instructions (Optional)',
            hintText: 'e.g. Call upon arrival, leave with security',
            labelStyle: const TextStyle(
                fontSize: 13, color: BhojanColors.onSurfaceVariant),
            hintStyle:
                const TextStyle(fontSize: 12, color: BhojanColors.textMuted),
            prefixIcon: const Icon(Icons.notes,
                size: 20, color: BhojanColors.primary),
            filled: true,
            fillColor: BhojanColors.surfaceContainerLow,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: BhojanColors.outline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: BhojanColors.outline),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 16),

        // Address Tag Chips
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Save as:',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: BhojanColors.onSurface,
              ),
            ),
            _buildTagChip('Home', Icons.home),
            _buildTagChip('Work', Icons.work),
            _buildTagChip('Other', Icons.location_on),
          ],
        ),
        const SizedBox(height: 24),

        // Save & Deliver Button
        BhojanButton(
          label: 'Save Address & Deliver Here',
          onPressed: _saveDetailedAddress,
        ),
      ],
    );
  }

  Widget _buildTagChip(String label, IconData icon) {
    final isSelected = _addressTag == label;
    return InkWell(
      onTap: () => setState(() => _addressTag = label),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? BhojanColors.primary : BhojanColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? BhojanColors.primary : BhojanColors.outline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : BhojanColors.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? Colors.white : BhojanColors.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

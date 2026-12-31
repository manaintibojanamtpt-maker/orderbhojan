import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../../../app/routes/app_router.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/preferences_service.dart'
    show PreferencesService, GuestCheckoutAttemptEvent, shouldClearGuestCheckoutAttemptId;
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/widgets/bhojan_button.dart';
import '../../../../core/widgets/veg_badge.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_event.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../../cart/presentation/bloc/cart_bloc.dart';
import '../../../cart/presentation/bloc/cart_event.dart';
import '../../../cart/presentation/bloc/cart_state.dart';
import '../../../kitchen/data/repositories/kitchen_repository.dart';
import '../../../home/presentation/widgets/location_selector_sheet.dart';
import '../../../kitchen/domain/entities/kitchen.dart';
import '../../../orders/domain/entities/customer_order.dart';
import '../../../orders/domain/repositories/orders_repository.dart';
import '../../../orders/presentation/bloc/orders_bloc.dart';
import '../../domain/checkout_quote_coordinator.dart';
import '../../../orders/presentation/bloc/orders_event.dart';
import '../../domain/delivery_schedule_helper.dart';
import '../widgets/delivery_slot_picker_sheet.dart';
import '../widgets/compact_checkout_footer.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _platformChannel =
      MethodChannel('com.bhojanos.customer/platform');
  Completer<void>? _cashfreeReturnCompleter;

  String _selectedPayment = 'upi';
  String _selectedDeliveryType = 'asap';
  String _selectedSlotString = DeliveryScheduleHelper.asapSlotDefault;
  List<String> _serverDeliverySlots = [];
  bool _isStoreOpenFromBackend = true;
  String? _storeClosedMessage;

  bool get _isAsapSelected => DeliveryScheduleHelper.isAsapSlot(_selectedSlotString);
  int _deliveryTip = 0;
  bool _isPlacingOrder = false;
  String _selectedAddress = '';
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  List<String>? _serverPaymentMethods;
  // Guest checkout attempt lifecycle. The attempt ID is persisted per device
  // and cleared only when /checkout/place returns a confirmed successful
  // response AND the canonical order has been persisted locally. Until then
  // the request is unresolved: a network failure, timeout or ambiguous
  // response keeps the ID for safe retry, and an abandoned checkout keeps it
  // too, because the server may already have created the order.
  bool _guestCheckoutInFlight = false;
  bool _guestCheckoutConfirmed = false;
  // Guard against repeated taps dispatching duplicate local persistence
  // operations for the same canonical order.
  String? _placingOrderId;
  Kitchen? _currentKitchen;
  // Authoritative backend quote from /prepare (used if available)
  final CheckoutQuoteCoordinator _quoteCoordinator = CheckoutQuoteCoordinator();
  Map<String, dynamic>? _serverQuote;
  bool _isCheckingServiceability = false;
  bool _isQuoteExpired = false;
  bool _isRefreshingQuote = false;
  bool _isOutOfDeliveryZoneFromBackend = false;
  String? _quoteError;
  Timer? _serviceabilityDebounce;
  Timer? _quoteDebounce;

  CheckoutQuoteFingerprint _currentFingerprint(CartState cartState) {
    final coords = sl<PreferencesService>().getActiveCoordinates();
    return CheckoutQuoteFingerprint.fromInputs(
      kitchenId: cartState.kitchenId,
      items: cartState.items,
      orderType: 'delivery',
      deliveryType: _selectedDeliveryType,
      address: _selectedAddress,
      lat: coords?['lat'],
      lng: coords?['lng'],
      promoCode: cartState.promoCode,
    );
  }

  void _scheduleDebouncedServiceability() {
    _serviceabilityDebounce?.cancel();
    _serviceabilityDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _checkLiveServiceability();
    });
  }

  void _scheduleDebouncedQuoteRefresh() {
    _quoteDebounce?.cancel();
    _quoteDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _refreshQuote();
    });
  }

  bool get isQuoteStale {
    if (_isQuoteExpired) return true;
    if (_serverQuote == null) return true;
    final expiresAtStr = _serverQuote!['expiresAt'] as String?;
    if (expiresAtStr == null) return false;
    final expiresAt = DateTime.tryParse(expiresAtStr);
    if (expiresAt == null) return false;
    return DateTime.now().toUtc().isAfter(expiresAt);
  }

  Map<String, dynamic>? _extractQuote(dynamic data) {
    if (data is Map) {
      if (data['value'] is Map && (data['value'] as Map)['quote'] is Map) {
        return Map<String, dynamic>.from((data['value'] as Map)['quote'] as Map);
      }
      if (data['data'] is Map && (data['data'] as Map)['quote'] is Map) {
        return Map<String, dynamic>.from((data['data'] as Map)['quote'] as Map);
      }
      if (data['quote'] is Map) {
        return Map<String, dynamic>.from(data['quote'] as Map);
      }
    }
    return null;
  }

  List<String>? _extractPaymentMethods(dynamic data) {
    if (data is Map) {
      dynamic list;
      if (data['value'] is Map && (data['value'] as Map)['paymentMethods'] is List) {
        list = (data['value'] as Map)['paymentMethods'];
      } else if (data['data'] is Map && (data['data'] as Map)['paymentMethods'] is List) {
        list = (data['data'] as Map)['paymentMethods'];
      } else if (data['paymentMethods'] is List) {
        list = data['paymentMethods'];
      }
      if (list is List) {
        return list.map((e) => e.toString().toLowerCase()).toList();
      }
    }
    return null;
  }

  void _extractScheduling(dynamic data) {
    if (data is Map) {
      dynamic val;
      if (data['value'] is Map) {
        val = data['value'];
      } else if (data['data'] is Map) {
        val = data['data'];
      } else {
        val = data;
      }
      if (val is Map && val['scheduling'] is Map) {
        final sched = Map<String, dynamic>.from(val['scheduling'] as Map);
        final bool open = sched['isStoreOpen'] as bool? ?? true;
        final slots = (sched['deliverySlots'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            [];
        final closedMsg = sched['closedMessage'] as String?;
        if (mounted) {
          setState(() {
            _isStoreOpenFromBackend = open;
            _storeClosedMessage = closedMsg;
            _serverDeliverySlots = slots;
            if (!open || !slots.any(DeliveryScheduleHelper.isAsapSlot)) {
              _selectedDeliveryType = 'scheduled';
              final validScheduled = slots
                  .where((s) => !DeliveryScheduleHelper.isAsapSlot(s))
                  .toList();
              if (validScheduled.isNotEmpty &&
                  (DeliveryScheduleHelper.isAsapSlot(_selectedSlotString) ||
                      !slots.contains(_selectedSlotString))) {
                _selectedSlotString = validScheduled.first;
              }
            }
          });
        }
      }
    }
  }

  Future<void> _refreshQuote() async {
    final cartState = context.read<CartBloc>().state;
    final kitchenId = (_currentKitchen?.id ?? cartState.kitchenId ?? '').trim();
    if (kitchenId.isEmpty || cartState.isEmpty) return;

    final requestId = _quoteCoordinator.beginRequest();
    final requestFp = _currentFingerprint(cartState);
    final stopwatch = Stopwatch()..start();
    setState(() {
      _isRefreshingQuote = true;
      _quoteError = null;
      _isOutOfDeliveryZoneFromBackend = false;
    });
    try {
      final coords = sl<PreferencesService>().getActiveCoordinates();
      final double? customerLat = coords?['lat'];
      final double? customerLng = coords?['lng'];

      if (customerLat == null ||
          customerLng == null ||
          (customerLat == 0.0 && customerLng == 0.0)) {
        const msg =
            'Select a delivery address with location to calculate delivery fee.';
        _quoteCoordinator.recordFailure(requestId, msg);
        if (mounted && requestId == _quoteCoordinator.latestRequestId) {
          setState(() {
            _serverQuote = null;
            _quoteError = msg;
          });
        }
        return;
      }

      final dio = sl<Dio>();
      final response = await dio.post(
        '/api/marketplace/checkout/prepare',
        data: {
          'restaurantId': kitchenId,
          'orderType': 'delivery',
          'deliveryType': _selectedDeliveryType,
          'deliveryTimeSlot': _selectedSlotString,
          if (_selectedDeliveryType == 'scheduled')
            'scheduledFor':
                DeliveryScheduleHelper.parseSlotToUtcIso(_selectedSlotString),
          if (cartState.promoCode != null && cartState.promoCode!.isNotEmpty)
            'couponCode': cartState.promoCode,
          'deliveryAddress': {
            'lat': customerLat,
            'lng': customerLng,
          },
          'lines': cartState.items
              .map((item) => {'itemId': item.dishId, 'quantity': item.quantity})
              .toList(),
        },
        options: Options(receiveTimeout: const Duration(seconds: 15)),
      );
      stopwatch.stop();
      if (!mounted) return;
      if (response.statusCode == 200 && response.data is Map) {
        final q = _extractQuote(response.data);
        final methods = _extractPaymentMethods(response.data);
        _extractScheduling(response.data);
        if (methods != null && methods.isNotEmpty) {
          setState(() {
            _serverPaymentMethods = methods;
            final available = _getAvailablePaymentMethods(cartState.kitchenId);
            if (available.isNotEmpty &&
                !available.any((m) => m['id'] == _selectedPayment)) {
              _selectedPayment = available.first['id'] as String;
            }
          });
        }
        if (q != null && CheckoutQuoteCoordinator.isValidQuoteEnvelope(q)) {
          if (CheckoutQuoteCoordinator.isQuoteUnserviceable(q)) {
            final decision = q['deliveryDecision'];
            final dist = (decision is Map &&
                    decision['serviceability'] is Map &&
                    decision['serviceability']['distanceKm'] is num)
                ? (decision['serviceability']['distanceKm'] as num)
                    .toStringAsFixed(1)
                : _distanceKm?.toStringAsFixed(1);
            final unserviceableMsg = dist != null
                ? 'Delivery is unavailable at $dist km. Please choose a closer address.'
                : 'Delivery is unavailable for this address. Please choose a closer address.';
            _quoteCoordinator.invalidate();
            _quoteCoordinator.recordFailure(requestId, unserviceableMsg);
            if (mounted && requestId == _quoteCoordinator.latestRequestId) {
              setState(() {
                _serverQuote = null;
                _isOutOfDeliveryZoneFromBackend = true;
                _quoteError = unserviceableMsg;
              });
            }
            return;
          }

          q['expiresAt'] ??= DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 5))
              .toIso8601String();
          final currentFp = _currentFingerprint(context.read<CartBloc>().state);
          final accepted = _quoteCoordinator.acceptResponse(
            requestId: requestId,
            requestFingerprint: requestFp,
            currentFingerprint: currentFp,
            quote: q,
            responseMs: stopwatch.elapsedMilliseconds,
            tip: _selectedPayment == 'cod' ? _deliveryTip : 0,
          );
          if (accepted) {
            setState(() {
              _serverQuote = q;
              _isQuoteExpired = false;
              _isOutOfDeliveryZoneFromBackend = false;
              _quoteError = null;
            });
          }
          return;
        }
      }

      const invalidMsg = 'Unable to confirm live pricing. Please retry.';
      _quoteCoordinator.recordFailure(requestId, invalidMsg);
      if (mounted && requestId == _quoteCoordinator.latestRequestId) {
        setState(() {
          _quoteError = invalidMsg;
        });
      }
    } catch (e) {
      debugPrint('[CheckoutScreen] Quote refresh error: $e');
      String errMsg = 'Unable to confirm live pricing. Please retry.';
      if (e is DioException && e.response?.data is Map) {
        final data = e.response!.data as Map;
        final serverErr = data['error'];
        if (serverErr is Map && serverErr['message'] is String) {
          errMsg = serverErr['message'] as String;
        } else if (serverErr is String && serverErr.isNotEmpty) {
          errMsg = serverErr;
        }
      }
      _quoteCoordinator.recordFailure(requestId, errMsg);
      if (mounted && requestId == _quoteCoordinator.latestRequestId) {
        setState(() {
          _quoteError = errMsg;
        });
      }
    } finally {
      if (mounted && requestId == _quoteCoordinator.latestRequestId) {
        setState(() => _isRefreshingQuote = false);
      }
    }
  }

  bool get _isServiceable {
    if (_currentKitchen == null) return true;
    if (_distanceKm == null) return true;
    return _currentKitchen!.isServiceableAtDistance(_distanceKm!);
  }
  double? _distanceKm;

  bool get _isStoreOpenNow {
    if (_currentKitchen != null && !_currentKitchen!.isOpen) {
      return false;
    }
    final nowIst =
        DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    return nowIst.hour >= 9 && nowIst.hour < 22;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    var saved = sl<PreferencesService>().getActiveAddress();
    if (saved.isEmpty) {
      final savedList = sl<PreferencesService>().getSavedAddresses();
      if (savedList.isNotEmpty && savedList.first['address'] != null && savedList.first['address']!.isNotEmpty) {
        saved = savedList.first['address']!;
        sl<PreferencesService>().setActiveAddress(saved);
        if (savedList.first['lat'] != null && savedList.first['lng'] != null) {
          final slat = double.tryParse(savedList.first['lat']!);
          final slng = double.tryParse(savedList.first['lng']!);
          if (slat != null && slng != null && (slat != 0.0 || slng != 0.0)) {
            sl<PreferencesService>().setActiveCoordinates(slat, slng);
          }
        }
      }
    }
    _selectedAddress = saved;
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      if (user.displayName != null && user.displayName!.isNotEmpty) {
        _nameController.text = user.displayName!;
      }
      if (user.phoneNumber != null && user.phoneNumber!.isNotEmpty) {
        _phoneController.text =
            user.phoneNumber!.replaceAll('+91', '').replaceAll(' ', '');
      }
    }
    if (!_isStoreOpenNow) {
      _selectedDeliveryType = 'scheduled';
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkLiveServiceability();
    });
  }

  @override
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final completer = _cashfreeReturnCompleter;
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _serviceabilityDebounce?.cancel();
    _quoteDebounce?.cancel();
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _checkLiveServiceability() async {
    final cartState = context.read<CartBloc>().state;
    final kitchenId = cartState.kitchenId;
    if (mounted) setState(() => _isCheckingServiceability = true);

    // Hydrate Cart's authoritative quote immediately (before network calls)
    // so valid pricing displays right away while kitchen/scheduling refreshes.
    final cartQuote = cartState.serverQuote;
    if (cartQuote != null &&
        CheckoutQuoteCoordinator.isValidQuoteEnvelope(cartQuote) &&
        !CheckoutQuoteCoordinator.isQuoteUnserviceable(cartQuote)) {
      final fp = _currentFingerprint(cartState);
      final reqId = _quoteCoordinator.beginRequest();
      final hydrated = _quoteCoordinator.acceptResponse(
        requestId: reqId,
        requestFingerprint: fp,
        currentFingerprint: fp,
        quote: Map<String, dynamic>.from(cartQuote),
        responseMs: 0,
        tip: _selectedPayment == 'cod' ? _deliveryTip : 0,
      );
      if (hydrated && mounted) {
        setState(() {
          _serverQuote = Map<String, dynamic>.from(cartQuote);
          _isQuoteExpired = false;
          _isOutOfDeliveryZoneFromBackend = false;
          _quoteError = null;
        });
      }
    }

    try {
      // 1. Always load authoritative kitchen first
      final kitchen = await sl<KitchenRepository>().getKitchenById(kitchenId ?? '');
      if (mounted) {
        setState(() {
          _currentKitchen = kitchen;
        });
      }

      // 2. Resolve coordinates specifically for _selectedAddress
      Map<String, double>? userCoords;
      final saved = sl<PreferencesService>().getSavedAddresses();
      for (final s in saved) {
        final addr = s['address'] ?? '';
        final title = s['title'] ?? '';
        if ((addr == _selectedAddress || title == _selectedAddress || _selectedAddress.contains(addr)) &&
            s['lat'] != null && s['lng'] != null) {
          final slat = double.tryParse(s['lat']!);
          final slng = double.tryParse(s['lng']!);
          if (slat != null && slng != null && (slat != 0.0 || slng != 0.0)) {
            userCoords = {'lat': slat, 'lng': slng};
            await sl<PreferencesService>().setActiveCoordinates(slat, slng);
            break;
          }
        }
      }

      if (userCoords == null) {
        final active = sl<PreferencesService>().getActiveCoordinates();
        if (active != null &&
            PreferencesService.isValidCoordinatePair(
                active['lat'], active['lng'])) {
          userCoords = active;
        }
      }

      double? distanceKm;
      if (userCoords != null && userCoords['lat'] != null && userCoords['lng'] != null) {
        distanceKm = _computeDistanceKm(
          userCoords['lat']!,
          userCoords['lng']!,
          kitchen,
        );
      } else {
        distanceKm = kitchen?.distanceKm;
      }

      if (mounted) {
        setState(() {
          _currentKitchen = kitchen;
          _distanceKm = distanceKm;
          _isCheckingServiceability = false;
        });
      }

      if (mounted) {
        await _refreshQuote();
      }
    } catch (e) {
      debugPrint('[CheckoutScreen] Serviceability check note: $e');
      if (mounted) {
        setState(() {
          _isCheckingServiceability = false;
        });
        await _refreshQuote();
      }
    }
  }

  static double? _computeDistanceKm(double lat1, double lng1, Kitchen? kitchen) {
    final kLat = kitchen?.lat;
    final kLng = kitchen?.lng;
    if (kLat == null || kLng == null || (kLat == 0.0 && kLng == 0.0)) return null;
    // Haversine approximation
    const r = 6371.0;
    final dLat = (kLat - lat1) * 3.141592653589793 / 180.0;
    final dLng = (kLng - lng1) * 3.141592653589793 / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * 3.141592653589793 / 180.0) *
            math.cos(kLat * 3.141592653589793 / 180.0) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  int? _confirmedAuthoritativeTotal(CartState cartState) {
    if (cartState.isEmpty) return 0;
    if (_isOutOfDeliveryZoneFromBackend) return null;
    final currentFp = _currentFingerprint(cartState);
    final confirmed = _quoteCoordinator.confirmed;
    if (confirmed != null && confirmed.isValidFor(currentFp)) {
      return confirmed.payableTotal(
        deliveryTip: _deliveryTip,
        isCod: _selectedPayment == 'cod',
      );
    }
    if (_serverQuote != null &&
        CheckoutQuoteCoordinator.isValidQuoteEnvelope(_serverQuote!) &&
        !CheckoutQuoteCoordinator.isQuoteUnserviceable(_serverQuote!) &&
        !isQuoteStale) {
      final serverGrandTotal = (_serverQuote!['grandTotal'] as num?)?.toInt();
      if (serverGrandTotal != null && serverGrandTotal > 0) {
        final safeTip = _selectedPayment == 'cod' ? _deliveryTip : 0;
        return serverGrandTotal + safeTip;
      }
    }
    return null;
  }

  final List<Map<String, dynamic>> _paymentMethods = [
    {
      'id': 'cashfree',
      'title': 'Pay online (Cashfree)',
      'subtitle': 'UPI, cards, net banking & wallets via Cashfree',
      'icon': Icons.lock_outline_rounded,
      'isPopular': true,
    },
    {
      'id': 'upi',
      'title': 'Google Pay / PhonePe / UPI',
      'subtitle': 'Fastest & zero transaction fee',
      'icon': Icons.account_balance_wallet_outlined,
      'isPopular': true,
    },
    {
      'id': 'card',
      'title': 'Credit or Debit Card',
      'subtitle': 'Visa, Mastercard, RuPay',
      'icon': Icons.credit_card_outlined,
      'isPopular': false,
    },
    {
      'id': 'netbanking',
      'title': 'Net Banking',
      'subtitle': 'All major Indian banks',
      'icon': Icons.account_balance_outlined,
      'isPopular': false,
    },
    {
      'id': 'cod',
      'title': 'Cash on Delivery',
      'subtitle': 'Pay cash or scan QR at doorstep',
      'icon': Icons.payments_outlined,
      'isPopular': false,
    },
  ];

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CartBloc, CartState>(
      builder: (context, cartState) {
        final int? confirmedTotal = _confirmedAuthoritativeTotal(cartState);
        final bool isQuotePending = confirmedTotal == null;
        final bool isActivelyLoadingQuote =
            _isCheckingServiceability || _isRefreshingQuote;
        final bool showCalculating = isQuotePending && isActivelyLoadingQuote;
        final bool isBackendUnserviceable =
            !_isServiceable || _isOutOfDeliveryZoneFromBackend;
        final bool hasQuoteError =
            !isActivelyLoadingQuote && _quoteError != null;
        final int authoritativeTotal = confirmedTotal ?? 0;

        return WillPopScope(
          onWillPop: () async {
            // Explicit cancel/abandon: clear the guest attempt ID only when no
            // checkout request is still unresolved. A request that is in flight
            // may already have created the order on the server, so the ID must
            // remain for safe retry.
            if (shouldClearGuestCheckoutAttemptId(
              inFlight: _guestCheckoutInFlight,
              event: _guestCheckoutConfirmed
                  ? GuestCheckoutAttemptEvent.confirmedAndPersisted
                  : GuestCheckoutAttemptEvent.abandoned,
            )) {
              unawaited(sl<PreferencesService>().clearCheckoutAttemptId());
            }
            return true;
          },
          child: Scaffold(
            backgroundColor: BhojanColors.scaffoldBackground,
            appBar: AppBar(
              backgroundColor: BhojanColors.surface,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back, color: BhojanColors.onSurface),
                onPressed: () => context.pop(),
              ),
              title: const Text(
                'Checkout',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: BhojanColors.onSurface,
                ),
              ),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1.0),
                child: Container(
                  color: BhojanColors.outline,
                  height: 0.8,
                ),
              ),
            ),
            body: cartState.isEmpty
              ? _buildEmptyState()
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Customer Contact Information (Name & Phone)
                      _buildContactInfoCard(),
                      const SizedBox(height: 20),

                      // Delivery Address Section
                      _buildSectionHeader(
                          'DELIVERY LOCATION', Icons.location_on),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: BhojanColors.surface,
                          borderRadius: BhojanDimens.roundedCard,
                          border: Border.all(
                              color: !_isServiceable
                                  ? BhojanColors.terracotta
                                  : BhojanColors.outline,
                              width: !_isServiceable ? 1.5 : 0.8),
                          boxShadow: BhojanDimens.cardShadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: const BoxDecoration(
                                    color: BhojanColors.primaryContainer,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.home_outlined,
                                    size: 18,
                                    color: BhojanColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _selectedAddress.isNotEmpty
                                            ? _selectedAddress
                                            : 'No delivery address selected',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: _selectedAddress.isNotEmpty
                                              ? BhojanColors.onSurface
                                              : BhojanColors.terracotta,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 3),
                                      const Text(
                                        'Insulated temperature packaging • Contactless delivery',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: BhojanColors.onSurfaceVariant,
                                          height: 1.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    LocationSelectorSheet.show(
                                      context,
                                      currentAddress: _selectedAddress,
                                      onAddressSelected: (newAddress) async {
                                        setState(
                                            () => _selectedAddress = newAddress);
                                        await sl<PreferencesService>()
                                            .setActiveAddress(newAddress);
                                        _scheduleDebouncedServiceability();
                                      },
                                    );
                                  },
                                  style: TextButton.styleFrom(
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 8),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: Text(
                                    _selectedAddress.isNotEmpty ? 'CHANGE' : 'ADD',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: BhojanColors.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            // Serviceability Banner
                            const SizedBox(height: 10),
                            if (_isCheckingServiceability && _currentKitchen == null) ...[
                              const SizedBox(
                                height: 20,
                                child: Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation(
                                        BhojanColors.primary),
                                  ),
                                ),
                              ),
                            ] else if (!_isServiceable) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: BhojanColors.terracotta
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: BhojanColors.terracotta
                                          .withValues(alpha: 0.4)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.cancel_outlined,
                                        size: 16,
                                        color: BhojanColors.terracotta),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _distanceKm != null
                                            ? 'Outside delivery zone (${_distanceKm!.toStringAsFixed(1)} km). Max: ${_currentKitchen?.maxDeliveryRadiusKm?.toStringAsFixed(0) ?? '?'} km.'
                                            : 'Checking delivery zone…',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: BhojanColors.terracotta,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ] else ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: BhojanColors.vegGreen
                                      .withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: BhojanColors.vegGreen
                                          .withValues(alpha: 0.3)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.check_circle_outline,
                                        size: 15,
                                        color: BhojanColors.vegGreen),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _distanceKm != null
                                            ? 'Serviceable (${_distanceKm!.toStringAsFixed(1)} km) • Delivery: ₹${cartState.deliveryFee} • ETA: ${_currentKitchen?.etaText ?? "25-35 mins"}'
                                            : 'Serviceable • Delivery: ₹${cartState.deliveryFee} • ETA: ${_currentKitchen?.etaText ?? "25-35 mins"}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: BhojanColors.vegGreen,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Delivery Slot & Timing
                      _buildSectionHeader(
                          'DELIVERY TIMING', Icons.timer_outlined),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () async {
                          final picked = await DeliverySlotPickerSheet.show(
                            context,
                            availableSlots: _serverDeliverySlots.isNotEmpty
                                ? _serverDeliverySlots
                                : [
                                    if (_isStoreOpenNow && _isStoreOpenFromBackend)
                                      DeliveryScheduleHelper.asapSlotDefault,
                                    'Today, 07:30 PM - 08:00 PM',
                                    'Tomorrow, 09:30 AM - 10:00 AM',
                                  ],
                            currentSlot: _selectedSlotString,
                            isStoreOpen: _isStoreOpenFromBackend && _isStoreOpenNow,
                            storeClosedMessage: _storeClosedMessage,
                          );
                          if (picked != null && picked != _selectedSlotString) {
                            setState(() {
                              _selectedSlotString = picked;
                              _selectedDeliveryType = DeliveryScheduleHelper.isAsapSlot(picked)
                                  ? 'asap'
                                  : 'scheduled';
                            });
                            _scheduleDebouncedQuoteRefresh();
                          }
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: BhojanColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: BhojanColors.outline, width: 0.8),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: _isAsapSelected
                                      ? BhojanColors.primary.withValues(alpha: 0.12)
                                      : BhojanColors.goldAccent.withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  _isAsapSelected ? Icons.bolt_rounded : Icons.calendar_today_rounded,
                                  size: 18,
                                  color: _isAsapSelected ? BhojanColors.primary : const Color(0xFF8D6E18),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _isAsapSelected
                                          ? 'Standard Delivery (ASAP)'
                                          : 'Scheduled: $_selectedSlotString',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: BhojanColors.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _isAsapSelected
                                          ? (_isStoreOpenFromBackend && _isStoreOpenNow
                                              ? 'Delivered fresh in 25–35 minutes'
                                              : (_storeClosedMessage ?? 'Store closed for instant delivery'))
                                          : 'Scheduled preparation for selected time window',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: BhojanColors.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: BhojanColors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: BhojanColors.outline.withValues(alpha: 0.5)),
                                ),
                                child: const Text(
                                  'Change',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: BhojanColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!_isStoreOpenNow || !_isStoreOpenFromBackend) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: Colors.amber.shade300, width: 0.8),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline,
                                  size: 14, color: Colors.brown),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _storeClosedMessage ??
                                      'Kitchen is closed for instant delivery. Please select a scheduled slot.',
                                  style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.brown,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 20),

                      // Order Items Summary
                      _buildSectionHeader(
                        'ORDER FROM ${cartState.kitchenName?.toUpperCase() ?? "HOME KITCHEN"}',
                        Icons.soup_kitchen_outlined,
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: BhojanColors.surface,
                          borderRadius: BhojanDimens.roundedCard,
                          border: Border.all(
                              color: BhojanColors.outline, width: 0.8),
                          boxShadow: BhojanDimens.cardShadow,
                        ),
                        child: Column(
                          children: [
                            ...cartState.items.map((item) => Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 6),
                                  child: Row(
                                    children: [
                                      BhojanVegBadge(
                                          isVeg: item.isVeg, size: 14),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${item.name} x ${item.quantity}',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: BhojanColors.onSurface,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '₹${item.totalPrice}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: BhojanColors.onSurface,
                                        ),
                                      ),
                                    ],
                                  ),
                                )),
                            const Divider(
                                height: 20, color: BhojanColors.outline),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Delivery Partner Tip (Optional)',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: BhojanColors.onSurfaceVariant,
                                      ),
                                    ),
                                    if (_deliveryTip > 0)
                                      Text(
                                        '₹$_deliveryTip applied',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: BhojanColors.primary,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [0, 10, 20, 30].map((tip) {
                                    final isSelected = _deliveryTip == tip;
                                    return InkWell(
                                      onTap: () =>
                                          setState(() => _deliveryTip = tip),
                                      borderRadius: BorderRadius.circular(14),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? BhojanColors.primary
                                              : BhojanColors
                                                  .surfaceContainerLow,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: isSelected
                                                ? BhojanColors.primary
                                                : BhojanColors.outline,
                                            width: 0.8,
                                          ),
                                        ),
                                        child: Text(
                                          tip == 0 ? 'No tip' : '₹$tip',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: isSelected
                                                ? Colors.white
                                                : BhojanColors.onSurface,
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Bill Details Section (Authoritative Server Pricing & Serviceability Fee)
                      _buildSectionHeader('BILL DETAILS', Icons.receipt_long_outlined),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: BhojanColors.surface,
                          borderRadius: BhojanDimens.roundedCard,
                          border: Border.all(
                              color: BhojanColors.outline, width: 0.8),
                          boxShadow: BhojanDimens.cardShadow,
                        ),
                        child: Column(
                          children: [
                            _buildBillRow('Item Total', '₹${cartState.subtotal}'),
                            const SizedBox(height: 8),
                            _buildBillRow(
                              'Delivery Fee (${_distanceKm != null ? "${_distanceKm!.toStringAsFixed(1)} km" : (!isBackendUnserviceable ? "Standard" : "Out of range")})',
                              showCalculating
                                  ? 'Calculating...'
                                  : isBackendUnserviceable
                                      ? 'Unavailable'
                                      : isQuotePending
                                          ? '—'
                                          : (_serverQuote?['deliveryFee'] as num?) == 0
                                              ? 'FREE'
                                              : '₹${((_serverQuote?['deliveryFee'] as num?) ?? 0).toInt()}',
                              valueColor: !showCalculating &&
                                      !isBackendUnserviceable &&
                                      !isQuotePending &&
                                      (_serverQuote?['deliveryFee'] as num?) == 0
                                  ? BhojanColors.vegGreen
                                  : BhojanColors.onSurfaceVariant,
                            ),
                            const SizedBox(height: 8),
                            _buildBillRow(
                              'Packaging Fee',
                              showCalculating
                                  ? 'Calculating...'
                                  : isQuotePending
                                      ? '—'
                                      : '₹${((_serverQuote?['packagingFee'] as num?) ?? 0).toInt()}',
                            ),
                            const SizedBox(height: 8),
                            _buildBillRow(
                              'Taxes & GST (${!isQuotePending && _serverQuote?['gstPercent'] != null ? _serverQuote!['gstPercent'] : 0}%)',
                              showCalculating
                                  ? 'Calculating...'
                                  : isQuotePending
                                      ? '—'
                                      : '₹${((_serverQuote?['gstAmount'] as num?) ?? 0).round()}',
                            ),
                            if (_deliveryTip > 0 && _selectedPayment == 'cod') ...[
                              const SizedBox(height: 8),
                              _buildBillRow('Delivery Tip', '₹$_deliveryTip'),
                            ],
                            if (cartState.effectiveDiscount > 0) ...[
                              const SizedBox(height: 8),
                              _buildBillRow(
                                'Discount (${cartState.promoCode})',
                                '-₹${cartState.effectiveDiscount}',
                                valueColor: BhojanColors.vegGreen,
                              ),
                            ],
                            if (_quoteError != null && isQuotePending) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _quoteError!,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: BhojanColors.terracotta,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: _refreshQuote,
                                    child: const Text('Retry'),
                                  ),
                                ],
                              ),
                            ],
                            const Divider(height: 20, color: BhojanColors.outline),
                            _buildBillRow(
                              'To Pay',
                              showCalculating
                                  ? 'Calculating...'
                                  : isQuotePending
                                      ? '—'
                                      : '₹$authoritativeTotal',
                              isBold: true,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Payment Options
                      _buildSectionHeader('PAYMENT METHOD', Icons.payment),
                      const SizedBox(height: 8),
                      Material(
                        color: BhojanColors.surface,
                        borderRadius: BhojanDimens.roundedCard,
                        clipBehavior: Clip.antiAlias,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BhojanDimens.roundedCard,
                            border: Border.all(
                                color: BhojanColors.outline, width: 0.8),
                            boxShadow: BhojanDimens.cardShadow,
                          ),
                          child: Column(
                          children: _getAvailablePaymentMethods(cartState.kitchenId).map((method) {
                            final isSelected = _selectedPayment == method['id'];
                            return Column(
                              children: [
                                ListTile(
                                  onTap: () => setState(
                                      () => _selectedPayment = method['id']),
                                  leading: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? BhojanColors.primaryContainer
                                          : BhojanColors.surfaceContainerLow,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      method['icon'] as IconData,
                                      size: 18,
                                      color: isSelected
                                          ? BhojanColors.primary
                                          : BhojanColors.onSurfaceVariant,
                                    ),
                                  ),
                                  title: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          method['title'] as String,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: BhojanColors.onSurface,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (method['isPopular'] as bool) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: BhojanColors.goldContainer,
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: const Text(
                                            'POPULAR',
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800,
                                              color: BhojanColors.goldDark,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  subtitle: Text(
                                    method['subtitle'] as String,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: BhojanColors.onSurfaceVariant,
                                    ),
                                  ),
                                  trailing: Icon(
                                    isSelected
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_unchecked,
                                    color: isSelected
                                        ? BhojanColors.primary
                                        : BhojanColors.outlineVariant,
                                  ),
                                ),
                                if (method != _paymentMethods.last)
                                  const Divider(
                                      height: 1, color: BhojanColors.outline),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),

                      const SizedBox(height: 20),

                      // Heritage Trust Badge
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: BhojanColors.primaryContainer
                              .withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: BhojanColors.outline, width: 0.8),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.verified,
                                size: 20, color: BhojanColors.primary),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'OrderBhojan Guarantee: Authentic home-cooked recipes, insulated temperature packaging, 100% kitchen safety verified.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: BhojanColors.primaryDark,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 24),
                    ],
                  ),
                ),
          bottomNavigationBar: cartState.isEmpty
              ? null
              : CompactOrderFooter(
                  totalAmount: authoritativeTotal,
                  isPricingPending: showCalculating,
                  subtitle: isBackendUnserviceable
                      ? 'Outside delivery radius • Choose a closer address'
                      : hasQuoteError
                          ? 'Could not verify live pricing'
                          : _selectedPayment == 'cod'
                              ? 'Cash on Delivery • ${_isAsapSelected ? "ASAP" : "Scheduled"}'
                              : _selectedPayment == 'cashfree'
                                  ? 'Cashfree PG • ${_isAsapSelected ? "ASAP" : "Scheduled"}'
                                  : 'Direct UPI • ${_isAsapSelected ? "ASAP" : "Scheduled"}',
                  ctaLabel: isBackendUnserviceable
                      ? 'Outside Delivery Zone'
                      : _selectedAddress.isEmpty
                          ? 'Add Delivery Address'
                          : showCalculating
                              ? 'Checking Pricing...'
                              : (hasQuoteError || isQuoteStale || isQuotePending)
                                  ? 'Retry Pricing'
                                  : _selectedPayment == 'cod'
                                      ? 'Place Order (COD)'
                                      : _selectedPayment == 'cashfree'
                                          ? 'Pay ₹$authoritativeTotal online'
                                          : 'Pay ₹$authoritativeTotal via UPI',
                  ctaIcon: isBackendUnserviceable
                      ? Icons.block
                      : (hasQuoteError || isQuoteStale || isQuotePending)
                          ? Icons.refresh
                          : _selectedPayment == 'cod'
                              ? Icons.delivery_dining
                              : _selectedPayment == 'cashfree'
                                  ? Icons.lock_outline_rounded
                                  : Icons.account_balance_wallet_outlined,
                  isLoading: _isPlacingOrder || showCalculating,
                  isEnabled: !_isPlacingOrder && !showCalculating,
                  onPressed: () {
                    if (_selectedAddress.isEmpty || isBackendUnserviceable) {
                      LocationSelectorSheet.show(
                        context,
                        currentAddress: _selectedAddress,
                        onAddressSelected: (newAddress) async {
                          setState(() => _selectedAddress = newAddress);
                          await sl<PreferencesService>()
                              .setActiveAddress(newAddress);
                          _scheduleDebouncedServiceability();
                        },
                      );
                    } else if (hasQuoteError || isQuoteStale || isQuotePending) {
                      _refreshQuote();
                    } else {
                      _handlePlaceOrder(cartState, authoritativeTotal);
                    }
                  },
                ),
          ),
        );
      },
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 14, color: BhojanColors.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: BhojanColors.onSurfaceVariant,
              letterSpacing: 0.8,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildContactInfoCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('CONTACT DETAILS', Icons.person_outline),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: BhojanColors.surface,
            borderRadius: BhojanDimens.roundedCard,
            border: Border.all(color: BhojanColors.outline, width: 0.8),
            boxShadow: BhojanDimens.cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Your Full Name *',
                  hintText: 'e.g. Ramesh Kumar',
                  prefixIcon: const Icon(Icons.person,
                      size: 18, color: BhojanColors.primary),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: BhojanColors.outline),
                  ),
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                decoration: InputDecoration(
                  labelText: '10-Digit Mobile Number *',
                  hintText: '9876543210',
                  counterText: '',
                  prefixIcon: const Icon(Icons.phone,
                      size: 18, color: BhojanColors.primary),
                  prefixText: '+91 ',
                  prefixStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: BhojanColors.onSurface),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: BhojanColors.outline),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Required for order updates and delivery partner handoff.',
                style: TextStyle(fontSize: 11, color: BhojanColors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBillRow(String label, String value,
      {bool isBold = false, Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isBold ? 14 : 12,
            fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
            color: isBold ? BhojanColors.onSurface : BhojanColors.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 16 : 13,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
            color: valueColor ??
                (isBold ? BhojanColors.primary : BhojanColors.onSurface),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(BhojanDimens.space32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: BhojanColors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 48,
                color: BhojanColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Your Cart is Empty',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: BhojanColors.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Explore authentic home kitchens and add your favorite dishes.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: BhojanColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            BhojanButton(
              label: 'Explore Kitchens',
              width: 180,
              onPressed: () => context.go(AppRoutes.home),
            ),
          ],
        ),
      ),
    );
  }

  Future<Map<String, dynamic>?> _recoverAttemptWithBackoff(
    Dio dio,
    String attemptId,
    String? idToken,
  ) async {
    final intervals = [1000, 2500, 4000];
    for (int i = 0; i < intervals.length; i++) {
      final jitter = (DateTime.now().microsecond % 300);
      await Future.delayed(Duration(milliseconds: intervals[i] + jitter));
      try {
        final resp = await dio.get(
          '/api/marketplace/checkout/attempts/$attemptId',
          options: Options(
            receiveTimeout: const Duration(seconds: 15),
            headers: {
              if (idToken != null && idToken.isNotEmpty)
                'Authorization': 'Bearer $idToken',
            },
          ),
        );
        if (resp.statusCode == 200 && resp.data is Map) {
          final root = resp.data as Map;
          final value = (root['value'] is Map)
              ? Map<String, dynamic>.from(root['value'] as Map)
              : (root['data'] is Map)
                  ? Map<String, dynamic>.from(root['data'] as Map)
                  : Map<String, dynamic>.from(root);
          return value;
        }
      } catch (e) {
        if (e is DioException && e.response?.statusCode == 404) {
          debugPrint('[CheckoutScreen] Attempt $attemptId not found in backend CAS yet (404).');
        } else {
          debugPrint('[CheckoutScreen] Attempt recovery poll $i exception: $e');
        }
      }
    }
    return null;
  }

  Future<void> _handlePlaceOrder(CartState state, int total) async {
    if (_isPlacingOrder) {
      debugPrint('[CheckoutScreen] Order placement already in progress; single-flight tap ignored.');
      return;
    }

    // Revalidate cart dietary integrity before checkout when Pure Veg Mode is ON
    if (sl.isRegistered<PreferencesService>() &&
        sl<PreferencesService>().isPureVeg() &&
        state.items.any((item) => !item.isVeg)) {
      context.read<CartBloc>().add(const EnforcePureVegCartRequested());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pure Veg Mode is active. Non-vegetarian items were removed from your cart.',
          ),
          backgroundColor: BhojanColors.terracotta,
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    if (_isCheckingServiceability || _isRefreshingQuote) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Checking latest delivery & pricing with kitchen. Please wait...'),
          backgroundColor: BhojanColors.primary,
        ),
      );
      return;
    }

    if (_serverQuote == null || isQuoteStale) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Refreshing quote with kitchen. Please review the updated bill.'),
          backgroundColor: BhojanColors.primary,
        ),
      );
      await _refreshQuote();
      return;
    }

    setState(() => _isPlacingOrder = true);

    final String enteredName = _nameController.text.trim();
    final String rawDigits =
        _phoneController.text.trim().replaceAll(RegExp(r'\D'), '');
    final String cleanPhone =
        rawDigits.length > 10 && rawDigits.startsWith('91')
            ? rawDigits.substring(2)
            : rawDigits;

    if (enteredName.length < 2) {
      setState(() => _isPlacingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your full name (minimum 2 characters).'),
          backgroundColor: BhojanColors.terracotta,
        ),
      );
      return;
    }

    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(cleanPhone)) {
      setState(() => _isPlacingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Please enter a valid 10-digit Indian mobile number (e.g., 9876543210).'),
          backgroundColor: BhojanColors.terracotta,
        ),
      );
      return;
    }

    if (_isAsapSelected && (!_isStoreOpenNow || !_isStoreOpenFromBackend)) {
      setState(() => _isPlacingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_storeClosedMessage ??
              'This kitchen is currently closed for instant delivery. Please select a scheduled slot.'),
          backgroundColor: BhojanColors.terracotta,
        ),
      );
      return;
    }

    if (!_isAsapSelected && DeliveryScheduleHelper.isSlotExpired(_selectedSlotString)) {
      setState(() => _isPlacingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'The selected delivery slot has passed. Please select a fresh slot.'),
          backgroundColor: BhojanColors.terracotta,
        ),
      );
      await _refreshQuote();
      return;
    }

    if (_selectedPayment == 'card' || _selectedPayment == 'netbanking') {
      setState(() => _isPlacingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Online card payments are currently under maintenance. Please use UPI or Cash on Delivery.',
          ),
          backgroundColor: BhojanColors.terracotta,
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    if (_selectedAddress.trim().isEmpty) {
      setState(() => _isPlacingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or add a delivery address to proceed.'),
          backgroundColor: BhojanColors.terracotta,
        ),
      );
      LocationSelectorSheet.show(
        context,
        currentAddress: _selectedAddress,
        onAddressSelected: (newAddress) async {
          setState(() => _selectedAddress = newAddress);
          await sl<PreferencesService>().setActiveAddress(newAddress);
          _scheduleDebouncedServiceability();
        },
      );
      return;
    }

    final userCoords = sl<PreferencesService>().getActiveCoordinates();
    if (userCoords == null || userCoords['lat'] == null || userCoords['lng'] == null) {
      setState(() => _isPlacingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please confirm your delivery GPS or map location before placing order.'),
          backgroundColor: BhojanColors.terracotta,
        ),
      );
      LocationSelectorSheet.show(
        context,
        currentAddress: _selectedAddress,
        onAddressSelected: (newAddress) async {
          setState(() => _selectedAddress = newAddress);
          await sl<PreferencesService>().setActiveAddress(newAddress);
          _scheduleDebouncedServiceability();
        },
      );
      return;
    }

    if (!_isServiceable) {
      setState(() => _isPlacingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _currentKitchen == null
                ? 'Serviceability check in progress…'
                : 'Your selected address is outside the delivery zone for this kitchen.',
          ),
          backgroundColor: BhojanColors.terracotta,
        ),
      );
      return;
    }

    // Require authentication before checkout attempt to bind order CAS safely
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      setState(() => _isPlacingOrder = false);
      _showAuthGateSheet(context, onAuthenticated: () {
        _handlePlaceOrder(state, total);
      });
      return;
    }

    final double customerLat = userCoords['lat']!;
    final double customerLng = userCoords['lng']!;

    String orderId =
        'ORD-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    final requestToken = const Uuid().v4();
    // Snapshot kitchen metadata at order creation time so the order record
    // stays accurate even if the kitchen's stored address changes later.
    final Kitchen? kitchen = _currentKitchen;
    final kitchenId = state.kitchenId;
    final kitchenName = state.kitchenName;
    // Fail-safe: must have kitchen context to proceed
    if (kitchen == null || kitchenId == null) {
      setState(() => _isPlacingOrder = false);
      debugPrint('[CheckoutScreen] Cannot place order: no kitchen context');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kitchen data unavailable. Please reload.')),
        );
      }
      return;
    }
    // Flow analysis can't track nullability across the early return — assert non-null
    final String kitchenIdNonNull = kitchenId;
    final String? kitchenAddress = kitchen.canonicalAddress;
    // UPI: resolve exclusively from backend /place response
    // Build minimal payload; do NOT construct a local UPI URL from any VPA
    String? upiUrl;
    String? backendOrderNum;

    // Reuse valid prepare and quote responses.
    // Do not call /prepare again if existing quote is valid and not expired.
    final bool hasValidQuote = _serverQuote != null &&
        !_isQuoteExpired &&
        _serverQuote!['expiresAt'] != null &&
        DateTime.now().toUtc().isBefore(
              DateTime.tryParse(_serverQuote!['expiresAt'].toString())
                      ?.subtract(const Duration(seconds: 15)) ??
                  DateTime.fromMillisecondsSinceEpoch(0),
            );

    if (!hasValidQuote && _currentKitchen != null) {
      try {
        final prepareDio = sl<Dio>();
        final prepareResp = await prepareDio.post(
          '/api/marketplace/checkout/prepare',
          data: {
            'restaurantId': kitchenId,
            'orderType': 'delivery',
            'deliveryType': _selectedDeliveryType,
            'deliveryTimeSlot': _selectedSlotString,
            if (_selectedDeliveryType == 'scheduled')
              'scheduledFor': DeliveryScheduleHelper.parseSlotToUtcIso(_selectedSlotString),
            'deliveryAddress': {
              'lat': customerLat,
              'lng': customerLng,
            },
            'lines': state.items
                .map((item) => {'itemId': item.dishId, 'quantity': item.quantity})
                .toList(),
          },
          options: Options(receiveTimeout: const Duration(seconds: 10)),
        );
        if (prepareResp.statusCode == 200 && prepareResp.data is Map) {
          final q = _extractQuote(prepareResp.data);
          _extractScheduling(prepareResp.data);
          if (q != null) {
            q['expiresAt'] = DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 5))
                .toIso8601String();
            setState(() {
              _serverQuote = q;
              _isQuoteExpired = false;
            });
            final serverGrandTotal = (q['grandTotal'] as num?)?.toInt();
            if (serverGrandTotal != null && serverGrandTotal > 0) {
              debugPrint('[CheckoutScreen] Backend quote received: grandTotal=$serverGrandTotal');
            }
          }
        }
      } catch (e) {
        debugPrint('[CheckoutScreen] Prepare API note: $e');
      }
    }

    final quoteExpiry = DateTime.now().toUtc().add(const Duration(minutes: 5)).toIso8601String();

    // Expected amount in paise — backend strictly validates expectedAmountPaise === Math.round(quote.grandTotal * 100).
    final num? quoteGrandTotalNum = _serverQuote?['grandTotal'] as num?;
    if (quoteGrandTotalNum == null) {
      setState(() => _isPlacingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to obtain kitchen quote. Please refresh and try again.'),
          backgroundColor: BhojanColors.terracotta,
        ),
      );
      return;
    }
    final int expectedAmountPaise = (quoteGrandTotalNum * 100).round();
    String? guestTrackingToken;
    String? checkoutError;

    try {
      final dio = sl<Dio>();
      final token = KitchenRepository.getContextToken(kitchenId) ?? '';

      // Stable idempotency: Reuse persistent clientAttemptId across taps, timeouts, 503s, and network retries
      final prefs = sl<PreferencesService>();
      String? storedAttemptId = prefs.getCheckoutAttemptId();
      if (storedAttemptId == null || storedAttemptId.isEmpty) {
        storedAttemptId = const Uuid().v4();
        await prefs.setCheckoutAttemptId(storedAttemptId);
      }
      String clientAttemptId = storedAttemptId;
      _guestCheckoutInFlight = true;

      final placePayload = {
        'restaurantId': kitchenId,
        'tenantId': kitchenId,
        'orderId': orderId,
        'requestId': requestToken,
        'clientAttemptId': clientAttemptId,
        'orderSource': 'ORDERBHOJAN',
        'orderType': 'delivery',
        'deliveryType': _selectedDeliveryType,
        'deliveryTimeSlot': _selectedSlotString,
        if (_selectedDeliveryType == 'scheduled')
          'scheduledFor': DeliveryScheduleHelper.parseSlotToUtcIso(_selectedSlotString),
        'paymentMethod': _selectedPayment,
        'phone': '+91$cleanPhone',
        'customerName': enteredName,
        'lat': customerLat,
        'lng': customerLng,
        if (token.isNotEmpty) 'contextToken': token,
        'quoteExpiresAt': quoteExpiry,
        'expectedAmountPaise': expectedAmountPaise,
        'lines': state.items
            .map((item) => {
                  'itemId': item.dishId,
                  'quantity': item.quantity,
                  'unitPrice': item.unitPrice,
                  'name': item.name,
                })
            .toList(),
        'deliveryAddress': {
          'displayLabel': _selectedAddress,
          'addressLine1': _selectedAddress,
          'city': kitchen.address?.contains('Pune') ?? false ? 'Pune' : 'Tirupati',
          'state': kitchen.address?.contains('Pune') ?? false ? 'Maharashtra' : 'Andhra Pradesh',
          'lat': customerLat,
          'lng': customerLng,
        },
        'customer': {
          'id': FirebaseAuth.instance.currentUser?.uid,
          'phone': '+91$cleanPhone',
          'name': enteredName,
        },
        'tipAmount': _deliveryTip,
        'deliveryFee': state.deliveryFee,
        'totalAmount': quoteGrandTotalNum.toInt(),
      };

      final user = FirebaseAuth.instance.currentUser;
      String? idToken;
      if (user != null) {
        try {
          idToken = await user.getIdToken();
        } catch (e) {
          debugPrint('[CheckoutScreen] Failed to retrieve idToken: $e');
        }
      }

      bool orderPlacedSuccessfully = false;
      int attempts = 0;
      const int maxAttempts = 2; // Bounded retry: 1 initial + 1 safe retry

      while (attempts < maxAttempts && !orderPlacedSuccessfully) {
        attempts++;
        try {
          final response = await dio.post(
            '/api/marketplace/checkout/place',
            data: placePayload,
            options: Options(
              receiveTimeout: const Duration(seconds: 30),
              headers: {
                if (idToken != null && idToken.isNotEmpty)
                  'Authorization': 'Bearer $idToken',
              },
            ),
          );

          if (response.statusCode == 200 && response.data is Map) {
            final root = response.data as Map;
            final data = (root['value'] is Map)
                ? root['value'] as Map
                : (root['data'] is Map)
                    ? root['data'] as Map
                    : root;

            final returnedUpiUrl = (data['upiUrl'] ?? root['upiUrl']) as String?;
            if (returnedUpiUrl != null && returnedUpiUrl.isNotEmpty) {
              upiUrl = returnedUpiUrl;
            }
            final rawOrderNum = data['orderNumber'] ?? root['orderNumber'];
            if (rawOrderNum != null) {
              backendOrderNum = rawOrderNum.toString();
            }
            final backendOrderId = (data['orderId'] ??
                root['orderId'] ??
                data['draftId'] ??
                root['draftId']) as String?;
            if (backendOrderId != null && backendOrderId.isNotEmpty) {
              orderId = backendOrderId;
            }
            final token = (data['guestTrackingToken'] ?? root['guestTrackingToken']) as String?;
            if (token != null && token.isNotEmpty) {
              guestTrackingToken = token;
              debugPrint('[CheckoutScreen] Guest tracking token captured for orderId=$orderId');
            }
            _guestCheckoutConfirmed = true;
            orderPlacedSuccessfully = true;
            checkoutError = null;
            break;
          } else {
            checkoutError = 'Kitchen rejected the order with status ${response.statusCode}.';
            break;
          }
        } catch (e) {
          debugPrint('[CheckoutScreen] Checkout place attempt $attempts error: $e');
          final isTimeoutOr503 = e is DioException && (
            e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.sendTimeout ||
            e.response?.statusCode == 503 ||
            e.response?.statusCode == 504 ||
            (e.error != null && e.error.toString().contains('SocketException'))
          );

          if (isTimeoutOr503) {
            // Uncertain checkout recovery: query authoritative attempt recovery endpoint
            debugPrint('[CheckoutScreen] Uncertain response detected. Checking recovery for attempt $clientAttemptId...');
            final recovered = await _recoverAttemptWithBackoff(dio, clientAttemptId, idToken);
            if (recovered != null) {
              final state = recovered['state']?.toString().toLowerCase();
              if (state == 'confirmed' || state == 'pending') {
                debugPrint('[CheckoutScreen] Attempt recovery succeeded with state: $state');
                if (recovered['orderId'] != null) {
                  orderId = recovered['orderId'].toString();
                } else if (recovered['draftId'] != null) {
                  orderId = recovered['draftId'].toString();
                }
                if (recovered['orderNumber'] != null) backendOrderNum = recovered['orderNumber'].toString();
                if (recovered['upiUrl'] != null) upiUrl = recovered['upiUrl'].toString();
                _guestCheckoutConfirmed = true;
                orderPlacedSuccessfully = true;
                checkoutError = null;
                break;
              } else if (state == 'failed' || state == 'expired') {
                checkoutError = 'Order attempt expired or was rejected by restaurant. Please review your cart and retry.';
                break;
              }
            }

            // If attempt not recorded yet on backend (404) and attempts remain, bounded retry with backoff and jitter
            if (attempts < maxAttempts) {
              final backoffMs = 1500 * attempts + (DateTime.now().microsecond % 400);
              debugPrint('[CheckoutScreen] Retrying order placement in ${backoffMs}ms with same clientAttemptId...');
              await Future.delayed(Duration(milliseconds: backoffMs));
              continue;
            } else {
              checkoutError = 'Network timeout contacting the restaurant. Your attempt ID is preserved — tapping Place Order again will safely resume without duplicating.';
            }
          } else {
            if (e is DioException) {
              final data = e.response?.data;
              if (data is Map) {
                checkoutError = data['error']?['message']?.toString() ??
                    data['error']?.toString() ??
                    data['message']?.toString();
              }
              if (checkoutError == null && e.response?.statusCode != null) {
                checkoutError = 'Server error (${e.response!.statusCode}). Please check your input.';
              }
            }
            checkoutError ??= 'Unable to reach the restaurant. Please check your connection.';

            if (e is DioException && e.response?.statusCode == 409) {
              final errLower = (checkoutError ?? '').toLowerCase();
              if (errLower.contains('payload conflict') ||
                  errLower.contains('rejected')) {
                clientAttemptId = const Uuid().v4();
                await prefs.setCheckoutAttemptId(clientAttemptId);
                placePayload['clientAttemptId'] = clientAttemptId;
                if (attempts < maxAttempts) {
                  checkoutError = null;
                  continue;
                }
              }
            }

            if (checkoutError.toLowerCase().contains('quote') ||
                checkoutError.toLowerCase().contains('expired')) {
              setState(() => _isQuoteExpired = true);
              unawaited(_refreshQuote());
              checkoutError = 'Quote has been refreshed with current pricing. Please review and proceed.';
            }
            break;
          }
        }
      }
    } catch (e) {
      debugPrint('[CheckoutScreen] Unexpected error during checkout: $e');
      checkoutError ??= 'An unexpected error occurred. Please try again.';
    }

    setState(() => _isPlacingOrder = false);

    if (checkoutError != null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(checkoutError),
          backgroundColor: BhojanColors.terracotta,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    // Authoritative total: prefer server quote grandTotal
    final finalOrderTotal = _serverQuote != null && _serverQuote!['grandTotal'] != null
        ? ((_serverQuote!['grandTotal'] as num).toInt() + _deliveryTip)
        : total;

    // 2. Handle Cashfree PG Flow
    if (_selectedPayment == 'cashfree') {
      try {
        final dio = sl<Dio>();
        final user = FirebaseAuth.instance.currentUser;
        String? idToken;
        if (user != null) {
          idToken = await user.getIdToken();
        }
        final authHeaders = {
          if (idToken != null && idToken.isNotEmpty)
            'Authorization': 'Bearer $idToken',
        };

        final createResp = await dio.post(
          '/api/create-cashfree-order',
          data: {
            'draftId': orderId,
            'userId': user?.uid,
            'returnUrl':
                'https://orderbhojan.web.app/pay/cashfree/return?draftId=${Uri.encodeComponent(orderId)}',
          },
          options: Options(
            receiveTimeout: const Duration(seconds: 25),
            headers: authHeaders,
          ),
        );

        final createMap = createResp.data is Map
            ? Map<String, dynamic>.from(createResp.data as Map)
            : <String, dynamic>{};
        if (createResp.statusCode != 200 || createMap['success'] != true) {
          throw Exception(
            createMap['error']?.toString() ??
                'Failed to initialize Cashfree payment.',
          );
        }

        final cfOrderId = createMap['orderId']?.toString() ?? '';
        final paymentSessionId =
            createMap['paymentSessionId']?.toString() ?? '';
        final envStr =
            createMap['environment']?.toString().toLowerCase() ?? 'production';
        if (cfOrderId.isEmpty || paymentSessionId.isEmpty) {
          throw Exception('Cashfree session details missing from server.');
        }

        final bridgeUri = Uri.https(
          'orderbhojan.web.app',
          '/pay/cashfree',
          {
            'sessionId': paymentSessionId,
            'env': envStr,
            'draftId': orderId,
          },
        );
        final returnCompleter = Completer<void>();
        _cashfreeReturnCompleter = returnCompleter;
        try {
          await _platformChannel.invokeMethod(
            'launchExternalUrl',
            {'url': bridgeUri.toString()},
          );
          await returnCompleter.future;
        } finally {
          if (identical(_cashfreeReturnCompleter, returnCompleter)) {
            _cashfreeReturnCompleter = null;
          }
        }

        // Small grace delay so Cashfree settles order_status before verification.
        await Future<void>.delayed(const Duration(milliseconds: 600));

        final verifyResp = await dio.post(
          '/api/verify-cashfree-payment',
          data: {
            'orderId': cfOrderId,
            'draftId': orderId,
          },
          options: Options(
            receiveTimeout: const Duration(seconds: 25),
            headers: authHeaders,
          ),
        );
        final verifyMap = verifyResp.data is Map
            ? Map<String, dynamic>.from(verifyResp.data as Map)
            : <String, dynamic>{};
        if (verifyResp.statusCode != 200 || verifyMap['verified'] != true) {
          throw Exception(
            verifyMap['error']?.toString() ??
                'Payment verification failed on server.',
          );
        }

        if (!mounted) return;
        final verifiedOrderNumber =
            verifyMap['orderNumber']?.toString() ?? backendOrderNum;
        final customerOrder = CustomerOrder(
          id: orderId,
          orderNumber: verifiedOrderNumber,
          kitchenPhone: kitchen.phone ?? '918885668863',
          kitchenId: kitchenIdNonNull,
          kitchenName: kitchenName!,
          kitchenAddress: kitchenAddress,
          items: state.items
              .map((item) => CustomerOrderItem(
                    id: item.dishId,
                    name: item.name,
                    qty: item.quantity,
                    price: item.unitPrice,
                    isVeg: item.isVeg,
                    portion: item.customizationSummary,
                  ))
              .toList(),
          total: finalOrderTotal,
          status: 'placed',
          statusStep: 1,
          eta: _isAsapSelected
              ? 'Arriving in ${kitchen.etaText}'
              : 'Scheduled: $_selectedSlotString',
          paymentMode: 'Online (Cashfree)',
          deliveryAddress: _selectedAddress,
          createdAt: DateTime.now(),
          customerId: FirebaseAuth.instance.currentUser?.uid,
          customerName: enteredName,
          customerPhone: '+91$cleanPhone',
          guestTrackingToken: guestTrackingToken,
        );

        context.read<CartBloc>().add(const ClearCartRequested());
        _placeOrderLocally(context, customerOrder, orderId, kitchenName);
        return;
      } catch (e) {
        // The draft was already created on /place, so this attemptId is consumed.
        // Clear it so a subsequent retry or payment-method switch never hits 409.
        _guestCheckoutConfirmed = false;
        _guestCheckoutInFlight = false;
        unawaited(sl<PreferencesService>().clearCheckoutAttemptId());
        if (!mounted) return;
        final msg = e.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg.isNotEmpty
                ? msg
                : 'Cashfree payment failed. Please try again.'),
            backgroundColor: BhojanColors.terracotta,
            duration: const Duration(seconds: 4),
          ),
        );
        return;
      }
    }

    // 3. Handle UPI Payment Flow — block if no backend-provided upiUrl
    if (_selectedPayment == 'upi') {
      if (upiUrl == null || upiUrl.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'UPI payment link was not returned by the restaurant server. Please try Cash on Delivery or contact the kitchen.',
            ),
            backgroundColor: BhojanColors.terracotta,
            duration: Duration(seconds: 4),
          ),
        );
        return;
      }
      // Launch Android native UPI App Chooser
      try {
        await _platformChannel.invokeMethod('launchUpiIntent', {'upiUrl': upiUrl});
      } catch (e) {
        debugPrint('[CheckoutScreen] Native UPI intent launch note: $e');
      }

      if (!mounted) return;

      // Show authoritative UPI Payment Verification Sheet
      _showUpiVerificationSheet(
        context: context,
        orderId: orderId,
        orderNumber: backendOrderNum,
        total: finalOrderTotal,
        upiUrl: upiUrl,
        kitchenId: kitchenIdNonNull,
        kitchenName: kitchenName!,
        kitchenAddress: kitchenAddress!,
        kitchen: kitchen,
        state: state,
        guestTrackingToken: guestTrackingToken,
      );
      return;
    }

    // 3. Handle Cash on Delivery (COD) Flow
    final customerOrder = CustomerOrder(
      id: orderId,
      orderNumber: backendOrderNum,
      kitchenPhone: kitchen.phone ?? '918885668863',
      kitchenId: kitchenIdNonNull,
      kitchenName: kitchenName!,
      kitchenAddress: kitchenAddress,
      items: state.items
          .map((item) => CustomerOrderItem(
                id: item.dishId,
                name: item.name,
                qty: item.quantity,
                price: item.unitPrice,
                isVeg: item.isVeg,
                portion: item.customizationSummary,
              ))
          .toList(),
      total: finalOrderTotal,
      status: 'placed',
      statusStep: 1,
      eta: _isAsapSelected
          ? 'Arriving in ${kitchen.etaText}'
          : 'Scheduled: $_selectedSlotString',
      paymentMode: 'Cash on Delivery (COD)',
      deliveryAddress: _selectedAddress,
      createdAt: DateTime.now(),
      customerId: FirebaseAuth.instance.currentUser?.uid,
      customerName: enteredName,
      customerPhone: '+91$cleanPhone',
      guestTrackingToken: guestTrackingToken,
    );

    context.read<CartBloc>().add(const ClearCartRequested());
    _placeOrderLocally(context, customerOrder, orderId, kitchenName);
  }

  void _showAuthGateSheet(BuildContext context, {required VoidCallback onAuthenticated}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          padding: EdgeInsets.fromLTRB(
            24,
            20,
            24,
            MediaQuery.of(sheetContext).viewInsets.bottom + 32,
          ),
          decoration: const BoxDecoration(
            color: BhojanColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: BhojanColors.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: BhojanColors.primary.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lock_outline_rounded,
                    size: 28,
                    color: BhojanColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Sign in to Place Order',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: BhojanColors.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Your cart items and delivery address are saved. Please sign in to verify your order.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: BhojanColors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              BlocConsumer<AuthBloc, AuthState>(
                listener: (context, authState) {
                  if (authState is Authenticated) {
                    Navigator.of(sheetContext).pop();
                    onAuthenticated();
                  } else if (authState is AuthFailureState) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(authState.message),
                        backgroundColor: BhojanColors.terracotta,
                      ),
                    );
                  }
                },
                builder: (context, authState) {
                  final isLoading = authState is AuthLoading;
                  return SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: isLoading
                          ? null
                          : () {
                              context.read<AuthBloc>().add(AuthGoogleSignInRequested());
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: BhojanColors.primary,
                        foregroundColor: BhojanColors.onPrimary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.login, size: 20, color: Colors.white),
                                SizedBox(width: 10),
                                Text(
                                  'Continue with Google',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: () async {
                    try {
                      if (FirebaseAuth.instance.currentUser == null) {
                        await FirebaseAuth.instance.signInAnonymously();
                      }
                      Navigator.of(sheetContext).pop();
                      onAuthenticated();
                    } catch (e) {
                      debugPrint('[CheckoutAuthGate] Guest anonymous auth note: $e');
                      Navigator.of(sheetContext).pop();
                      onAuthenticated();
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: BhojanColors.onSurface,
                    side: const BorderSide(color: BhojanColors.outline),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.person_outline, size: 20, color: BhojanColors.oliveGreen),
                      SizedBox(width: 8),
                      Text(
                        'Continue as Guest with Mobile',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(),
                child: const Text(
                  'Cancel',
                  style: TextStyle(
                    color: BhojanColors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _placeOrderLocally(
    BuildContext context,
    CustomerOrder customerOrder,
    String orderId,
    String kitchenName, {
    bool isPendingPayment = false,
    PaymentClaimStatus? claimStatus,
  }) async {
    // Prevent repeated taps from dispatching duplicate persistence for the
    // same canonical order. A retry after a failed persistence reuses the
    // same order ID and is still allowed, because _placingOrderId is reset
    // in both terminal outcomes below.
    if (_placingOrderId == orderId) return;
    _placingOrderId = orderId;

    final completer = Completer<OrderPlaceResult>();
    if (mounted) {
      context.read<OrdersBloc>().add(
            OrderPlaceRequested(customerOrder, completer.complete),
          );
    }

    final result = await completer.future;

    if (!mounted) return;
    if (result.persisted) {
      // Local persistence confirmed. Only now is the persistent attempt ID
      // resolved and safe to clear for both authenticated and guest checkouts.
      _guestCheckoutConfirmed = false;
      _guestCheckoutInFlight = false;
      unawaited(sl<PreferencesService>().clearCheckoutAttemptId());
      _placingOrderId = null;
      _showOrderConfirmedDialog(
        context, orderId, kitchenName,
        isPendingPayment: isPendingPayment,
        claimStatus: claimStatus,
      );
    } else {
      // Persistence failed. Keep the attempt ID and the canonical backend
      // order ID so the customer can retry without creating a duplicate.
      _guestCheckoutConfirmed = false;
      _guestCheckoutInFlight = false;
      _placingOrderId = null;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Order saved on the server but not on this device. '
              'Your attempt ID is kept so retrying does not create a duplicate.'),
          duration: Duration(seconds: 4),
        ),
      );
    }
  }

  List<Map<String, dynamic>> _getAvailablePaymentMethods(String? kitchenId) {
    if (_serverPaymentMethods != null && _serverPaymentMethods!.isNotEmpty) {
      final allowed = _paymentMethods
          .where((m) => _serverPaymentMethods!.contains(m['id']))
          .toList();
      if (allowed.isNotEmpty) return allowed;
    }
    if (kitchenId != null && kitchenId.contains('pune')) {
      return _paymentMethods
          .where((m) => m['id'] == 'upi' || m['id'] == 'cod')
          .toList();
    }
    return _paymentMethods;
  }

  void _showUpiVerificationSheet({
    required BuildContext context,
    required String orderId,
    String? orderNumber,
    required int total,
    required String upiUrl,
    required String kitchenId,
    required String kitchenName,
    required String kitchenAddress,
    required Kitchen? kitchen,
    required CartState state,
    String? guestTrackingToken,
  }) {
    final utrController = TextEditingController();
    bool isVerifying = false;

    String payeeVpa = '';
    try {
      final uri = Uri.parse(upiUrl);
      if (uri.queryParameters.containsKey('pa') &&
          uri.queryParameters['pa']!.isNotEmpty) {
        payeeVpa = uri.queryParameters['pa']!;
      }
    } catch (_) {}
    // Block if no valid VPA from server — prevents using wrong tenant's payment
    if (payeeVpa.isEmpty) {
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: BhojanColors.scaffoldBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (bottomSheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final bottomPadding = MediaQuery.of(ctx).viewInsets.bottom;
            final qrUrl =
                'https://api.qrserver.com/v1/create-qr-code/?size=220x220&data=${Uri.encodeComponent(upiUrl)}';

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: bottomPadding + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Sheet Handle
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: BhojanColors.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: BhojanColors.primaryContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.account_balance_wallet,
                            color: BhojanColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Complete UPI Payment',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: BhojanColors.onSurface,
                                ),
                              ),
                              Text(
                                'Awaiting verification from banking gateway',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: BhojanColors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () => Navigator.pop(bottomSheetCtx),
                        ),
                      ],
                    ),
                    const Divider(height: 24, color: BhojanColors.outline),

                    // Amount & Merchant Box
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: BhojanColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: BhojanColors.outline, width: 0.8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                kitchenName,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: BhojanColors.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                orderNumber != null ? '#$orderNumber' : 'Order Ref: $orderId',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: BhojanColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '₹$total',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: BhojanColors.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // QR Code
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: BhojanColors.outline, width: 1),
                          boxShadow: BhojanDimens.cardShadow,
                        ),
                        child: Image.network(
                          qrUrl,
                          width: 160,
                          height: 160,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Container(
                            width: 160,
                            height: 160,
                            alignment: Alignment.center,
                            child: const Text(
                              'Scan UPI QR Code in your App',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Payee VPA with Copy Action
                    InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: payeeVpa));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                                'UPI ID $payeeVpa copied to clipboard!'),
                            backgroundColor: BhojanColors.primary,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: BhojanColors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'UPI ID: $payeeVpa',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: BhojanColors.primaryDark,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(Icons.copy,
                                size: 13, color: BhojanColors.primary),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Launch UPI App Button
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: const Text('Open UPI App (GPay / PhonePe)'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: BhojanColors.primary,
                          side: const BorderSide(
                              color: BhojanColors.primary, width: 1.2),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          try {
                            await _platformChannel.invokeMethod(
                                'launchUpiIntent', {'upiUrl': upiUrl});
                          } catch (_) {}
                        },
                      ),
                    ),
                    const SizedBox(height: 14),

                    // UTR Reference Input
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: BhojanColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: BhojanColors.outline, width: 0.8),
                      ),
                      child: TextField(
                        controller: utrController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          hintText: 'Enter 12-digit UTR / UPI Ref (Optional)',
                          hintStyle: TextStyle(
                              fontSize: 12, color: BhojanColors.textMuted),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Verify & Complete Button
                    BhojanButton(
                      label: isVerifying
                          ? 'Verifying with Bank...'
                          : 'I Have Paid • Confirm Order',
                      icon: Icons.check_circle_outline,
                      isLoading: isVerifying,
                      onPressed: () async {
                        setSheetState(() => isVerifying = true);

                        final customerPhone =
                            FirebaseAuth.instance.currentUser?.phoneNumber ?? '';

                        // Submit the payment claim through the OrdersBloc so the
                        // outcome is observed. A network failure is NOT a
                        // payment failure: the claim was never received, so the
                        // order stays pending and the customer can retry with the
                        // same order ID. Only a verified claim may show success.
                        final completer = Completer<PaymentClaimResult>();
                        if (context.mounted) {
                          context.read<OrdersBloc>().add(
                                OrderPaymentClaimRequested(
                                  orderId,
                                  customerPhone,
                                  utrController.text.trim().isEmpty
                                      ? null
                                      : utrController.text.trim(),
                                  completer.complete,
                                ),
                              );
                        }
                        final claim = await completer.future;

                        if (claim.status == PaymentClaimStatus.verified || claim.status == PaymentClaimStatus.pending) {
                          // Claim recorded. Persist the canonical order locally
                          // with the guest-tracking token from /place and the
                          // claim outcome.
                          final customerOrder = CustomerOrder(
                            id: orderId,
                            orderNumber: orderNumber,
                            kitchenPhone: kitchen?.phone ?? '918885668863',
                            kitchenId: kitchenId,
                            kitchenName: kitchenName,
                            kitchenAddress: kitchenAddress,
                            items: state.items
                                .map((item) => CustomerOrderItem(
                                      id: item.dishId,
                                      name: item.name,
                                      qty: item.quantity,
                                      price: item.unitPrice,
                                      isVeg: item.isVeg,
                                      portion: item.customizationSummary,
                                    ))
                                .toList(),
                            total: total,
                            status: 'pending_payment',
                            statusStep: 0,
                            eta: _isAsapSelected
                                ? 'Arriving in ${kitchen?.etaText ?? '25-30 mins'}'
                                : 'Scheduled: $_selectedSlotString',
                            paymentMode: 'UPI (Awaiting Verification)',
                            deliveryAddress: _selectedAddress,
                            createdAt: DateTime.now(),
                            customerId:
                                FirebaseAuth.instance.currentUser?.uid,
                            customerName:
                                FirebaseAuth.instance.currentUser?.displayName ??
                                    null,
                            customerPhone:
                                FirebaseAuth.instance.currentUser?.phoneNumber,
                            guestTrackingToken: guestTrackingToken,
                            paymentClaimStatus: claim.status,
                          );

                          if (context.mounted) {
                            context
                                .read<CartBloc>()
                                .add(const ClearCartRequested());
                            _placeOrderLocally(
                                context, customerOrder, orderId, kitchenName,
                                isPendingPayment: true,
                                claimStatus: claim.status,
                            );
                          }
                          if (mounted) {
                            Navigator.pop(bottomSheetCtx);
                          }
                        } else {
                          // Claim failed or was never sent. Keep the canonical
                          // order ID and tracking info; do not show success.
                          setSheetState(() {
                            isVerifying = false;
                          });
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(claim.message != null &&
                                        claim.message!.isNotEmpty
                                    ? 'Payment claim failed: ${claim.message}'
                                    : 'Payment claim failed. Your order ID is '
                                        'kept; retry payment verification from Orders.'),
                                duration: const Duration(seconds: 4),
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showOrderConfirmedDialog(
      BuildContext context, String orderId, String kitchenName,
      {bool isPendingPayment = false, PaymentClaimStatus? claimStatus}) {
    // The canonical order has been persisted locally (OrdersBloc received
    // OrderPlaceRequested). Clear the attempt ID so the next checkout
    // mints a fresh UUID; the completed order is no longer tied to this attempt.
    _guestCheckoutConfirmed = false;
    _guestCheckoutInFlight = false;
    final prefs = sl<PreferencesService>();
    unawaited(prefs.clearCheckoutAttemptId());
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: BhojanColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: isPendingPayment
                      ? BhojanColors.goldContainer
                      : BhojanColors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isPendingPayment
                      ? Icons.hourglass_top_outlined
                      : Icons.check_circle_outline,
                  size: 38,
                  color: isPendingPayment
                      ? BhojanColors.goldDark
                      : BhojanColors.primary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isPendingPayment
                    ? 'Order Placed • Verification Pending'
                    : 'Order Placed Successfully!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: BhojanColors.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isPendingPayment
                    ? 'Your order from $kitchenName was placed with reference #$orderId. Your UPI payment is awaiting verification by the restaurant POS.'
                    : 'Your meal from $kitchenName is being prepared fresh.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: BhojanColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: BhojanColors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Order ID: $orderId',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: BhojanColors.primaryDark,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              BhojanButton(
                label: 'Track Live Order',
                onPressed: () {
                  Navigator.pop(dialogCtx);
                  context.push('/tracking/$orderId');
                },
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogCtx);
                  context.go(AppRoutes.home);
                },
                child: const Text(
                  'Back to Home',
                  style: TextStyle(
                    color: BhojanColors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

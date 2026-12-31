import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/routes/app_router.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/preferences_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/widgets/bhojan_button.dart';
import '../../../../core/widgets/veg_badge.dart';
import '../../../checkout/domain/checkout_quote_coordinator.dart';
import '../../../checkout/presentation/widgets/compact_checkout_footer.dart';
import '../../../home/presentation/widgets/location_selector_sheet.dart';
import '../../../kitchen/data/repositories/kitchen_repository.dart';
import '../../../kitchen/domain/entities/kitchen.dart';
import '../../domain/entities/cart_item.dart';
import '../bloc/cart_bloc.dart';
import '../bloc/cart_event.dart';
import '../bloc/cart_state.dart';
import '../widgets/coupon_bottom_sheet.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  bool _noCutlery = true;
  bool _avoidCalling = false;
  String _etaText = '25-35m';
  Kitchen? _currentKitchen;

  final List<Map<String, dynamic>> _frequentlyAdded = [
    {
      'id': 'extra-lime-soda',
      'name': 'Fresh Lime Mint Soda',
      'price': 40,
      'isVeg': true,
      'image':
          'https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?w=300',
    },
    {
      'id': 'extra-banana-chips',
      'name': 'Crispy Kerala Banana Chips (100g)',
      'price': 50,
      'isVeg': true,
      'image':
          'https://images.unsplash.com/photo-1589301760014-d929f3979dbc?w=300',
    },
    {
      'id': 'extra-payasam',
      'name': 'Ada Pradhaman Payasam Cup',
      'price': 60,
      'isVeg': true,
      'image':
          'https://images.unsplash.com/photo-1546833999-b9f581a1996d?w=300',
    },
  ];

  @override
  void initState() {
    super.initState();
    final saved = sl<PreferencesService>().getActiveAddress();
    if (saved.isEmpty) {
      final savedList = sl<PreferencesService>().getSavedAddresses();
      if (savedList.isNotEmpty &&
          savedList.first['address'] != null &&
          savedList.first['address']!.isNotEmpty) {
        final firstAddr = savedList.first['address']!;
        sl<PreferencesService>().setActiveAddress(firstAddr);
        if (savedList.first['lat'] != null && savedList.first['lng'] != null) {
          final slat = double.tryParse(savedList.first['lat']!);
          final slng = double.tryParse(savedList.first['lng']!);
          if (slat != null && slng != null && (slat != 0.0 || slng != 0.0)) {
            sl<PreferencesService>().setActiveCoordinates(slat, slng);
          }
        }
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        _loadKitchenContext();
      }
    });
  }

  Future<void> _loadKitchenContext() async {
    final cartState = context.read<CartBloc>().state;
    if (cartState.kitchenId != null) {
      try {
        final k = await sl<KitchenRepository>().getKitchenById(cartState.kitchenId!);
        if (k != null && mounted) {
          setState(() {
            _currentKitchen = k;
            _etaText = k.etaText.isNotEmpty ? k.etaText : '25-30 mins';
          });
          await _syncDeliveryQuote();
        }
      } catch (_) {}
    }
  }

  static double? _computeDistanceKm(double lat1, double lng1, Kitchen? kitchen) {
    final kLat = kitchen?.lat;
    final kLng = kitchen?.lng;
    if (kLat == null || kLng == null || (kLat == 0.0 && kLng == 0.0)) return null;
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

  Future<void> _syncDeliveryQuote() async {
    if (!mounted) return;
    final cartBloc = context.read<CartBloc>();
    final cartState = cartBloc.state;
    if (cartState.isEmpty) return;

    final userCoords = sl<PreferencesService>().getActiveCoordinates();
    double? dist;
    if (userCoords != null &&
        userCoords['lat'] != null &&
        userCoords['lng'] != null &&
        (userCoords['lat'] != 0.0 || userCoords['lng'] != 0.0)) {
      dist = _computeDistanceKm(
          userCoords['lat']!, userCoords['lng']!, _currentKitchen);
    } else if (_currentKitchen?.distanceKm != null &&
        _currentKitchen!.distanceKm > 0) {
      dist = _currentKitchen!.distanceKm;
    }

    if (dist != null) {
      cartBloc.add(UpdateCartDistanceRequested(distanceKm: dist));
    }

    if (userCoords != null &&
        userCoords['lat'] != null &&
        userCoords['lng'] != null &&
        cartState.kitchenId != null) {
      try {
        final dio = sl<Dio>();
        final resp = await dio.post(
          '/api/marketplace/checkout/prepare',
          data: {
            'restaurantId': cartState.kitchenId,
            'orderType': 'delivery',
            'deliveryType': 'asap',
            'deliveryTimeSlot': '',
            if (cartState.promoCode != null && cartState.promoCode!.isNotEmpty)
              'couponCode': cartState.promoCode,
            'deliveryAddress': {
              'lat': userCoords['lat'],
              'lng': userCoords['lng'],
            },
            'lines': cartState.items
                .map((i) => {
                      'itemId': i.dishId,
                      'quantity': i.quantity,
                    })
                .toList(),
          },
          options: Options(receiveTimeout: const Duration(seconds: 15)),
        );
        if (resp.statusCode == 200 && resp.data is Map && mounted) {
          final data = resp.data as Map;
          Map<String, dynamic>? quote;
          if (data['value'] is Map && (data['value'] as Map)['quote'] is Map) {
            quote = Map<String, dynamic>.from(
                (data['value'] as Map)['quote'] as Map);
          } else if (data['data'] is Map &&
              (data['data'] as Map)['quote'] is Map) {
            quote = Map<String, dynamic>.from(
                (data['data'] as Map)['quote'] as Map);
          } else if (data['quote'] is Map) {
            quote = Map<String, dynamic>.from(data['quote'] as Map);
          }

          if (quote != null &&
              CheckoutQuoteCoordinator.isValidQuoteEnvelope(quote) &&
              !CheckoutQuoteCoordinator.isQuoteUnserviceable(quote)) {
            quote['expiresAt'] ??= DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 5))
                .toIso8601String();
            final serverDelFee = (quote['deliveryFee'] as num?)?.toInt();
            final serverPackFee = (quote['packagingFee'] as num?)?.toInt();
            final serverGst = (quote['gstAmount'] as num?)?.round();
            final serverTotal = (quote['grandTotal'] as num?)?.toInt();

            cartBloc.add(UpdateCartDistanceRequested(
              distanceKm: dist,
              serverDeliveryFee: serverDelFee,
              serverPackagingFee: serverPackFee,
              serverGstAmount: serverGst,
              serverGrandTotal: serverTotal,
              serverQuote: quote,
            ));
          }
        }
      } catch (e) {
        debugPrint('[CartScreen] Server quote prepare notice: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BhojanColors.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: BhojanColors.surface,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: BhojanColors.onSurface),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.home);
            }
          },
        ),
        title: BlocBuilder<CartBloc, CartState>(
          builder: (context, state) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'My Cart',
                  style: TextStyle(
                    color: BhojanColors.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  state.isEmpty
                      ? 'No items selected'
                      : '${state.itemCount} Items • ${state.kitchenName ?? 'Home Kitchen'}',
                  style: const TextStyle(
                    color: BhojanColors.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: BhojanColors.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.bolt, color: BhojanColors.primary, size: 16),
                const SizedBox(width: 4),
                Text(
                  _etaText,
                  style: const TextStyle(
                    color: BhojanColors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: BlocBuilder<CartBloc, CartState>(
        builder: (context, directState) {
          if (directState.isEmpty) {
            return _buildEmptyCart(context);
          }
          return _buildCartHubContent(context, directState);
        },
      ),
      bottomNavigationBar: BlocBuilder<CartBloc, CartState>(
        builder: (context, state) {
          if (state.isEmpty) return const SizedBox.shrink();
          return _buildStickyBottomBar(context, state);
        },
      ),
    );
  }

  Widget _buildCartHubContent(
    BuildContext context,
    CartState directState,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 88),
      child: _buildCartContent(context, directState),
    );
  }

  Widget _buildEmptyCart(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(BhojanDimens.space32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: BhojanColors.primary.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 50,
                color: BhojanColors.primary,
              ),
            ),
            const SizedBox(height: BhojanDimens.space24),
            const Text(
              'Your Cart is Empty',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: BhojanColors.onSurface,
              ),
            ),
            const SizedBox(height: BhojanDimens.space8),
            const Text(
              'Good food is always cooking! Explore authentic regional home kitchens near you.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: BhojanColors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: BhojanDimens.space32),
            BhojanButton(
              label: 'Browse Home Kitchens',
              onPressed: () => context.go(AppRoutes.home),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCartContent(BuildContext context, CartState state) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 88),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ETA Banner
          Container(
            margin: const EdgeInsets.all(BhojanDimens.space16),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: BhojanColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: BhojanColors.outline),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: BhojanColors.vegGreen.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.schedule,
                    size: 16,
                    color: BhojanColors.vegGreen,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(
                          fontSize: 13, color: BhojanColors.onSurface),
                      children: [
                        const TextSpan(text: 'Delivering to '),
                        TextSpan(
                          text: sl<PreferencesService>()
                                  .getActiveAddress()
                                  .isNotEmpty
                              ? sl<PreferencesService>().getActiveAddress()
                              : 'Set Delivery Location',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: BhojanColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Restaurant Header Card
          Container(
            margin:
                const EdgeInsets.symmetric(horizontal: BhojanDimens.space16),
            padding: const EdgeInsets.all(BhojanDimens.space16),
            decoration: BoxDecoration(
              color: BhojanColors.surface,
              borderRadius: BhojanDimens.roundedCard,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    'https://images.unsplash.com/photo-1556910103-1c02745aae4d?w=150',
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 48,
                      height: 48,
                      color: BhojanColors.outline,
                      child: const Icon(Icons.restaurant,
                          color: BhojanColors.onSurfaceVariant),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.kitchenName ?? "Ammachi's Authentic Kitchen",
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: BhojanColors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Row(
                        children: [
                          Icon(Icons.verified,
                              size: 14, color: BhojanColors.vegGreen),
                          SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '100% Home Kitchen • 1.2 km',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: BhojanColors.onSurfaceVariant),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    if (state.kitchenId != null) {
                      context.push('/restaurant/${state.kitchenId}');
                    } else {
                      context.pop();
                    }
                  },
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.add,
                      size: 16, color: BhojanColors.primary),
                  label: const Text(
                    'Add more',
                    style: TextStyle(
                      color: BhojanColors.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: BhojanDimens.space16),

          // Items List
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: BhojanDimens.space16),
            child: Column(
              children: state.items
                  .map((item) => _buildCartItemCard(context, item))
                  .toList(),
            ),
          ),

          const SizedBox(height: BhojanDimens.space24),

          // Frequently Added Together
          _buildFrequentlyAddedSection(context, state),

          const SizedBox(height: BhojanDimens.space24),

          // Delivery Preferences
          _buildPreferencesSection(),

          const SizedBox(height: BhojanDimens.space24),

          // Promo Coupon
          _buildPromoCard(state),

          const SizedBox(height: BhojanDimens.space24),

          // Bill Summary
          _buildBillSummaryCard(state),

          const SizedBox(height: BhojanDimens.space24),

          // Delivery Address
          _buildAddressCard(),
        ],
      ),
    );
  }

  Widget _buildCartItemCard(BuildContext context, CartItem item) {
    return Container(
      margin: const EdgeInsets.only(bottom: BhojanDimens.space8),
      padding: const EdgeInsets.all(BhojanDimens.space16),
      decoration: BoxDecoration(
        color: BhojanColors.surface,
        borderRadius: BhojanDimens.roundedCard,
        border: Border.all(color: BhojanColors.outline.withOpacity(0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VegBadge(isVeg: item.isVeg, size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: BhojanColors.onSurface,
                  ),
                ),
                if (item.customizationSummary != null &&
                    item.customizationSummary!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    item.customizationSummary!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: BhojanColors.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  '₹${item.totalPrice}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: BhojanColors.onSurface,
                  ),
                ),
              ],
            ),
          ),
          // Stepper & Delete
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: BhojanColors.scaffoldBackground,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: BhojanColors.outline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: () {
                        context.read<CartBloc>().add(
                              UpdateQuantityRequested(
                                item.id,
                                item.quantity - 1,
                              ),
                            );
                      },
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Icon(Icons.remove,
                            size: 16, color: BhojanColors.primary),
                      ),
                    ),
                    Text(
                      '${item.quantity}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: BhojanColors.onSurface,
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        context.read<CartBloc>().add(
                              UpdateQuantityRequested(
                                item.id,
                                item.quantity + 1,
                              ),
                            );
                      },
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Icon(Icons.add,
                            size: 16, color: BhojanColors.primary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: () {
                  context
                      .read<CartBloc>()
                      .add(RemoveFromCartRequested(item.id));
                },
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.delete_outline,
                      size: 18, color: BhojanColors.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFrequentlyAddedSection(BuildContext context, CartState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: BhojanDimens.space16),
          child: Text(
            'Frequently Added Together',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: BhojanColors.onSurface,
            ),
          ),
        ),
        const SizedBox(height: BhojanDimens.space8),
        SizedBox(
          height: 145,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding:
                const EdgeInsets.symmetric(horizontal: BhojanDimens.space16),
            itemCount: _frequentlyAdded.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final item = _frequentlyAdded[index];
              return Container(
                width: 140,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: BhojanColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: BhojanColors.outline.withOpacity(0.5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        item['image'] as String,
                        width: double.infinity,
                        height: 60,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          height: 60,
                          color: BhojanColors.outline,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item['name'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: BhojanColors.onSurface,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '₹${item['price']}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: BhojanColors.onSurface,
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            context.read<CartBloc>().add(
                                  AddToCartRequested(
                                    CartItem(
                                      id: '${item['id']}_${DateTime.now().millisecondsSinceEpoch}',
                                      dishId: item['id'] as String,
                                      name: item['name'] as String,
                                      unitPrice: item['price'] as int,
                                      quantity: 1,
                                      isVeg: item['isVeg'] as bool,
                                      kitchenId:
                                          state.kitchenId ?? 'ammachis_kitchen',
                                      kitchenName: state.kitchenName ??
                                          "Ammachi's Authentic Kitchen",
                                    ),
                                  ),
                                );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Added ${item['name']} to cart'),
                                duration: const Duration(seconds: 1),
                              ),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: BhojanColors.primary.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              '+ ADD',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: BhojanColors.primary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPreferencesSection() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: BhojanDimens.space16),
      child: Material(
        color: BhojanColors.surface,
        borderRadius: BhojanDimens.roundedCard,
        clipBehavior: Clip.antiAlias,
        child: Container(
          padding: const EdgeInsets.all(BhojanDimens.space16),
          decoration: BoxDecoration(
            borderRadius: BhojanDimens.roundedCard,
            border: Border.all(color: BhojanColors.outline.withOpacity(0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          const Text(
            'Delivery & Eco Preferences',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: BhojanColors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              "Don't send plastic cutlery",
              style: TextStyle(fontSize: 13, color: BhojanColors.onSurface),
            ),
            subtitle: const Text(
              'Help save the environment with every home meal',
              style:
                  TextStyle(fontSize: 11, color: BhojanColors.onSurfaceVariant),
            ),
            value: _noCutlery,
            activeColor: BhojanColors.vegGreen,
            onChanged: (val) => setState(() => _noCutlery = val ?? false),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              'Avoid calling & ringing door bell',
              style: TextStyle(fontSize: 13, color: BhojanColors.onSurface),
            ),
            subtitle: const Text(
              'Leave packet at the door / security gate',
              style:
                  TextStyle(fontSize: 11, color: BhojanColors.onSurfaceVariant),
            ),
            value: _avoidCalling,
            activeColor: BhojanColors.primary,
            onChanged: (val) => setState(() => _avoidCalling = val ?? false),
          ),
        ],
      ),
    ),
  ),
);
  }

  Widget _buildPromoCard(CartState state) {
    final hasCoupon = state.promoCode != null && state.promoCode!.isNotEmpty;

    if (hasCoupon) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: BhojanDimens.space16),
        padding: const EdgeInsets.all(BhojanDimens.space16),
        decoration: BoxDecoration(
          color: BhojanColors.vegGreen.withValues(alpha: 0.08),
          borderRadius: BhojanDimens.roundedCard,
          border: Border.all(color: BhojanColors.vegGreen.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.local_offer, color: BhojanColors.vegGreen, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${state.promoCode} Applied',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: BhojanColors.vegGreen,
                    ),
                  ),
                  Text(
                    'You saved ₹${state.effectiveDiscount} on this order!',
                    style: TextStyle(
                      fontSize: 12,
                      color: BhojanColors.onSurfaceVariant.withValues(alpha: 0.9),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () {
                CouponBottomSheet.show(
                  context,
                  kitchenId: state.kitchenId ?? '',
                  kitchenSlug: _currentKitchen?.slug,
                );
              },
              child: const Text(
                'CHANGE',
                style: TextStyle(
                  color: BhojanColors.primary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: BhojanDimens.space16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: BhojanColors.surface,
        borderRadius: BhojanDimens.roundedCard,
        border: Border.all(color: BhojanColors.outline.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: BhojanColors.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.discount_outlined, color: BhojanColors.primary, size: 18),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Apply Coupon / View Offers',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: BhojanColors.onSurface,
                  ),
                ),
                Text(
                  'Save more with authentic kitchen coupons',
                  style: TextStyle(
                    fontSize: 11,
                    color: BhojanColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              CouponBottomSheet.show(
                context,
                kitchenId: state.kitchenId ?? '',
                kitchenSlug: _currentKitchen?.slug,
              );
            },
            child: const Text(
              'APPLY',
              style: TextStyle(
                color: BhojanColors.primary,
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBillSummaryCard(CartState state) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: BhojanDimens.space16),
      padding: const EdgeInsets.all(BhojanDimens.space16),
      decoration: BoxDecoration(
        color: BhojanColors.surface,
        borderRadius: BhojanDimens.roundedCard,
        border: Border.all(color: BhojanColors.outline.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Bill Details',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: BhojanColors.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          _buildBillRow('Item Total', '₹${state.subtotal}'),
          const SizedBox(height: 8),
          _buildBillRow(
            state.distanceKm != null
                ? 'Delivery Fee (${state.distanceKm!.toStringAsFixed(1)} km)'
                : 'Delivery Fee',
            (state.distanceKm != null && state.deliveryFee == 0)
                ? 'FREE'
                : '₹${state.deliveryFee}',
            isFree: (state.distanceKm != null && state.deliveryFee == 0),
          ),
          const SizedBox(height: 8),
          _buildBillRow('Homestyle Packaging Fee', '₹${state.packagingFee}'),
          const SizedBox(height: 8),
          _buildBillRow('Govt. Taxes & GST (${state.billingConfig.gstPercent}%)',
              '₹${state.gstAmount.toStringAsFixed(0)}'),
          if (state.effectiveDiscount > 0) ...[
            const SizedBox(height: 8),
            _buildBillRow(
              'Coupon Discount (${state.promoCode})',
              '-₹${state.effectiveDiscount}',
              isDiscount: true,
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(color: BhojanColors.outline),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'To Pay',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: BhojanColors.onSurface,
                ),
              ),
              Text(
                '₹${state.grandTotal}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: BhojanColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: BhojanColors.vegGreen.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.celebration,
                    size: 16, color: BhojanColors.vegGreen),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    (state.distanceKm != null && state.deliveryFee == 0)
                        ? 'You are saving ₹${state.effectiveDiscount + 40} with FREE delivery!'
                        : state.effectiveDiscount > 0
                            ? 'You are saving ₹${state.effectiveDiscount} with coupon discount!'
                            : 'Authentic home food prepared fresh on order.',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: BhojanColors.vegGreen,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBillRow(String label, String value,
      {bool isFree = false, bool isDiscount = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
              fontSize: 13, color: BhojanColors.onSurfaceVariant),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isFree
                ? BhojanColors.vegGreen
                : isDiscount
                    ? BhojanColors.vegGreen
                    : BhojanColors.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _buildAddressCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: BhojanDimens.space16),
      padding: const EdgeInsets.all(BhojanDimens.space16),
      decoration: BoxDecoration(
        color: BhojanColors.surface,
        borderRadius: BhojanDimens.roundedCard,
        border: Border.all(color: BhojanColors.outline.withOpacity(0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: BhojanColors.primary.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child:
                const Icon(Icons.home, color: BhojanColors.primary, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Text(
                      'Delivery Address',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: BhojanColors.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  sl<PreferencesService>().getActiveAddress().isNotEmpty
                      ? sl<PreferencesService>().getActiveAddress()
                      : 'No address set. Tap CHANGE to set location.',
                  style: const TextStyle(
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
                currentAddress: sl<PreferencesService>().getActiveAddress(),
                onAddressSelected: (newAddr) {
                  setState(() {});
                  _syncDeliveryQuote();
                },
              );
            },
            child: const Text(
              'CHANGE',
              style: TextStyle(
                color: BhojanColors.primary,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStickyBottomBar(BuildContext context, CartState state) {
    return CompactOrderFooter(
      totalAmount: state.grandTotal,
      subtitle: '${state.itemCount} ${state.itemCount == 1 ? "dish" : "dishes"} in order',
      ctaLabel: 'Proceed to Checkout',
      ctaIcon: Icons.arrow_forward_rounded,
      onPressed: () => context.push(AppRoutes.checkout),
    );
  }
}

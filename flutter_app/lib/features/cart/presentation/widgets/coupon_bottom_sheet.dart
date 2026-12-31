import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/bhojan_food_loader.dart';
import '../bloc/cart_bloc.dart';
import '../bloc/cart_event.dart';

class CouponBottomSheet extends StatefulWidget {
  final String kitchenId;
  final String? kitchenSlug;

  const CouponBottomSheet({
    super.key,
    required this.kitchenId,
    this.kitchenSlug,
  });

  static Future<void> show(
    BuildContext context, {
    required String kitchenId,
    String? kitchenSlug,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BlocProvider.value(
        value: BlocProvider.of<CartBloc>(context),
        child: CouponBottomSheet(
          kitchenId: kitchenId,
          kitchenSlug: kitchenSlug,
        ),
      ),
    );
  }

  @override
  State<CouponBottomSheet> createState() => _CouponBottomSheetState();
}

class _CouponBottomSheetState extends State<CouponBottomSheet> {
  final TextEditingController _codeController = TextEditingController();
  bool _isLoadingOffers = true;
  bool _isValidating = false;
  String? _errorMessage;
  List<Map<String, dynamic>> _availableOffers = [];

  @override
  void initState() {
    super.initState();
    _loadTenantOffers();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadTenantOffers() async {
    setState(() {
      _isLoadingOffers = true;
      _errorMessage = null;
    });

    try {
      final dio = sl<Dio>();
      final slug = widget.kitchenSlug ?? widget.kitchenId;
      final response = await dio.get('/api/marketplace/restaurants/$slug/offers');

      if (response.statusCode == 200 && response.data is Map) {
        final data = response.data['data'] ?? response.data;
        final List<Map<String, dynamic>> collected = [];

        if (data['promoCodes'] is List) {
          for (final c in data['promoCodes']) {
            if (c is Map) {
              collected.add({
                'code': c['code']?.toString() ?? '',
                'title': c['discountLabel']?.toString() ?? 'Special Offer',
                'description': c['minOrder'] != null && (c['minOrder'] as num) > 0
                    ? 'Valid on orders above ₹${c['minOrder']}'
                    : 'Valid on this order',
                'minOrder': c['minOrder'] ?? 0,
              });
            }
          }
        }

        if (data['offers'] is List) {
          for (final off in data['offers']) {
            if (off is Map && off['couponCode'] != null && off['couponCode'].toString().isNotEmpty) {
              final existing = collected.any((x) => x['code'] == off['couponCode']);
              if (!existing) {
                collected.add({
                  'code': off['couponCode'].toString(),
                  'title': off['title']?.toString() ?? 'Special Offer',
                  'description': off['description']?.toString() ?? 'Exclusive kitchen savings',
                  'badge': off['badge']?.toString(),
                });
              }
            }
          }
        }

        if (mounted) {
          setState(() {
            _availableOffers = collected;
            _isLoadingOffers = false;
          });
        }
      } else {
        if (mounted) setState(() => _isLoadingOffers = false);
      }
    } catch (e) {
      debugPrint('[CouponBottomSheet] Note loading offers: $e');
      if (mounted) setState(() => _isLoadingOffers = false);
    }
  }

  Future<void> _applyCouponCode(String rawCode) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) return;

    final cartBloc = context.read<CartBloc>();
    final cartState = cartBloc.state;
    if (cartState.isEmpty) return;

    setState(() {
      _isValidating = true;
      _errorMessage = null;
    });

    try {
      final dio = sl<Dio>();
      final quoteResp = await dio.post(
        '/api/marketplace/quote',
        data: {
          'restaurantId': widget.kitchenId,
          'orderType': 'delivery',
          'couponCode': code,
          'lines': cartState.items
              .map((i) => {
                    'itemId': i.dishId,
                    'quantity': i.quantity,
                    'unitPrice': i.unitPrice,
                    'name': i.name,
                  })
              .toList(),
        },
      );

      if (quoteResp.statusCode == 200 && quoteResp.data is Map) {
        final quoteData = quoteResp.data['data'] ?? quoteResp.data;
        final discountAmount = (quoteData['discountAmount'] as num?)?.toInt() ?? 0;

        if (discountAmount > 0) {
          cartBloc.add(ApplyCouponRequested(
            promoCode: code,
            discountAmount: discountAmount,
          ));

          if (mounted) {
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.check_circle_outline, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Text('Coupon $code applied! You save ₹$discountAmount'),
                  ],
                ),
                backgroundColor: BhojanColors.vegGreen,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          return;
        } else {
          setState(() {
            _isValidating = false;
            _errorMessage = 'Coupon did not reduce total. Check minimum order value.';
          });
        }
      } else {
        setState(() {
          _isValidating = false;
          _errorMessage = 'Invalid coupon code for this kitchen.';
        });
      }
    } on DioException catch (dioErr) {
      String msg = 'Failed to apply coupon.';
      if (dioErr.response?.data is Map && dioErr.response?.data['error'] != null) {
        msg = dioErr.response?.data['error']['message'] ?? msg;
      }
      setState(() {
        _isValidating = false;
        _errorMessage = msg;
      });
    } catch (e) {
      setState(() {
        _isValidating = false;
        _errorMessage = 'Could not validate coupon. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final cartState = context.watch<CartBloc>().state;
    final currentCode = cartState.promoCode;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.82,
      ),
      margin: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: BhojanColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle bar
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: BhojanColors.outline.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.local_offer_outlined, color: BhojanColors.primary, size: 22),
                  const SizedBox(width: 10),
                  const Text(
                    'Coupons & Offers',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: BhojanColors.onSurface,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, color: BhojanColors.onSurfaceVariant, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: BhojanColors.outline),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  // Enter coupon code row
                  Container(
                    decoration: BoxDecoration(
                      color: BhojanColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _errorMessage != null
                            ? BhojanColors.terracotta
                            : BhojanColors.outline.withValues(alpha: 0.6),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _codeController,
                            textCapitalization: TextCapitalization.characters,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: BhojanColors.onSurface,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Enter coupon code',
                              hintStyle: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w400,
                                letterSpacing: 0,
                                color: BhojanColors.onSurfaceVariant,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                            ),
                            onSubmitted: _applyCouponCode,
                          ),
                        ),
                        if (_isValidating)
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation(BhojanColors.primary),
                            ),
                          )
                        else
                          TextButton(
                            onPressed: () => _applyCouponCode(_codeController.text),
                            child: const Text(
                              'APPLY',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: BhojanColors.primary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, size: 14, color: BhojanColors.terracotta),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: BhojanColors.terracotta,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Currently applied banner
                  if (currentCode != null && currentCode.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: BhojanColors.vegGreen.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: BhojanColors.vegGreen.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle, color: BhojanColors.vegGreen, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$currentCode is Applied',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: BhojanColors.vegGreen,
                                  ),
                                ),
                                Text(
                                  'Saving ₹${cartState.discountAmount} on this order',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: BhojanColors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              context.read<CartBloc>().add(const RemoveCouponRequested());
                              Navigator.pop(context);
                            },
                            child: const Text(
                              'REMOVE',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: BhojanColors.terracotta,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),
                  const Text(
                    'AVAILABLE OFFERS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: BhojanColors.onSurfaceVariant,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (_isLoadingOffers)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: BhojanFoodLoader(
                          size: 38,
                          message: 'Checking kitchen offers...',
                        ),
                      ),
                    )
                  else if (_availableOffers.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      alignment: Alignment.center,
                      child: Text(
                        'No public coupons available for this kitchen right now.\nYou can still enter a valid promo code above!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: BhojanColors.onSurfaceVariant.withValues(alpha: 0.8),
                          height: 1.4,
                        ),
                      ),
                    )
                  else
                    ..._availableOffers.map((offer) {
                      final code = offer['code']?.toString() ?? '';
                      final isApplied = currentCode?.toUpperCase() == code.toUpperCase();

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: BhojanColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isApplied
                                ? BhojanColors.vegGreen
                                : BhojanColors.outline.withValues(alpha: 0.6),
                            width: isApplied ? 1.4 : 0.8,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: BhojanColors.primary.withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.discount_outlined,
                                size: 16,
                                color: BhojanColors.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        code,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: BhojanColors.onSurface,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                      if (offer['badge'] != null) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: BhojanColors.goldAccent.withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            offer['badge'].toString(),
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                              color: BhojanColors.goldDark,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    offer['title']?.toString() ?? '',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: BhojanColors.onSurface,
                                    ),
                                  ),
                                  if (offer['description'] != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      offer['description'].toString(),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: BhojanColors.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (isApplied)
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                child: Text(
                                  'APPLIED',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: BhojanColors.vegGreen,
                                  ),
                                ),
                              )
                            else
                              TextButton(
                                onPressed: () => _applyCouponCode(code),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                ),
                                child: const Text(
                                  'APPLY',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: BhojanColors.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

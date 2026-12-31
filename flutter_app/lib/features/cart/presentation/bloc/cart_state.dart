import 'package:equatable/equatable.dart';
import '../../domain/entities/cart_item.dart';
import '../../../../features/checkout/domain/billing_config.dart';

class CartState extends Equatable {
  final List<CartItem> items;
  final String? kitchenId;
  final String? kitchenName;
  final String? promoCode;
  final int discountAmount;
  final BillingConfig billingConfig;
  final double? distanceKm;
  final int? serverDeliveryFee;
  final int? serverPackagingFee;
  final int? serverGstAmount;
  final int? serverGrandTotal;
  final Map<String, dynamic>? serverQuote;

  const CartState({
    this.items = const [],
    this.kitchenId,
    this.kitchenName,
    this.promoCode,
    this.discountAmount = 0,
    this.billingConfig = const BillingConfig(),
    this.distanceKm,
    this.serverDeliveryFee,
    this.serverPackagingFee,
    this.serverGstAmount,
    this.serverGrandTotal,
    this.serverQuote,
  });

  bool get isEmpty => items.isEmpty;
  int get itemCount => items.fold(0, (sum, i) => sum + i.quantity);
  int get subtotal => items.fold(0, (sum, i) => sum + i.totalPrice);

  // Tenant-authoritative getters — delegate to BillingConfig so the
  // checkout display always matches the server's calculation policy.
  int get deliveryFee {
    if (subtotal == 0) return 0;
    if (serverDeliveryFee != null) return serverDeliveryFee!;
    if (distanceKm == null) {
      // Never assume distance 0.0 (FREE) when location is unresolved.
      // Default to the tenant's base delivery fee (₹40).
      return billingConfig.baseDeliveryFee;
    }
    final fee = billingConfig.deliveryFeeForDistance(distanceKm!);
    if (fee < 0) {
      // Outside standard radius, default to tenant base delivery fee, never ₹0 (FREE).
      return billingConfig.baseDeliveryFee;
    }
    return fee;
  }

  int get packagingFee =>
      serverPackagingFee ?? billingConfig.packagingFeeFor(subtotal);

  int get gstAmount =>
      serverGstAmount ?? billingConfig.gstAmountOn(subtotal);

  int get effectiveDiscount => discountAmount;

  /// Authoritative total from tenant billing config or server quote.
  /// This is what the cart & checkout screen display — no other code recalculates.
  int get grandTotal {
    if (subtotal == 0) return 0;
    if (serverGrandTotal != null && serverGrandTotal! > 0) {
      return serverGrandTotal!;
    }
    return subtotal +
        deliveryFee +
        packagingFee +
        gstAmount -
        effectiveDiscount;
  }

  /// Authoritative total computed from tenant billing config or server quote.
  int? authoritativeTotal() {
    if (subtotal == 0) return null;
    return grandTotal;
  }

  CartState copyWith({
    List<CartItem>? items,
    String? kitchenId,
    String? kitchenName,
    String? promoCode,
    int? discountAmount,
    BillingConfig? billingConfig,
    double? distanceKm,
    int? serverDeliveryFee,
    int? serverPackagingFee,
    int? serverGstAmount,
    int? serverGrandTotal,
    Map<String, dynamic>? serverQuote,
    bool clearPromo = false,
    bool clearServerQuote = false,
  }) {
    return CartState(
      items: items ?? this.items,
      kitchenId: kitchenId ?? this.kitchenId,
      kitchenName: kitchenName ?? this.kitchenName,
      promoCode: clearPromo ? null : (promoCode ?? this.promoCode),
      discountAmount: clearPromo ? 0 : (discountAmount ?? this.discountAmount),
      billingConfig: billingConfig ?? this.billingConfig,
      distanceKm: clearServerQuote ? null : (distanceKm ?? this.distanceKm),
      serverDeliveryFee: clearServerQuote ? null : (serverDeliveryFee ?? this.serverDeliveryFee),
      serverPackagingFee: clearServerQuote ? null : (serverPackagingFee ?? this.serverPackagingFee),
      serverGstAmount: clearServerQuote ? null : (serverGstAmount ?? this.serverGstAmount),
      serverGrandTotal: clearServerQuote ? null : (serverGrandTotal ?? this.serverGrandTotal),
      serverQuote: clearServerQuote ? null : (serverQuote ?? this.serverQuote),
    );
  }

  @override
  List<Object?> get props => [
        items,
        kitchenId,
        kitchenName,
        promoCode,
        discountAmount,
        billingConfig,
        distanceKm,
        serverDeliveryFee,
        serverPackagingFee,
        serverGstAmount,
        serverGrandTotal,
        serverQuote,
      ];
}

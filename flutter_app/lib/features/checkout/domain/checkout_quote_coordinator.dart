import 'package:flutter/foundation.dart';
import '../../cart/domain/entities/cart_item.dart';

/// Deterministic fingerprint of all inputs that affect backend checkout pricing.
@immutable
class CheckoutQuoteFingerprint {
  final String kitchenId;
  final String itemsKey;
  final String orderType;
  final String deliveryType;
  final String addressKey;
  final String promoCode;

  const CheckoutQuoteFingerprint({
    required this.kitchenId,
    required this.itemsKey,
    required this.orderType,
    required this.deliveryType,
    required this.addressKey,
    required this.promoCode,
  });

  factory CheckoutQuoteFingerprint.fromInputs({
    required String? kitchenId,
    required List<CartItem> items,
    String orderType = 'delivery',
    String deliveryType = 'asap',
    String? address,
    double? lat,
    double? lng,
    String? promoCode,
  }) {
    final sortedItems = List<CartItem>.from(items)
      ..sort((a, b) => a.dishId.compareTo(b.dishId));
    final itemsStr = sortedItems
        .map((i) => '${i.dishId}:${i.quantity}:${i.unitPrice}')
        .join('|');
    final coordStr = (lat != null && lng != null)
        ? '${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}'
        : '';
    final addrStr = '${(address ?? '').trim()}@$coordStr';

    return CheckoutQuoteFingerprint(
      kitchenId: (kitchenId ?? '').trim(),
      itemsKey: itemsStr,
      orderType: orderType.trim().toLowerCase(),
      deliveryType: deliveryType.trim().toLowerCase(),
      addressKey: addrStr,
      promoCode: (promoCode ?? '').trim().toUpperCase(),
    );
  }

  String get revision =>
      '$kitchenId|$orderType|$deliveryType|$promoCode|$addressKey|$itemsKey';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CheckoutQuoteFingerprint &&
          other.kitchenId == kitchenId &&
          other.itemsKey == itemsKey &&
          other.orderType == orderType &&
          other.deliveryType == deliveryType &&
          other.addressKey == addressKey &&
          other.promoCode == promoCode;

  @override
  int get hashCode => Object.hash(
        kitchenId,
        itemsKey,
        orderType,
        deliveryType,
        addressKey,
        promoCode,
      );
}

@immutable
class CheckoutQuoteSnapshot {
  final Map<String, dynamic> quote;
  final CheckoutQuoteFingerprint fingerprint;
  final int requestId;
  final DateTime createdAt;
  final DateTime expiresAt;

  const CheckoutQuoteSnapshot({
    required this.quote,
    required this.fingerprint,
    required this.requestId,
    required this.createdAt,
    required this.expiresAt,
  });

  int get subtotal => (quote['subtotal'] as num?)?.toInt() ?? 0;
  int get discountAmount => (quote['discountAmount'] as num?)?.toInt() ?? 0;
  int get deliveryFee => (quote['deliveryFee'] as num?)?.toInt() ?? 0;
  int get packagingFee => (quote['packagingFee'] as num?)?.toInt() ?? 0;
  int get gstAmount => (quote['gstAmount'] as num?)?.round() ?? 0;
  num get gstPercent => (quote['gstPercent'] as num?) ?? 0;
  int get grandTotal => (quote['grandTotal'] as num?)?.toInt() ?? 0;

  bool get isExpired => DateTime.now().toUtc().isAfter(expiresAt);

  bool isValidFor(CheckoutQuoteFingerprint current) =>
      !isExpired && fingerprint == current;

  int payableTotal({required int deliveryTip, required bool isCod}) {
    final safeTip = isCod && deliveryTip > 0 ? deliveryTip : 0;
    return grandTotal + safeTip;
  }

  int get expectedAmountPaise =>
      (((quote['grandTotal'] as num?) ?? 0) * 100).round();
}

@immutable
class CheckoutQuoteMetrics {
  final String cartRevision;
  final int quoteRequestId;
  final DateTime createdAt;
  final int subtotal;
  final int discount;
  final int deliveryFee;
  final int taxes;
  final int packaging;
  final int tip;
  final int payableTotal;
  final int responseMs;
  final bool staleDiscarded;

  const CheckoutQuoteMetrics({
    required this.cartRevision,
    required this.quoteRequestId,
    required this.createdAt,
    required this.subtotal,
    required this.discount,
    required this.deliveryFee,
    required this.taxes,
    required this.packaging,
    required this.tip,
    required this.payableTotal,
    required this.responseMs,
    required this.staleDiscarded,
  });
}

/// Manages monotonic quote requests and discards stale out-of-order responses.
class CheckoutQuoteCoordinator {
  int _latestRequestId = 0;
  int staleDiscardedCount = 0;
  CheckoutQuoteSnapshot? _confirmed;
  CheckoutQuoteMetrics? lastMetrics;
  String? lastError;

  CheckoutQuoteSnapshot? get confirmed => _confirmed;
  int get latestRequestId => _latestRequestId;

  static bool isValidQuoteEnvelope(Map<String, dynamic> quote) {
    return quote['subtotal'] is num &&
        quote['grandTotal'] is num &&
        quote['deliveryFee'] is num &&
        quote['packagingFee'] is num &&
        quote['gstAmount'] is num;
  }

  static bool isQuoteUnserviceable(Map<String, dynamic> quote) {
    if (quote['deliveryPending'] == true) return true;
    final decision = quote['deliveryDecision'];
    if (decision is Map && decision['status'] == 'UNAVAILABLE') {
      return true;
    }
    return false;
  }

  int beginRequest() {
    _latestRequestId += 1;
    lastError = null;
    return _latestRequestId;
  }

  void invalidate() {
    _latestRequestId += 1;
    _confirmed = null;
  }

  bool acceptResponse({
    required int requestId,
    required CheckoutQuoteFingerprint requestFingerprint,
    required CheckoutQuoteFingerprint currentFingerprint,
    required Map<String, dynamic> quote,
    required int responseMs,
    int tip = 0,
  }) {
    if (!isValidQuoteEnvelope(quote) || isQuoteUnserviceable(quote)) {
      return false;
    }
    if (requestId != _latestRequestId ||
        requestFingerprint != currentFingerprint) {
      staleDiscardedCount += 1;
      lastMetrics = CheckoutQuoteMetrics(
        cartRevision: currentFingerprint.revision,
        quoteRequestId: requestId,
        createdAt: DateTime.now().toUtc(),
        subtotal: (quote['subtotal'] as num?)?.toInt() ?? 0,
        discount: (quote['discountAmount'] as num?)?.toInt() ?? 0,
        deliveryFee: (quote['deliveryFee'] as num?)?.toInt() ?? 0,
        taxes: (quote['gstAmount'] as num?)?.round() ?? 0,
        packaging: (quote['packagingFee'] as num?)?.toInt() ?? 0,
        tip: tip,
        payableTotal: ((quote['grandTotal'] as num?)?.toInt() ?? 0) + tip,
        responseMs: responseMs,
        staleDiscarded: true,
      );
      return false;
    }

    final expiresStr = quote['expiresAt'] as String?;
    final expiresAt = expiresStr != null
        ? (DateTime.tryParse(expiresStr)?.toUtc() ??
            DateTime.now().toUtc().add(const Duration(minutes: 5)))
        : DateTime.now().toUtc().add(const Duration(minutes: 5));

    final snap = CheckoutQuoteSnapshot(
      quote: Map<String, dynamic>.from(quote),
      fingerprint: requestFingerprint,
      requestId: requestId,
      createdAt: DateTime.now().toUtc(),
      expiresAt: expiresAt,
    );
    _confirmed = snap;
    lastError = null;
    lastMetrics = CheckoutQuoteMetrics(
      cartRevision: currentFingerprint.revision,
      quoteRequestId: requestId,
      createdAt: snap.createdAt,
      subtotal: snap.subtotal,
      discount: snap.discountAmount,
      deliveryFee: snap.deliveryFee,
      taxes: snap.gstAmount,
      packaging: snap.packagingFee,
      tip: tip,
      payableTotal: snap.grandTotal + tip,
      responseMs: responseMs,
      staleDiscarded: false,
    );
    return true;
  }

  void recordFailure(int requestId, String message) {
    if (requestId == _latestRequestId) {
      lastError = message;
    }
  }
}

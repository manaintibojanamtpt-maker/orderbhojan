/// Outcome of a customer-side UPI payment-claim request.
///
/// The POS/backend remains the authority on whether a payment was actually
/// received. This enum only records what the customer's claim call resolved to,
/// so the UI can tell "payment pending verification" apart from "claim failed"
/// instead of showing both as a silent success.
enum PaymentClaimStatus {
  pending,
  verified,
  failed,
}

class DeliveryTrackingInfo {
  final String? partnerCode;
  final String? partnerName;
  final String? riderName;
  final String? riderPhone;
  final String? trackingUrl;
  final int? estimatedDeliveryMinutes;
  final String? deliveryInstructions;
  final String? assignmentStatus;
  final String? lastUpdatedAt;

  const DeliveryTrackingInfo({
    this.partnerCode,
    this.partnerName,
    this.riderName,
    this.riderPhone,
    this.trackingUrl,
    this.estimatedDeliveryMinutes,
    this.deliveryInstructions,
    this.assignmentStatus,
    this.lastUpdatedAt,
  });

  bool get isCleared => assignmentStatus == 'cleared';

  bool get hasAnyInfo =>
      !isCleared &&
      ((partnerName != null && partnerName!.trim().isNotEmpty) ||
          (riderName != null && riderName!.trim().isNotEmpty) ||
          (riderPhone != null && riderPhone!.trim().isNotEmpty) ||
          validatedTrackingUri != null);

  Uri? get validatedTrackingUri {
    final raw = trackingUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  String? get validatedDialPhone {
    final raw = riderPhone?.trim();
    if (raw == null || raw.isEmpty) return null;
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10 || digits.length > 15) return null;
    return raw.startsWith('+') ? '+$digits' : digits;
  }

  Map<String, dynamic> toJson() => {
        if (partnerCode != null) 'partnerCode': partnerCode,
        if (partnerName != null) 'partnerName': partnerName,
        if (partnerName != null) 'partner': partnerName,
        if (riderName != null) 'riderName': riderName,
        if (riderPhone != null) 'riderPhone': riderPhone,
        if (trackingUrl != null) 'trackingUrl': trackingUrl,
        if (estimatedDeliveryMinutes != null)
          'estimatedDeliveryMinutes': estimatedDeliveryMinutes,
        if (deliveryInstructions != null)
          'deliveryInstructions': deliveryInstructions,
        if (assignmentStatus != null) 'assignmentStatus': assignmentStatus,
        if (lastUpdatedAt != null) 'lastUpdatedAt': lastUpdatedAt,
      };

  static DeliveryTrackingInfo? fromTrackingMap(Map<String, dynamic>? json) {
    if (json == null) return null;
    String? clean(dynamic v) {
      if (v is! String) return null;
      final t = v.trim();
      return t.isEmpty ? null : t;
    }

    final partnerName = clean(json['partnerName']) ??
        clean(json['partner']) ??
        clean(json['deliveryPartner']);
    final partnerCode = clean(json['partnerCode']);
    final riderName = clean(json['riderName']);
    final riderPhone = clean(json['riderPhone']);
    final rawUrl = clean(json['trackingUrl']) ?? clean(json['trackingLink']);
    final parsedUrl = rawUrl != null ? Uri.tryParse(rawUrl) : null;
    final trackingUrl = (parsedUrl != null &&
            parsedUrl.scheme.toLowerCase() == 'https' &&
            parsedUrl.host.isNotEmpty)
        ? parsedUrl.toString()
        : null;
    final etaRaw = json['estimatedDeliveryMinutes'];
    final eta = etaRaw is num && etaRaw > 0 ? etaRaw.toInt() : null;
    final instructions = clean(json['deliveryInstructions']);
    final assignmentStatus = clean(json['assignmentStatus']);
    final lastUpdatedAt = clean(json['lastUpdatedAt']);

    if (assignmentStatus == 'cleared') return null;

    final info = DeliveryTrackingInfo(
      partnerCode: partnerCode,
      partnerName: partnerName,
      riderName: riderName,
      riderPhone: riderPhone,
      trackingUrl: trackingUrl,
      estimatedDeliveryMinutes: eta,
      deliveryInstructions: instructions,
      assignmentStatus: assignmentStatus,
      lastUpdatedAt: lastUpdatedAt,
    );
    return info.hasAnyInfo ? info : null;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DeliveryTrackingInfo &&
        other.partnerCode == partnerCode &&
        other.partnerName == partnerName &&
        other.riderName == riderName &&
        other.riderPhone == riderPhone &&
        other.trackingUrl == trackingUrl &&
        other.estimatedDeliveryMinutes == estimatedDeliveryMinutes &&
        other.deliveryInstructions == deliveryInstructions &&
        other.assignmentStatus == assignmentStatus &&
        other.lastUpdatedAt == lastUpdatedAt;
  }

  @override
  int get hashCode => Object.hash(
        partnerCode,
        partnerName,
        riderName,
        riderPhone,
        trackingUrl,
        estimatedDeliveryMinutes,
        deliveryInstructions,
        assignmentStatus,
        lastUpdatedAt,
      );
}

class CustomerOrderItem {
  final String id;
  final String name;
  final int qty;
  final int price;
  final bool isVeg;
  final String? portion;

  const CustomerOrderItem({
    required this.id,
    required this.name,
    required this.qty,
    required this.price,
    required this.isVeg,
    this.portion,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'itemId': id,
        'name': name,
        'qty': qty,
        'quantity': qty,
        'price': price,
        'unitPrice': price,
        'lineTotal': price * qty,
        'isVeg': isVeg,
        if (portion != null) 'portion': portion,
      };

  factory CustomerOrderItem.fromJson(Map<String, dynamic> json) =>
      CustomerOrderItem(
        id: json['itemId'] as String? ?? json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        qty: (json['quantity'] as num?)?.toInt() ??
            (json['qty'] as num?)?.toInt() ??
            1,
        price: (json['unitPrice'] as num?)?.toInt() ??
            (json['price'] as num?)?.toInt() ??
            0,
        isVeg: json['isVeg'] as bool? ?? false,
        portion: json['portion'] as String?,
      );
}

class CustomerOrder {
  final String id;
  final String? orderNumber;
  final String kitchenId;
  final String kitchenName;
  final String? kitchenAddress;
  final String? kitchenPhone;
  final List<CustomerOrderItem> items;
  final int total;
  final String
      status; // 'confirmed', 'cooking', 'out_for_delivery', 'delivered'
  final int
      statusStep; // 1: Confirmed, 2: Cooking, 3: Out for Delivery, 4: Delivered
  final String eta;
  final String paymentMode;
  final String? deliveryAddress;
  final DateTime createdAt;
  final int? rating;
  final String? customerId;
  final String? customerName;
  final String? customerPhone;
  // Guest-tracking JWT issued by backend for non-logged-in users (valid 24h, single orderId).
  // Used with /guest-tracking endpoint which requires "Authorization: Guest <jwt>" auth.
  final String? guestTrackingToken;
  // Result of the last customer-side UPI payment-claim call. null = claim never
  // attempted. The authoritative payment decision still belongs to the POS/backend;
  // this only records what the customer's claim request resolved to so the UI can
  // distinguish "pending" from "failed" instead of treating both as success.
  final PaymentClaimStatus? paymentClaimStatus;
  final DeliveryTrackingInfo? delivery;
  final bool feedbackEligible;
  final bool feedbackSubmitted;
  final bool feedbackDismissed;

  const CustomerOrder({
    required this.id,
    this.orderNumber,
    required this.kitchenId,
    required this.kitchenName,
    this.kitchenAddress,
    this.kitchenPhone,
    required this.items,
    required this.total,
    required this.status,
    required this.statusStep,
    required this.eta,
    required this.paymentMode,
    this.deliveryAddress,
    required this.createdAt,
    this.rating,
    this.customerId,
    this.customerName,
    this.customerPhone,
    this.guestTrackingToken,
    this.paymentClaimStatus,
    this.delivery,
    this.feedbackEligible = false,
    this.feedbackSubmitted = false,
    this.feedbackDismissed = false,
  });

  bool get isActive =>
      status != 'delivered' &&
      status != 'completed' &&
      status != 'cancelled' &&
      status != 'rejected' &&
      status != 'expired' &&
      status != 'failed_delivery';
  bool get isPendingPayment => status == 'pending_payment';
  bool get shouldPromptForFeedback =>
      (status == 'delivered' || status == 'completed') &&
      !feedbackSubmitted &&
      !feedbackDismissed &&
      rating == null &&
      (feedbackEligible || items.isNotEmpty);

  /// Display reference: e.g. #809677 or ORD-XXXXXX
  String get displayReference {
    if (orderNumber != null && orderNumber!.isNotEmpty) {
      return orderNumber!.startsWith('#') ? orderNumber! : '#$orderNumber';
    }
    if (id.length > 8) {
      return '#${id.substring(id.length - 6).toUpperCase()}';
    }
    return '#$id';
  }

  CustomerOrder copyWith({
    String? orderNumber,
    String? status,
    int? statusStep,
    String? eta,
    int? rating,
    String? customerId,
    String? customerName,
    String? customerPhone,
    String? kitchenPhone,
    String? guestTrackingToken,
    PaymentClaimStatus? paymentClaimStatus,
    DeliveryTrackingInfo? delivery,
    bool? feedbackEligible,
    bool? feedbackSubmitted,
    bool? feedbackDismissed,
  }) {
    return CustomerOrder(
      id: id,
      orderNumber: orderNumber ?? this.orderNumber,
      kitchenId: kitchenId,
      kitchenName: kitchenName,
      kitchenAddress: kitchenAddress,
      kitchenPhone: kitchenPhone ?? this.kitchenPhone,
      items: items,
      total: total,
      status: status ?? this.status,
      statusStep: statusStep ?? this.statusStep,
      eta: eta ?? this.eta,
      paymentMode: paymentMode,
      deliveryAddress: deliveryAddress,
      createdAt: createdAt,
      rating: rating ?? this.rating,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      guestTrackingToken: guestTrackingToken ?? this.guestTrackingToken,
      paymentClaimStatus: paymentClaimStatus ?? this.paymentClaimStatus,
      delivery: delivery ?? this.delivery,
      feedbackEligible: feedbackEligible ?? this.feedbackEligible,
      feedbackSubmitted: feedbackSubmitted ?? this.feedbackSubmitted,
      feedbackDismissed: feedbackDismissed ?? this.feedbackDismissed,
    );
  }

  /// Exports schema fully compatible with POS terminal listeners (tenantId, orderStatus, pricing)
  Map<String, dynamic> toJson() {
    final subtotal = items.fold<int>(0, (sum, i) => sum + (i.price * i.qty));
    final deliveryFee = total > subtotal ? total - subtotal : 20;

    return {
      'id': id,
      'orderId': id,
      if (orderNumber != null) 'orderNumber': orderNumber,
      'tenantId': kitchenId,
      'kitchenId': kitchenId,
      'kitchenName': kitchenName,
      'kitchenAddress': kitchenAddress,
      if (kitchenPhone != null) 'kitchenPhone': kitchenPhone,
      'items': items.map((i) => i.toJson()).toList(),
      'total': total,
      'totalAmount': total,
      'subtotal': subtotal,
      'deliveryFee': deliveryFee,
      'pricing': {
        'subtotal': subtotal,
        'deliveryFee': deliveryFee,
        'taxes': 0,
        'total': total,
      },
      'status': status,
      'orderStatus': _toPosOrderStatus(status),
      'orderSource': 'ORDERBHOJAN',
      'statusStep': statusStep,
      'eta': eta,
      'paymentMode': paymentMode,
      'deliveryAddress': deliveryAddress,
      'createdAt': createdAt.toIso8601String(),
      if (rating != null) 'rating': rating,
      if (customerId != null) 'customerId': customerId,
      if (customerName != null) 'customerName': customerName,
      if (customerPhone != null) 'customerPhone': customerPhone,
      if (guestTrackingToken != null) 'guestTrackingToken': guestTrackingToken,
      if (paymentClaimStatus != null) 'paymentClaimStatus': paymentClaimStatus!.name,
      if (delivery != null) 'delivery': delivery!.toJson(),
      'feedback': {
        'eligible': feedbackEligible,
        'submitted': feedbackSubmitted,
        'dismissed': feedbackDismissed,
      },
      'customer': {
        'id': customerId,
        'name': customerName ?? 'Customer',
        'phone': customerPhone ?? '',
      },
    };
  }

  factory CustomerOrder.fromJson(Map<String, dynamic> json) {
    final statusA = json['status'] as String?;
    final statusB = json['orderStatus'] as String?;
    final statusC = json['lifecycleStatus'] as String?;

    final (parsedStatus, parsedStep) = resolveLifecycleStatus(
      status: statusA,
      orderStatus: statusB,
      lifecycleStatus: statusC,
    );

    final kitchenId = json['tenantId'] as String? ??
        json['kitchenId'] as String? ??
        'obr_mana_inti_001';

    final kitchenName = json['kitchenName'] as String? ??
        json['displayName'] as String? ??
        'Inti Bojanam – Ghar Ka Khana';

    final total = (json['totalAmount'] as num?)?.toInt() ??
        (json['total'] as num?)?.toInt() ??
        ((json['pricing'] is Map ? (json['pricing'] as Map)['total'] as num? : null)?.toInt()) ??
        0;

    final rawOrderNumber = json['orderNumber'];
    final String? orderNumStr = rawOrderNumber?.toString();

    final kitchenPhone = json['kitchenPhone'] as String? ??
        json['restaurantPhone'] as String? ??
        (json['restaurant'] is Map ? (json['restaurant'] as Map)['phone'] as String? : null) ??
        (json['tenant'] is Map ? (json['tenant'] as Map)['contactPhone'] as String? ?? (json['tenant'] as Map)['phone'] as String? : null);

    return CustomerOrder(
      id: json['id'] as String? ??
          json['orderId'] as String? ??
          (orderNumStr != null ? 'ORD-$orderNumStr' : 'ORD-${DateTime.now().millisecondsSinceEpoch}'),
      orderNumber: orderNumStr,
      kitchenId: kitchenId,
      kitchenName: kitchenName,
      kitchenAddress: json['kitchenAddress'] as String?,
      kitchenPhone: kitchenPhone,
      items: (json['items'] as List<dynamic>?)
              ?.map((item) =>
                  CustomerOrderItem.fromJson(item as Map<String, dynamic>))
              .toList() ??
          [],
      total: total,
      status: parsedStatus,
      statusStep: parsedStep,
      eta: json['eta'] as String? ??
          (parsedStatus == 'delivered' ? 'Delivered' : 'Arriving in 25 mins'),
      paymentMode: json['paymentMode'] as String? ?? 'Cash on Delivery (COD)',
      deliveryAddress: json['deliveryAddress'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      rating: (json['rating'] as num?)?.toInt(),
      feedbackEligible: (json['feedback'] is Map
              ? (json['feedback'] as Map)['eligible'] as bool?
              : null) ??
          (json['feedbackEligible'] as bool?) ??
          false,
      feedbackSubmitted: (json['feedback'] is Map
              ? (json['feedback'] as Map)['submitted'] as bool?
              : null) ??
          (json['feedbackSubmitted'] as bool?) ??
          false,
      feedbackDismissed: (json['feedback'] is Map
              ? (json['feedback'] as Map)['dismissed'] as bool?
              : null) ??
          (json['feedbackDismissed'] as bool?) ??
          false,
      customerId: json['customerId'] as String? ??
          (json['customer'] is Map ? (json['customer'] as Map)['id'] as String? : null),
      customerName: json['customerName'] as String? ??
          (json['customer'] is Map ? (json['customer'] as Map)['name'] as String? : null),
      customerPhone: json['customerPhone'] as String? ??
          (json['customer'] is Map ? (json['customer'] as Map)['phone'] as String? : null),
      guestTrackingToken: json['guestTrackingToken'] as String?,
      paymentClaimStatus: _parsePaymentClaimStatus(json['paymentClaimStatus']),
      delivery: DeliveryTrackingInfo.fromTrackingMap(
        json['delivery'] is Map
            ? Map<String, dynamic>.from(json['delivery'] as Map)
            : (json['deliveryMetadata'] is Map
                ? Map<String, dynamic>.from(json['deliveryMetadata'] as Map)
                : json),
      ),
    );
  }

  static String _toPosOrderStatus(String status) {
    switch (status.toLowerCase()) {
      case 'placed':
      case 'new':
      case 'created':
      case 'pending':
        return 'PLACED';
      case 'confirmed':
      case 'accepted':
        return 'CONFIRMED';
      case 'cooking':
      case 'preparing':
      case 'in_kitchen':
        return 'PREPARING';
      case 'ready':
      case 'ready_for_pickup':
        return 'READY';
      case 'out_for_delivery':
      case 'dispatched':
      case 'on_the_way':
        return 'OUT_FOR_DELIVERY';
      case 'delivered':
      case 'completed':
        return 'COMPLETED';
      default:
        return 'PLACED';
    }
  }

  /// Resolves the authoritative order status and step across status, orderStatus,
  /// and lifecycleStatus fields, taking the furthest evidenced operational phase.
  static (String, int) resolveLifecycleStatus({
    String? status,
    String? orderStatus,
    String? lifecycleStatus,
  }) {
    int getRank(String? s) {
      if (s == null) return -99;
      final lower = s.trim().toLowerCase();
      if (lower == 'cancelled' ||
          lower == 'rejected' ||
          lower == 'expired' ||
          lower == 'failed_delivery') {
        return -1; // Terminal
      }
      if (lower == 'pending_payment' ||
          lower == 'payment_pending' ||
          lower == 'payment_verification') {
        return 0; // Awaiting payment
      }
      if (lower == 'placed' ||
          lower == 'new' ||
          lower == 'pending' ||
          lower == 'created') {
        return 1; // Order Placed
      }
      if (lower == 'confirmed' ||
          lower == 'accepted') {
        return 2; // Order Confirmed
      }
      if (lower == 'cooking' ||
          lower == 'preparing' ||
          lower == 'in_kitchen' ||
          lower == 'order_preparing' ||
          lower == 'kitchen_preparing') {
        return 3; // Preparing
      }
      if (lower == 'ready' ||
          lower == 'ready_for_pickup') {
        return 4; // Ready
      }
      if (lower == 'out_for_delivery' ||
          lower == 'dispatched' ||
          lower == 'on_the_way' ||
          lower == 'in_transit' ||
          lower == 'picked_up') {
        return 5; // Out for delivery
      }
      if (lower == 'delivered' ||
          lower == 'completed' ||
          lower == 'order_completed') {
        return 6; // Delivered
      }
      return 1; // Safe fallback to placed
    }

    final candidates = [status, orderStatus, lifecycleStatus]
        .where((s) => s != null && s.trim().isNotEmpty)
        .map((s) => s!.trim())
        .toList();

    if (candidates.isEmpty) {
      return ('placed', 1);
    }

    // Terminal status takes precedence immediately
    for (final c in candidates) {
      if (getRank(c) == -1) {
        return (c.toLowerCase(), 0);
      }
    }

    // Otherwise, pick the candidate with highest advanced rank
    String best = candidates.first;
    int highestRank = getRank(best);

    for (final c in candidates.skip(1)) {
      final rank = getRank(c);
      if (rank > highestRank) {
        highestRank = rank;
        best = c;
      }
    }

    switch (highestRank) {
      case 0:
        return ('pending_payment', 0);
      case 1:
        return ('placed', 1);
      case 2:
        return ('confirmed', 2);
      case 3:
        return ('cooking', 3);
      case 4:
        return ('ready', 4);
      case 5:
        return ('out_for_delivery', 5);
      case 6:
        return ('delivered', 6);
      default:
        return ('placed', 1);
    }
  }

  static PaymentClaimStatus? _parsePaymentClaimStatus(dynamic value) {
    if (value is PaymentClaimStatus) return value;
    if (value is String) {
      for (final s in PaymentClaimStatus.values) {
        if (s.name == value) return s;
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomerOrder &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          orderNumber == other.orderNumber &&
          status == other.status &&
          statusStep == other.statusStep &&
          total == other.total &&
          eta == other.eta &&
          rating == other.rating &&
          paymentClaimStatus == other.paymentClaimStatus;

  @override
  int get hashCode =>
      Object.hash(id, orderNumber, status, statusStep, total, eta, rating, paymentClaimStatus);
}

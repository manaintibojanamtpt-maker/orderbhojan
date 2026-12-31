import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/routes/app_router.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/widgets/veg_badge.dart';
import '../../domain/entities/customer_order.dart';
import '../../domain/repositories/orders_repository.dart';
import '../widgets/post_delivery_feedback_sheet.dart';

class OrderTrackingScreen extends StatefulWidget {
  final String orderId;
  final bool openFeedbackOnStart;

  const OrderTrackingScreen({
    super.key,
    required this.orderId,
    this.openFeedbackOnStart = false,
  });

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _platformChannel =
      MethodChannel('com.bhojanos.customer/platform');

  CustomerOrder? _order;
  bool _isLoading = true;
  StreamSubscription<CustomerOrder?>? _orderSub;
  Timer? _pollTimer;
  bool _isFetchingLiveStatus = false;
  String? _lastAnnouncedStatus;
  bool _didAutoOpenFeedback = false;
  bool _feedbackDismissedLocally = false;

  static const Set<String> _terminalStatuses = {
    'delivered',
    'completed',
    'cancelled',
    'rejected',
    'expired',
  };

  bool _isTerminalStatus(String? status) {
    if (status == null) return false;
    return _terminalStatuses.contains(status.trim().toLowerCase());
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _startPolling() {
    _stopPolling();
    if (_order != null && _isTerminalStatus(_order!.status)) {
      return;
    }

    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (!mounted) return;
      if (_order != null && _isTerminalStatus(_order!.status)) {
        _stopPolling();
        return;
      }
      if (_isFetchingLiveStatus) return;

      _isFetchingLiveStatus = true;
      try {
        final repo = sl<OrdersRepository>();
        final latest = await repo.getOrderById(widget.orderId);
        if (mounted && latest != null) {
          final prev = _order;
          if (latest != _order ||
              latest.status != _order?.status ||
              latest.statusStep != _order?.statusStep ||
              latest.delivery != _order?.delivery) {
            setState(() {
              _order = latest;
              _isLoading = false;
            });
            _checkStatusTransition(prev, latest);
          }
          if (_isTerminalStatus(latest.status)) {
            _stopPolling();
          }
        }
      } catch (e) {
        debugPrint('[OrderTrackingScreen] Polling fetch error: $e');
      } finally {
        _isFetchingLiveStatus = false;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initLiveTracking();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      if (!_isFetchingLiveStatus) {
        _isFetchingLiveStatus = true;
        sl<OrdersRepository>().getOrderById(widget.orderId).then((latest) {
          if (mounted && latest != null) {
            final prev = _order;
            if (latest != _order ||
                latest.status != _order?.status ||
                latest.statusStep != _order?.statusStep) {
              setState(() {
                _order = latest;
                _isLoading = false;
              });
              _checkStatusTransition(prev, latest);
            }
            if (_isTerminalStatus(latest.status)) {
              _stopPolling();
            }
          }
        }).catchError((e) {
          debugPrint('[OrderTrackingScreen] Resume fetch error: $e');
        }).whenComplete(() {
          _isFetchingLiveStatus = false;
        });
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _stopPolling();
    }
  }

  void _checkStatusTransition(CustomerOrder? oldOrder, CustomerOrder newOrder) {
    if (oldOrder == null || oldOrder.status == newOrder.status) return;
    if (_lastAnnouncedStatus == newOrder.status) return;
    _lastAnnouncedStatus = newOrder.status;

    HapticFeedback.mediumImpact();

    String title;
    String subtitle;
    IconData icon;
    Color accentColor;

    switch (newOrder.status) {
      case 'placed':
        title = 'Order Placed! 📝';
        subtitle = 'Sent to ${newOrder.kitchenName}. Waiting for acceptance.';
        icon = Icons.receipt_long_rounded;
        accentColor = const Color(0xFFB45309);
        break;
      case 'confirmed':
        title = 'Order Confirmed! ✅';
        subtitle = 'Kitchen accepted your order and will start cooking soon.';
        icon = Icons.check_circle_rounded;
        accentColor = BhojanColors.vegGreen;
        break;
      case 'cooking':
      case 'preparing':
        title = 'Chef is Preparing Your Food! 👨‍🍳';
        subtitle = 'Inti Bhojanam home chef has started cooking your fresh meal.';
        icon = Icons.soup_kitchen_rounded;
        accentColor = BhojanColors.primary;
        break;
      case 'ready':
        title = 'Order Ready! 📦';
        subtitle = 'Your food is packed and ready for delivery partner pickup.';
        icon = Icons.inventory_2_rounded;
        accentColor = BhojanColors.primary;
        break;
      case 'out_for_delivery':
        title = 'Food is Out for Delivery! 🛵';
        subtitle = 'Carrier assigned with insulated thermal box. Arriving soon!';
        icon = Icons.delivery_dining_rounded;
        accentColor = BhojanColors.vegGreen;
        break;
      case 'delivered':
        title = 'Order Delivered! 🍛';
        subtitle = 'Your fresh meal has been delivered. Enjoy authentic taste!';
        icon = Icons.check_circle_rounded;
        accentColor = BhojanColors.vegGreen;
        break;
      default:
        title = 'Order Status Updated';
        subtitle = 'Status: ${newOrder.status.toUpperCase()}';
        icon = Icons.notifications_active_rounded;
        accentColor = BhojanColors.primary;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          backgroundColor: BhojanColors.surface,
          content: Row(
            children: [
              Icon(icon, color: accentColor, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: BhojanColors.onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11,
                        color: BhojanColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _maybeAutoOpenFeedback(CustomerOrder order) {
    if (!widget.openFeedbackOnStart || _didAutoOpenFeedback) return;
    if (!order.shouldPromptForFeedback || _feedbackDismissedLocally) return;
    _didAutoOpenFeedback = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _openFeedbackSheet(order);
      }
    });
  }

  Future<void> _openFeedbackSheet(CustomerOrder order) async {
    final submitted = await showPostDeliveryFeedbackSheet(
      context: context,
      order: order,
      repository: sl<OrdersRepository>(),
    );
    if (submitted == true && mounted) {
      setState(() {
        _order = (_order ?? order).copyWith(feedbackSubmitted: true);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Thank you for rating your meal!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _initLiveTracking() {
    final repo = sl<OrdersRepository>();

    // 1. Initial Load
    repo.getOrderById(widget.orderId).then((order) {
      if (mounted && order != null) {
        setState(() {
          _order = order;
          _isLoading = false;
        });
        _maybeAutoOpenFeedback(order);
      }
    });

    // 2. Real-time Firestore snapshot subscription
    _orderSub = repo.watchOrder(widget.orderId).listen((updated) {
      if (mounted && updated != null) {
        final prev = _order;
        if (updated != _order ||
            updated.status != _order?.status ||
            updated.statusStep != _order?.statusStep ||
            updated.delivery != _order?.delivery) {
          setState(() {
            _order = updated;
            _isLoading = false;
          });
          _checkStatusTransition(prev, updated);
        }
        if (_isTerminalStatus(updated.status)) {
          _stopPolling();
        }
      }
    });

    // 3. Fallback active polling for backend tracking API
    _startPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _orderSub?.cancel();
    _stopPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: BhojanColors.scaffoldBackground,
        body: Center(
          child: CircularProgressIndicator(color: BhojanColors.primary),
        ),
      );
    }

    final order = _order;
    if (order == null) {
      return Scaffold(
        backgroundColor: BhojanColors.scaffoldBackground,
        appBar: AppBar(
          title: const Text('Live Tracking'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go(AppRoutes.orders),
          ),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('Order not found'),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => context.go(AppRoutes.orders),
                child: const Text('Back to Orders'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: BhojanColors.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: BhojanColors.surface,
        elevation: 0.5,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Live Order Tracking',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: BhojanColors.onSurface,
              ),
            ),
            Text(
              order.orderNumber != null && order.orderNumber!.isNotEmpty
                  ? '#${order.orderNumber}'
                  : order.id,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: BhojanColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: BhojanColors.onSurface),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.orders);
            }
          },
        ),
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          color: BhojanColors.primary,
          onRefresh: () async {
            final latest =
                await sl<OrdersRepository>().getOrderById(widget.orderId);
            if (mounted && latest != null) {
              setState(() {
                _order = latest;
                _isLoading = false;
              });
            }
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              BhojanDimens.space16,
              BhojanDimens.space16,
              BhojanDimens.space16,
              BhojanDimens.space24 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Status ETA Hero Card
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [BhojanColors.primaryDark, BhojanColors.primary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BhojanDimens.roundedCard,
                    boxShadow: BhojanDimens.cardShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: _getStatusBadgeBgColor(order.status),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _getStatusBadgeText(order.status),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: _getStatusBadgeTextColor(order.status),
                              ),
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.timer_outlined,
                                  size: 16, color: Colors.white70),
                              const SizedBox(width: 4),
                              Text(
                                order.status == 'cancelled'
                                    ? 'Cancelled'
                                    : order.eta,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                  const SizedBox(height: 14),
                  Text(
                    order.status == 'cancelled'
                        ? 'Order Cancelled'
                        : order.status == 'placed'
                            ? 'Order Placed with Kitchen'
                        : order.status == 'confirmed'
                            ? 'Order Confirmed by Kitchen'
                            : order.status == 'cooking'
                                ? 'Fresh Meal in Progress'
                                : order.status == 'ready'
                                    ? 'Order Ready for Pickup'
                                    : order.status == 'out_for_delivery'
                                        ? 'Order Out for Delivery'
                                        : order.status == 'delivered'
                                            ? 'Order Delivered'
                                            : 'Fresh Meal in Progress',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    order.status == 'cancelled'
                        ? 'This order has been cancelled.'
                        : order.status == 'placed'
                            ? 'Waiting for kitchen to review and accept your order'
                        : order.status == 'confirmed'
                            ? 'Kitchen accepted your order and will start cooking soon'
                            : order.status == 'cooking'
                                ? 'Simmered with pure ingredients at ${order.kitchenName}'
                                : order.status == 'ready'
                                    ? 'Your meal is packed fresh and ready for delivery partner'
                                    : order.status == 'out_for_delivery'
                                        ? 'Carrier is on the way in an insulated thermal box'
                                        : order.status == 'delivered'
                                            ? 'Delivered! Enjoy your authentic meal'
                                            : 'Simmered with pure ingredients at ${order.kitchenName}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFE7EFEA),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Stepper Timeline
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: BhojanColors.surface,
                borderRadius: BhojanDimens.roundedCard,
                border: Border.all(color: BhojanColors.outline, width: 0.8),
                boxShadow: BhojanDimens.cardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'DELIVERY PROGRESS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: BhojanColors.onSurfaceVariant,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (order.status == 'pending_payment' || order.status == 'pending') ...[
                    _buildStepTile(
                      title: 'Awaiting UPI Payment',
                      subtitle: 'Restaurant is verifying payment receipt',
                      isCompleted: false,
                      isCurrent: true,
                      icon: Icons.hourglass_top_outlined,
                    ),
                  ],
                  _buildStepTile(
                    title: 'Order Placed',
                    subtitle: 'Waiting for kitchen acceptance',
                    isCompleted: order.statusStep >= 1 &&
                        order.status != 'pending_payment' &&
                        order.status != 'pending',
                    isCurrent: order.statusStep == 1 &&
                        order.status != 'pending_payment' &&
                        order.status != 'pending',
                    icon: Icons.receipt_long_outlined,
                  ),
                  _buildStepTile(
                    title: 'Order Confirmed',
                    subtitle: 'Kitchen accepted your order',
                    isCompleted: order.statusStep >= 2,
                    isCurrent: order.statusStep == 2,
                    icon: Icons.check_circle_outline,
                  ),
                  _buildStepTile(
                    title: 'Cooking Fresh',
                    subtitle: 'Home chef is preparing your meal',
                    isCompleted: order.statusStep >= 3,
                    isCurrent: order.statusStep == 3,
                    icon: Icons.soup_kitchen,
                  ),
                  _buildStepTile(
                    title: 'Ready for Pickup',
                    subtitle: 'Food is packed and ready for delivery partner',
                    isCompleted: order.statusStep >= 4,
                    isCurrent: order.statusStep == 4,
                    icon: Icons.inventory_2_outlined,
                  ),
                  _buildStepTile(
                    title: 'Out for Delivery',
                    subtitle: 'Carrier assigned in insulated thermal box',
                    isCompleted: order.statusStep >= 5,
                    isCurrent: order.statusStep == 5,
                    icon: Icons.delivery_dining,
                  ),
                  _buildStepTile(
                    title: 'Delivered',
                    subtitle:
                        'Delivered to ${order.deliveryAddress != null ? order.deliveryAddress!.split(',').first : 'TBD'}',
                    isCompleted: order.statusStep >= 6,
                    isCurrent: order.statusStep == 6,
                    icon: Icons.home,
                    isLast: true,
                  ),
                ],
              ),
            ),

            if (order.shouldPromptForFeedback && !_feedbackDismissedLocally) ...[
              const SizedBox(height: 16),
              PostDeliveryFeedbackCard(
                order: order,
                onRateNow: () => _openFeedbackSheet(order),
                onDismiss: () async {
                  setState(() => _feedbackDismissedLocally = true);
                  await sl<OrdersRepository>().dismissFeedbackPrompt(order.id);
                },
              ),
            ],

            if (order.delivery != null && order.delivery!.hasAnyInfo) ...[
              const SizedBox(height: 16),
              _buildDeliveryPartnerCard(context, order, order.delivery!),
            ],

            const SizedBox(height: 16),

            // Kitchen Contact & Help Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: BhojanColors.surface,
                borderRadius: BhojanDimens.roundedCard,
                border: Border.all(color: BhojanColors.outline, width: 0.8),
                boxShadow: BhojanDimens.cardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: const BoxDecoration(
                          color: BhojanColors.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.cottage,
                            size: 20, color: BhojanColors.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              order.kitchenName,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: BhojanColors.onSurface,
                              ),
                            ),
                            Text(
                              order.kitchenAddress ?? 'Address unavailable',
                              style: const TextStyle(
                                fontSize: 12,
                                color: BhojanColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon:
                            const Icon(Icons.call, color: BhojanColors.primary),
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                  'Calling ${order.kitchenName}... (+91 98450 12345)'),
                              backgroundColor: BhojanColors.primary,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Order Items & Bill Summary
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: BhojanColors.surface,
                borderRadius: BhojanDimens.roundedCard,
                border: Border.all(color: BhojanColors.outline, width: 0.8),
                boxShadow: BhojanDimens.cardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'ORDER ITEMS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: BhojanColors.onSurfaceVariant,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...order.items.map((item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            BhojanVegBadge(isVeg: item.isVeg, size: 14),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${item.name} x ${item.qty}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: BhojanColors.onSurface,
                                ),
                              ),
                            ),
                            Text(
                              '₹${item.price}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: BhojanColors.onSurface,
                              ),
                            ),
                          ],
                        ),
                      )),
                  const Divider(height: 20, color: BhojanColors.outline),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Total (${order.paymentMode})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: BhojanColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '₹${order.total}',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: BhojanColors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            if (order.deliveryAddress != null &&
                order.deliveryAddress!.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: BhojanColors.surface,
                  borderRadius: BhojanDimens.roundedCard,
                  border: Border.all(color: BhojanColors.outline, width: 0.8),
                  boxShadow: BhojanDimens.cardShadow,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: BhojanColors.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.location_on_outlined,
                        size: 18,
                        color: BhojanColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'DELIVERY ADDRESS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: BhojanColors.onSurfaceVariant,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            order.deliveryAddress!,
                            style: const TextStyle(
                              fontSize: 13,
                              color: BhojanColors.onSurface,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      ),
      ),
    );
  }

  Future<void> _launchDialer(BuildContext context, String phone) async {
    try {
      await _platformChannel.invokeMethod('launchDialer', {'phone': phone});
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Call rider at $phone'),
          backgroundColor: BhojanColors.primary,
        ),
      );
    }
  }

  Future<void> _launchTrackingUrl(BuildContext context, Uri uri) async {
    if (uri.scheme.toLowerCase() != 'https') return;
    try {
      await _platformChannel.invokeMethod(
        'openExternalUrl',
        {'url': uri.toString()},
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to open external tracking link'),
          backgroundColor: BhojanColors.terracotta,
        ),
      );
    }
  }

  Widget _buildDeliveryPartnerCard(
    BuildContext context,
    CustomerOrder order,
    DeliveryTrackingInfo delivery,
  ) {
    final isCompleted = _isTerminalStatus(order.status);
    final partnerName = delivery.partnerName ?? 'Delivery Partner';
    final statusSuffix = isCompleted
        ? (order.status.toLowerCase() == 'cancelled' ? 'Cancelled' : 'Delivered')
        : 'Out for delivery';
    final riderName = delivery.riderName;
    final dialPhone = delivery.validatedDialPhone;
    final trackingUri = delivery.validatedTrackingUri;
    final hasRider = (riderName != null && riderName.isNotEmpty) || dialPhone != null;

    return Container(
      key: const Key('delivery_partner_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BhojanColors.surface,
        borderRadius: BhojanDimens.roundedCard,
        border: Border.all(color: BhojanColors.outline, width: 0.8),
        boxShadow: BhojanDimens.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: BhojanColors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.delivery_dining,
                  size: 20,
                  color: BhojanColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'DELIVERY PARTNER',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: BhojanColors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$partnerName — $statusSuffix',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: BhojanColors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (hasRider) ...[
            if (riderName != null && riderName.isNotEmpty)
              Text(
                'Rider: $riderName',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: BhojanColors.onSurface,
                ),
              ),
            if (dialPhone != null) ...[
              const SizedBox(height: 2),
              Text(
                dialPhone,
                style: const TextStyle(
                  fontSize: 13,
                  color: BhojanColors.onSurfaceVariant,
                ),
              ),
            ],
          ] else
            const Text(
              'Awaiting rider assignment',
              style: TextStyle(
                fontSize: 13,
                color: BhojanColors.onSurfaceVariant,
              ),
            ),
          if (delivery.estimatedDeliveryMinutes != null && !isCompleted) ...[
            const SizedBox(height: 6),
            Text(
              'Partner ETA: ~${delivery.estimatedDeliveryMinutes} mins',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: BhojanColors.primary,
              ),
            ),
          ],
          if (dialPhone != null || trackingUri != null) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (dialPhone != null)
                  OutlinedButton.icon(
                    key: const Key('call_rider_button'),
                    onPressed: () => _launchDialer(context, dialPhone),
                    icon: const Icon(Icons.call, size: 16),
                    label: const Text('Call Rider'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: BhojanColors.primary,
                      side: const BorderSide(color: BhojanColors.primary),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                if (trackingUri != null)
                  ElevatedButton.icon(
                    key: const Key('track_delivery_button'),
                    onPressed: () => _launchTrackingUrl(context, trackingUri),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Track Delivery'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: BhojanColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStepTile({
    required String title,
    required String subtitle,
    required bool isCompleted,
    required bool isCurrent,
    required IconData icon,
    bool isLast = false,
  }) {
    final color =
        isCompleted ? BhojanColors.primary : BhojanColors.outlineVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: isCompleted
                    ? BhojanColors.primaryContainer
                    : BhojanColors.surfaceContainerLow,
                shape: BoxShape.circle,
                border: Border.all(
                  color:
                      isCompleted ? BhojanColors.primary : BhojanColors.outline,
                  width: isCurrent ? 2 : 1,
                ),
              ),
              child: Icon(icon, size: 15, color: color),
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 36,
                color:
                    isCompleted ? BhojanColors.primary : BhojanColors.outline,
              ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isCompleted ? FontWeight.w700 : FontWeight.w500,
                    color: isCompleted
                        ? BhojanColors.onSurface
                        : BhojanColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    color: BhojanColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _getStatusBadgeText(String status) {
    switch (status.toLowerCase()) {
      case 'pending_payment':
        return 'AWAITING PAYMENT';
      case 'placed':
        return 'ORDER PLACED';
      case 'confirmed':
        return 'ORDER CONFIRMED';
      case 'cooking':
      case 'preparing':
        return 'PREPARING';
      case 'ready':
        return 'READY';
      case 'out_for_delivery':
        return 'OUT FOR DELIVERY';
      case 'delivered':
        return 'DELIVERED';
      case 'cancelled':
        return 'CANCELLED';
      default:
        return status.toUpperCase();
    }
  }

  Color _getStatusBadgeBgColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending_payment':
      case 'placed':
        return const Color(0xFFFEF3C7);
      case 'confirmed':
        return const Color(0xFFDCFCE7);
      case 'cooking':
      case 'preparing':
        return BhojanColors.goldAccent;
      case 'ready':
        return const Color(0xFFE0F2FE);
      case 'out_for_delivery':
        return const Color(0xFFEFF6FF);
      case 'delivered':
        return const Color(0xFFDCFCE7);
      case 'cancelled':
        return const Color(0xFFFEE2E2);
      default:
        return BhojanColors.goldAccent;
    }
  }

  Color _getStatusBadgeTextColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending_payment':
      case 'placed':
        return const Color(0xFFB45309);
      case 'confirmed':
        return const Color(0xFF15803D);
      case 'cooking':
      case 'preparing':
        return BhojanColors.primaryDark;
      case 'ready':
        return const Color(0xFF0369A1);
      case 'out_for_delivery':
        return const Color(0xFF1D4ED8);
      case 'delivered':
        return const Color(0xFF15803D);
      case 'cancelled':
        return const Color(0xFFB91C1C);
      default:
        return BhojanColors.primaryDark;
    }
  }
}

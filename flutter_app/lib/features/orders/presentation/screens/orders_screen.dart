import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/routes/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/widgets/bhojan_button.dart';
import '../../../../core/widgets/veg_badge.dart';
import '../../../cart/domain/entities/cart_item.dart';
import '../../../cart/presentation/bloc/cart_bloc.dart';
import '../../../cart/presentation/bloc/cart_event.dart';
import '../../domain/entities/customer_order.dart';
import '../bloc/orders_bloc.dart';
import '../bloc/orders_event.dart';
import '../bloc/orders_state.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    context.read<OrdersBloc>().add(const OrdersLoadRequested());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BhojanColors.scaffoldBackground,
      appBar: AppBar(
        title: const Text(
          'My Orders',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: BhojanColors.onSurface,
          ),
        ),
        backgroundColor: BhojanColors.surface,
        elevation: 0.5,
        actions: [
          IconButton(
            icon: const Icon(Icons.person_outline_rounded, color: BhojanColors.onSurface),
            tooltip: 'Profile & Settings',
            onPressed: () => context.push(AppRoutes.profile),
          ),
        ],
        centerTitle: false,
        bottom: TabBar(
          controller: _tabController,
          labelColor: BhojanColors.primary,
          unselectedLabelColor: BhojanColors.onSurfaceVariant,
          indicatorColor: BhojanColors.primary,
          indicatorWeight: 3,
          labelStyle:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          tabs: const [
            Tab(text: 'Active Orders'),
            Tab(text: 'Past Orders'),
          ],
        ),
      ),
      body: BlocBuilder<OrdersBloc, OrdersState>(
        builder: (context, state) {
          if (state.isLoading && state.orders.isEmpty) {
            return const Center(
              child: CircularProgressIndicator(color: BhojanColors.primary),
            );
          }

          return TabBarView(
            controller: _tabController,
            children: [
              _buildActiveOrdersTab(state.activeOrders),
              _buildPastOrdersTab(state.pastOrders),
            ],
          );
        },
      ),
    );
  }

  Widget _buildActiveOrdersTab(List<CustomerOrder> activeOrders) {
    if (activeOrders.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: BhojanDimens.space24,
            vertical: BhojanDimens.space16,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  color: BhojanColors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.soup_kitchen_outlined,
                  size: 36,
                  color: BhojanColors.primary,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'No Active Orders',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: BhojanColors.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Hungry for authentic home-cooked meals?\nExplore fresh kitchens nearby.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: BhojanColors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              BhojanButton(
                label: 'Order Fresh Meals',
                width: 200,
                onPressed: () => context.go(AppRoutes.home),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: BhojanColors.primary,
      onRefresh: () async {
        context.read<OrdersBloc>().add(const OrdersLoadRequested());
      },
      child: ListView.builder(
        padding: const EdgeInsets.all(BhojanDimens.space16),
        itemCount: activeOrders.length,
        itemBuilder: (context, index) {
          final order = activeOrders[index];
          return _buildActiveOrderCard(order);
        },
      ),
    );
  }

  Widget _buildActiveOrderCard(CustomerOrder order) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: BhojanColors.surface,
        borderRadius: BhojanDimens.roundedCard,
        border: Border.all(color: BhojanColors.outline, width: 0.8),
        boxShadow: BhojanDimens.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Order Header with ETA
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: BhojanColors.primaryContainer.withValues(alpha: 0.6),
              borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(BhojanDimens.radiusLarge)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.delivery_dining,
                          size: 20, color: BhojanColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          order.eta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: BhojanColors.primaryDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: BhojanColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: BhojanColors.outline, width: 0.8),
                  ),
                  child: Text(
                    order.displayReference,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: BhojanColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Kitchen Details
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: BhojanColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(Icons.soup_kitchen,
                            size: 20, color: Colors.white),
                      ),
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
                  ],
                ),

                const SizedBox(height: 16),

                // Stepper Progress
                _buildTimelineProgress(order.statusStep),

                const Divider(height: 24, color: BhojanColors.outline),

                // Items list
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

                // Total and CTA
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        order.paymentMode,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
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

                const SizedBox(height: 12),

                // Responsive Dual Actions: Call Kitchen & Track Live guaranteed 0-overflow
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _showCallKitchenSheet(context, order),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: BhojanColors.primary,
                          side: const BorderSide(color: BhojanColors.outline),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20)),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text(
                          'Call Kitchen',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => context.push('/tracking/${order.id}'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: BhojanColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20)),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          elevation: 0,
                          visualDensity: VisualDensity.compact,
                        ),
                        child: Text(
                          order.paymentMode.toLowerCase().contains('direct upi') &&
                                  order.paymentMode.toLowerCase().contains('pending')
                              ? 'Pay via UPI'
                              : 'Track Live',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineProgress(int currentStep) {
    final steps = [
      'Placed',
      'Confirmed',
      'Cooking',
      'On the Way',
      'Delivered',
    ];

    // Map 6-stage lifecycle statusStep (1: Placed, 2: Confirmed, 3: Cooking, 4: Ready, 5: Out for delivery, 6: Delivered)
    // to 5 visible timeline checkpoints: 0=Placed, 1=Confirmed, 2=Cooking, 3=On the Way, 4=Delivered
    int activeIndex;
    if (currentStep <= 0) {
      activeIndex = -1; // Pending payment
    } else if (currentStep == 1) {
      activeIndex = 0; // Placed
    } else if (currentStep == 2) {
      activeIndex = 1; // Confirmed
    } else if (currentStep == 3) {
      activeIndex = 2; // Cooking
    } else if (currentStep == 4 || currentStep == 5) {
      activeIndex = 3; // On the Way
    } else {
      activeIndex = 4; // Delivered
    }

    return Row(
      children: List.generate(steps.length, (stepIndex) {
        final isCompleted = stepIndex <= activeIndex && activeIndex >= 0;
        final isCurrent = stepIndex == activeIndex;
        final isFirst = stepIndex == 0;
        final isLast = stepIndex == steps.length - 1;

        return Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: isFirst
                        ? const SizedBox()
                        : Container(
                            height: 2.5,
                            color: stepIndex <= activeIndex && activeIndex >= 0
                                ? BhojanColors.primary
                                : BhojanColors.outlineVariant,
                          ),
                  ),
                  ExcludeSemantics(
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: isCompleted
                            ? BhojanColors.primary
                            : BhojanColors.surfaceContainerLow,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isCurrent
                              ? BhojanColors.goldAccent
                              : isCompleted
                                  ? BhojanColors.primary
                                  : BhojanColors.outlineVariant,
                          width: isCurrent ? 2 : 1,
                        ),
                      ),
                      child: Center(
                        child: isCompleted
                            ? const Icon(Icons.check, size: 10, color: Colors.white)
                            : null,
                      ),
                    ),
                  ),
                  Expanded(
                    child: isLast
                        ? const SizedBox()
                        : Container(
                            height: 2.5,
                            color: stepIndex < activeIndex && activeIndex >= 0
                                ? BhojanColors.primary
                                : BhojanColors.outlineVariant,
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Semantics(
                label: isCurrent
                    ? '${steps[stepIndex]} (current step)'
                    : isCompleted
                        ? '${steps[stepIndex]} (completed)'
                        : steps[stepIndex],
                excludeSemantics: true,
                child: Text(
                  steps[stepIndex],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w500,
                    color: isCurrent
                        ? BhojanColors.primary
                        : BhojanColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildPastOrdersTab(List<CustomerOrder> pastOrders) {
    if (pastOrders.isEmpty) {
      return const Center(
        child: Text(
          'No past orders found',
          style: TextStyle(color: BhojanColors.onSurfaceVariant),
        ),
      );
    }

    return RefreshIndicator(
      color: BhojanColors.primary,
      onRefresh: () async {
        context.read<OrdersBloc>().add(const OrdersLoadRequested());
      },
      child: ListView.builder(
        padding: const EdgeInsets.all(BhojanDimens.space16),
        itemCount: pastOrders.length,
        itemBuilder: (context, index) {
          final order = pastOrders[index];
          return _buildPastOrderCard(order);
        },
      ),
    );
  }

  Widget _buildPastOrderCard(CustomerOrder order) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: BhojanColors.surface,
        borderRadius: BhojanDimens.roundedCard,
        border: Border.all(color: BhojanColors.outline, width: 0.8),
        boxShadow: BhojanDimens.cardShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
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
                        '${order.createdAt.day}/${order.createdAt.month}/${order.createdAt.year} • ${order.id}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: BhojanColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: BhojanColors.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle,
                          size: 12, color: BhojanColors.primary),
                      SizedBox(width: 4),
                      Text(
                        'Delivered',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: BhojanColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 16, color: BhojanColors.outline),
            ...order.items.map((item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      BhojanVegBadge(isVeg: item.isVeg, size: 12),
                      const SizedBox(width: 6),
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
                          color: BhojanColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )),
            const Divider(height: 16, color: BhojanColors.outline),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      '₹${order.total}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: BhojanColors.onSurface,
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => _showReceiptDialog(context, order),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                      ),
                      child: const Text(
                        'View Bill',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: BhojanColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: () => _showRateDialog(context, order),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: BhojanColors.goldDark,
                        side: const BorderSide(color: BhojanColors.outline),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20)),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            order.rating != null
                                ? Icons.star
                                : Icons.star_border,
                            size: 14,
                            color: BhojanColors.goldAccent,
                          ),
                          const SizedBox(width: 4),
                          Text(order.rating != null
                              ? '${order.rating}★'
                              : 'Rate'),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => _reorder(context, order),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: BhojanColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20)),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        elevation: 0,
                      ),
                      child: const Text('Reorder'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showCallKitchenSheet(BuildContext context, CustomerOrder order) {
    showModalBottomSheet(
      context: context,
      backgroundColor: BhojanColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: BhojanColors.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Icon(Icons.soup_kitchen,
                  size: 36, color: BhojanColors.primary),
              const SizedBox(height: 10),
              Text(
                'Connect with ${order.kitchenName}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: BhojanColors.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Home chefs personally supervise cooking and dispatch.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: BhojanColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: const Icon(Icons.phone, color: BhojanColors.primary),
                title: const Text('Home Chef Direct Line'),
                subtitle: Text(
                  order.kitchenPhone != null && order.kitchenPhone!.isNotEmpty
                      ? (order.kitchenPhone!.startsWith('+91')
                          ? order.kitchenPhone!
                          : '+91 ${order.kitchenPhone}')
                      : '+91 88856 68863',
                ),
                trailing: ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    final phone = order.kitchenPhone ?? '918885668863';
                    try {
                      const channel =
                          MethodChannel('com.bhojanos.customer/speech');
                      await channel.invokeMethod(
                          'launchDialer', {'phone': phone});
                    } catch (e) {
                      debugPrint('[OrdersScreen] launchDialer error: $e');
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: BhojanColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Call'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showReceiptDialog(BuildContext context, CustomerOrder order) {
    final subtotal =
        order.items.fold<int>(0, (sum, i) => sum + (i.price * i.qty));
    const deliveryFee = 35;
    const packagingFee = 25;
    final gst = ((subtotal * 0.05).round());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: BhojanColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.receipt_long, color: BhojanColors.primary),
            const SizedBox(width: 8),
            Text(
              'Bill Receipt - ${order.id}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                order.kitchenName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: BhojanColors.onSurface,
                ),
              ),
              Text(
                'Delivery to: ${order.deliveryAddress ?? 'TBD'}',
                style: const TextStyle(
                  fontSize: 11,
                  color: BhojanColors.onSurfaceVariant,
                ),
              ),
              const Divider(height: 20),
              ...order.items.map((i) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('${i.name} x ${i.qty}',
                            style: const TextStyle(fontSize: 12)),
                        Text('₹${i.price * i.qty}',
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  )),
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Item Subtotal',
                      style: TextStyle(
                          fontSize: 12, color: BhojanColors.onSurfaceVariant)),
                  Text('₹$subtotal', style: const TextStyle(fontSize: 12)),
                ],
              ),
              const SizedBox(height: 4),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Packaging Fee',
                      style: TextStyle(
                          fontSize: 12, color: BhojanColors.onSurfaceVariant)),
                  Text('₹$packagingFee', style: TextStyle(fontSize: 12)),
                ],
              ),
              const SizedBox(height: 4),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Delivery Fee',
                      style: TextStyle(
                          fontSize: 12, color: BhojanColors.onSurfaceVariant)),
                  Text('₹$deliveryFee', style: TextStyle(fontSize: 12)),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('GST (5%)',
                      style: TextStyle(
                          fontSize: 12, color: BhojanColors.onSurfaceVariant)),
                  Text('₹$gst', style: const TextStyle(fontSize: 12)),
                ],
              ),
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Total Paid',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  Text('₹${order.total}',
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: BhojanColors.primary)),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showRateDialog(BuildContext context, CustomerOrder order) {
    int selectedRating = order.rating ?? 5;
    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: BhojanColors.surface,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'Rate Your Meal',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'How was your food from ${order.kitchenName}?',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: BhojanColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (idx) {
                  final star = idx + 1;
                  return IconButton(
                    icon: Icon(
                      star <= selectedRating ? Icons.star : Icons.star_border,
                      size: 32,
                      color: BhojanColors.goldAccent,
                    ),
                    onPressed: () {
                      setDialogState(() => selectedRating = star);
                    },
                  );
                }),
              ),
              const SizedBox(height: 8),
              Text(
                selectedRating == 5
                    ? 'Pure Home Bliss! Highly Recommended'
                    : selectedRating >= 4
                        ? 'Great Homestyle Flavor'
                        : 'Average Experience',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: BhojanColors.primary,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                context.read<OrdersBloc>().add(
                      OrderRateRequested(
                        orderId: order.id,
                        rating: selectedRating,
                      ),
                    );
                Navigator.pop(dialogCtx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Thanks for rating ${order.kitchenName}!'),
                    backgroundColor: BhojanColors.primary,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: BhojanColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Submit Rating'),
            ),
          ],
        ),
      ),
    );
  }

  void _reorder(BuildContext context, CustomerOrder order) {
    final cartBloc = context.read<CartBloc>();
    for (final item in order.items) {
      cartBloc.add(
        AddToCartRequested(
          CartItem(
            id: '${item.id}_${DateTime.now().millisecondsSinceEpoch}',
            dishId: item.id,
            name: item.name,
            kitchenId: order.kitchenId,
            kitchenName: order.kitchenName,
            unitPrice: item.price,
            quantity: item.qty,
            isVeg: item.isVeg,
            customizationSummary: item.portion,
          ),
        ),
      );
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'Added ${order.items.length} items from ${order.kitchenName} to cart!'),
        backgroundColor: BhojanColors.primary,
      ),
    );

    context.go(AppRoutes.cart);
  }
}

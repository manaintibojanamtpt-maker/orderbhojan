import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:orderbhojan/core/di/injection.dart';
import 'package:orderbhojan/features/orders/data/repositories/orders_repository_impl.dart';
import 'package:orderbhojan/features/orders/domain/entities/customer_order.dart';
import 'package:orderbhojan/features/orders/domain/repositories/orders_repository.dart';
import 'package:orderbhojan/features/orders/presentation/screens/order_tracking_screen.dart';

class _FakeOrdersRepository implements OrdersRepository {
  CustomerOrder currentOrder;
  final StreamController<CustomerOrder?> _controller =
      StreamController<CustomerOrder?>.broadcast();

  _FakeOrdersRepository(this.currentOrder);

  @override
  Future<CustomerOrder?> getOrderById(String orderId) async => currentOrder;

  @override
  Stream<CustomerOrder?> watchOrder(String orderId) async* {
    yield currentOrder;
    yield* _controller.stream;
  }

  void pushUpdate(CustomerOrder updated) {
    currentOrder = updated;
    _controller.add(updated);
  }

  @override
  Future<List<CustomerOrder>> getOrders() async => [currentOrder];

  @override
  Future<CustomerOrder> placeOrder(CustomerOrder order) async => order;

  @override
  Future<OrderPlaceResult> placeOrderWithResult(CustomerOrder order) async =>
      OrderPlaceResult(order, persisted: true);

  @override
  Future<void> updateOrderRating(String orderId, int rating) async {}

  @override
  Future<void> updateOrderStatus(String orderId, String status, int step) async {}

  @override
  Future<void> rateOrder(String orderId, int rating) async {}

  @override
  Future<PaymentClaimResult> claimPayment(
    String orderId, {
    required String phone,
    String? upiReference,
  }) async =>
      PaymentClaimResult(orderId, PaymentClaimStatus.pending);

  @override
  Future<void> clearOrders() async {}

  void dispose() {
    _controller.close();
  }
}

CustomerOrder _makeOrder({
  String status = 'out_for_delivery',
  int statusStep = 5,
  DeliveryTrackingInfo? delivery,
}) {
  return CustomerOrder(
    id: 'ord_161850',
    orderNumber: '161850',
    kitchenId: 'mana_inti',
    kitchenName: 'Mana Inti Kitchen',
    kitchenAddress: 'Kothrud, Pune',
    items: const [
      CustomerOrderItem(
        id: 'd1',
        name: 'Andhra Veg Thali',
        qty: 1,
        price: 180,
        isVeg: true,
      ),
    ],
    total: 180,
    status: status,
    statusStep: statusStep,
    eta: status == 'delivered' ? 'Delivered' : 'Arriving in 15 mins',
    paymentMode: 'Cash on Delivery (COD)',
    deliveryAddress: 'Flat 507, Pune',
    createdAt: DateTime(2026, 11, 28, 10, 0),
    delivery: delivery,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<MethodCall> platformCalls = [];

  setUp(() async {
    platformCalls.clear();
    await sl.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.bhojanos.customer/platform'),
      (MethodCall call) async {
        platformCalls.add(call);
        return true;
      },
    );
  });

  tearDown(() async {
    await sl.reset();
  });

  group('Phase 3.3C — Flutter Third-Party Delivery Partner Card', () {
    testWidgets('1. No delivery assignment: partner card is hidden', (tester) async {
      final repo = _FakeOrdersRepository(_makeOrder(delivery: null));
      sl.registerSingleton<OrdersRepository>(repo);

      await tester.pumpWidget(
        const MaterialApp(home: OrderTrackingScreen(orderId: 'ord_161850')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('delivery_partner_card')), findsNothing);
      repo.dispose();
    });

    testWidgets('2. Partner assigned without rider shows awaiting rider message', (tester) async {
      final repo = _FakeOrdersRepository(
        _makeOrder(
          delivery: const DeliveryTrackingInfo(
            partnerCode: 'rapido',
            partnerName: 'Rapido',
            assignmentStatus: 'partner_assigned',
          ),
        ),
      );
      sl.registerSingleton<OrdersRepository>(repo);

      await tester.pumpWidget(
        const MaterialApp(home: OrderTrackingScreen(orderId: 'ord_161850')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('delivery_partner_card')), findsOneWidget);
      expect(find.text('Rapido — Out for delivery'), findsOneWidget);
      expect(find.text('Awaiting rider assignment'), findsOneWidget);
      expect(find.byKey(const Key('call_rider_button')), findsNothing);
      expect(find.byKey(const Key('track_delivery_button')), findsNothing);
      repo.dispose();
    });

    testWidgets('3-6. Rider assigned + valid HTTPS tracking URL renders Call & Track actions',
        (tester) async {
      final repo = _FakeOrdersRepository(
        _makeOrder(
          delivery: const DeliveryTrackingInfo(
            partnerCode: 'rapido',
            partnerName: 'Rapido',
            riderName: 'Raju',
            riderPhone: '+919876543210',
            trackingUrl: 'https://rapido.bike/track/161850',
            estimatedDeliveryMinutes: 15,
            assignmentStatus: 'rider_assigned',
          ),
        ),
      );
      sl.registerSingleton<OrdersRepository>(repo);

      await tester.pumpWidget(
        const MaterialApp(home: OrderTrackingScreen(orderId: 'ord_161850')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Rapido — Out for delivery'), findsOneWidget);
      expect(find.text('Rider: Raju'), findsOneWidget);
      expect(find.text('+919876543210'), findsOneWidget);
      expect(find.byKey(const Key('call_rider_button')), findsOneWidget);
      expect(find.byKey(const Key('track_delivery_button')), findsOneWidget);

      // No automatic call or external URL launch
      expect(platformCalls, isEmpty);

      // Explicit tap on Call Rider invokes launchDialer
      await tester.ensureVisible(find.byKey(const Key('call_rider_button')));
      await tester.tap(find.byKey(const Key('call_rider_button')));
      await tester.pump();
      expect(platformCalls.any((c) => c.method == 'launchDialer' && c.arguments['phone'] == '+919876543210'), isTrue);

      // Explicit tap on Track Delivery invokes openExternalUrl
      await tester.ensureVisible(find.byKey(const Key('track_delivery_button')));
      await tester.tap(find.byKey(const Key('track_delivery_button')));
      await tester.pump();
      expect(
        platformCalls.any((c) => c.method == 'openExternalUrl' && c.arguments['url'] == 'https://rapido.bike/track/161850'),
        isTrue,
      );
      repo.dispose();
    });

    testWidgets('7. Rider reassignment updates UI cleanly via stream/refresh', (tester) async {
      final repo = _FakeOrdersRepository(
        _makeOrder(
          delivery: const DeliveryTrackingInfo(
            partnerCode: 'rapido',
            partnerName: 'Rapido',
            riderName: 'Raju',
            riderPhone: '9876543210',
          ),
        ),
      );
      sl.registerSingleton<OrdersRepository>(repo);

      await tester.pumpWidget(
        const MaterialApp(home: OrderTrackingScreen(orderId: 'ord_161850')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Rider: Raju'), findsOneWidget);

      repo.pushUpdate(
        _makeOrder(
          delivery: const DeliveryTrackingInfo(
            partnerCode: 'porter',
            partnerName: 'Porter',
            riderName: 'Suresh',
            riderPhone: '9123456789',
            trackingUrl: 'https://porter.in/track/999',
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Porter — Out for delivery'), findsOneWidget);
      expect(find.text('Rider: Suresh'), findsOneWidget);
      expect(find.byKey(const Key('track_delivery_button')), findsOneWidget);
      repo.dispose();
    });

    testWidgets('8. Completed order preserves timeline and marks partner delivery as Delivered',
        (tester) async {
      final repo = _FakeOrdersRepository(
        _makeOrder(
          status: 'delivered',
          statusStep: 6,
          delivery: const DeliveryTrackingInfo(
            partnerCode: 'rapido',
            partnerName: 'Rapido',
            riderName: 'Raju',
          ),
        ),
      );
      sl.registerSingleton<OrdersRepository>(repo);

      await tester.pumpWidget(
        const MaterialApp(home: OrderTrackingScreen(orderId: 'ord_161850')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Rapido — Delivered'), findsOneWidget);
      expect(find.text('Out for delivery'), findsNothing);
      repo.dispose();
    });

    testWidgets('9-10. Small screen 360x640 renders without RenderFlex overflow', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _FakeOrdersRepository(
        _makeOrder(
          delivery: const DeliveryTrackingInfo(
            partnerCode: 'shadowfax',
            partnerName: 'Shadowfax Express Delivery',
            riderName: 'Venkateshwara Rao',
            riderPhone: '+919876543210',
            trackingUrl: 'https://shadowfax.in/track/ord_161850',
            estimatedDeliveryMinutes: 12,
          ),
        ),
      );
      sl.registerSingleton<OrdersRepository>(repo);

      await tester.pumpWidget(
        const MaterialApp(home: OrderTrackingScreen(orderId: 'ord_161850')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('delivery_partner_card')), findsOneWidget);
      expect(tester.takeException(), isNull);
      repo.dispose();
    });

    test('11. OrdersRepositoryImpl parses delivery metadata and rejects non-HTTPS URLs', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = OrdersRepositoryImpl(prefs: prefs);
      final mapped = repo.mapTrackingResponseForTest(
        {
          'orderId': 'ord_161850',
          'orderNumber': 161850,
          'status': 'OUT_FOR_DELIVERY',
          'delivery': {
            'partner': 'Rapido',
            'partnerCode': 'rapido',
            'partnerName': 'Rapido',
            'riderName': 'Raju',
            'riderPhone': '9876543210',
            'trackingUrl': 'https://rapido.bike/track/161850',
            'estimatedDeliveryMinutes': 15,
            'assignmentStatus': 'rider_assigned',
          },
        },
        'ord_161850',
      );

      expect(mapped, isNotNull);
      expect(mapped!.delivery?.partnerName, 'Rapido');
      expect(mapped.delivery?.riderName, 'Raju');
      expect(mapped.delivery?.riderPhone, '9876543210');
      expect(mapped.delivery?.validatedTrackingUri?.toString(), 'https://rapido.bike/track/161850');

      final badUrlMapped = repo.mapTrackingResponseForTest(
        {
          'orderId': 'ord_161850',
          'status': 'OUT_FOR_DELIVERY',
          'delivery': {
            'partner': 'Rapido',
            'trackingUrl': 'http://insecure.example.com/123',
          },
        },
        'ord_161850',
      );
      expect(badUrlMapped?.delivery?.validatedTrackingUri, isNull);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:orderbhojan/core/services/preferences_service.dart';
import 'package:orderbhojan/core/di/injection.dart';
import 'package:orderbhojan/features/cart/domain/entities/cart_item.dart';
import 'package:orderbhojan/features/cart/presentation/bloc/cart_bloc.dart';
import 'package:orderbhojan/features/cart/presentation/bloc/cart_event.dart';
import 'package:orderbhojan/features/cart/presentation/screens/cart_screen.dart';
import 'package:orderbhojan/features/location/domain/models/delivery_location.dart';
import 'package:orderbhojan/features/location/domain/repositories/location_repository.dart';
import 'package:orderbhojan/features/location/presentation/bloc/location_bloc.dart';

class StubLocationRepo implements LocationRepository {
  @override
  Future<DeliveryLocation> getCurrentGpsLocation() async => const DeliveryLocation(formattedAddress: 'Madhapur, Hyderabad');
  @override
  Future<String> reverseGeocode({required double lat, required double lng, String? language}) async => 'Madhapur, Hyderabad';
  @override
  Future<List<SavedAddress>> getSavedAddresses() async => [];
  @override
  Future<SavedAddress> saveAddress(SavedAddress address) async => address;
  @override
  Future<void> deleteAddress(String id) async {}
  @override
  Future<void> setDefaultAddress(String id) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Direct Cart Widget Tests', () {
    testWidgets('CartScreen displays Direct cart section without Swiggy',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final prefsService = PreferencesService(prefs);

      if (!sl.isRegistered<PreferencesService>()) {
        sl.registerSingleton<PreferencesService>(prefsService);
      }

      final directCartBloc = CartBloc();
      final locationBloc = LocationBloc(
        repository: StubLocationRepo(),
        prefs: prefsService,
      );

      // Add Direct Item
      directCartBloc.add(const AddToCartRequested(
        CartItem(
          id: 'item_direct_1',
          dishId: 'direct_dish_1',
          name: 'Home Cooked Andhra Thali',
          unitPrice: 180,
          quantity: 1,
          isVeg: true,
          kitchenId: 'amma_kitchen',
          kitchenName: 'Amma Vantalu',
        ),
      ));

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<CartBloc>.value(value: directCartBloc),
            BlocProvider<LocationBloc>.value(value: locationBloc),
          ],
          child: const MaterialApp(
            home: CartScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Swiggy is completely absent
      expect(find.text('[SWIGGY]'), findsNothing);
      expect(find.text('Proceed to Swiggy Checkout [SIMULATED]'), findsNothing);

      // Verify Direct Kitchen Section is present
      expect(find.text('Home Cooked Andhra Thali'), findsOneWidget);
    });
  });
}

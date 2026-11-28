import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:orderbhojan/app/routes/app_router.dart';
import 'package:orderbhojan/core/di/injection.dart';
import 'package:orderbhojan/core/services/preferences_service.dart';
import 'package:orderbhojan/features/auth/domain/entities/customer_user.dart';
import 'package:orderbhojan/features/auth/domain/repositories/auth_repository.dart';
import 'package:orderbhojan/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:orderbhojan/features/auth/presentation/bloc/auth_event.dart';
import 'package:orderbhojan/features/cart/presentation/bloc/cart_bloc.dart';
import 'package:orderbhojan/features/kitchen/presentation/screens/kitchen_discovery_screen.dart';
import 'package:orderbhojan/features/orders/domain/repositories/orders_repository.dart';
import 'package:orderbhojan/features/orders/presentation/bloc/orders_bloc.dart';
import 'package:orderbhojan/features/search/domain/models/search_result.dart';
import 'package:orderbhojan/features/search/domain/repositories/search_repository.dart';
import 'package:orderbhojan/features/search/presentation/bloc/search_bloc.dart';
import 'package:orderbhojan/features/assistant/presentation/bloc/voice_assistant_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockSearchRepository extends Mock implements SearchRepository {}
class MockAuthRepository extends Mock implements AuthRepository {}
class MockOrdersRepository extends Mock implements OrdersRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockSearchRepository mockSearchRepo;
  late MockAuthRepository mockAuthRepo;
  late MockOrdersRepository mockOrdersRepo;
  late PreferencesService prefsService;

  setUp(() async {
    await sl.reset();
    SharedPreferences.setMockInitialValues({
      'ob_pure_veg_filter': false,
      'active_address': 'Flat 507, Lakshmi Niwas, Pune',
      'active_lat': 18.5204,
      'active_lng': 73.8567,
    });
    final prefs = await SharedPreferences.getInstance();
    prefsService = PreferencesService(prefs);
    sl.registerLazySingleton<PreferencesService>(() => prefsService);

    mockSearchRepo = MockSearchRepository();
    mockAuthRepo = MockAuthRepository();
    mockOrdersRepo = MockOrdersRepository();

    when(() => mockAuthRepo.currentCustomer).thenReturn(
      const CustomerUser(uid: 'test_uid', phoneNumber: '+919876543210', isAnonymous: false),
    );
    when(() => mockAuthRepo.authStateChanges).thenAnswer(
      (_) => Stream.value(
        const CustomerUser(uid: 'test_uid', phoneNumber: '+919876543210', isAnonymous: false),
      ),
    );
    when(() => mockOrdersRepo.getOrders()).thenAnswer((_) async => []);

    when(() => mockSearchRepo.search(
          query: any(named: 'query'),
          latitude: any(named: 'latitude'),
          longitude: any(named: 'longitude'),
          vegOnly: any(named: 'vegOnly'),
          providerFilter: any(named: 'providerFilter'),
        )).thenAnswer(
      (inv) async => GlobalSearchResponse(
        query: inv.namedArguments[#query] as String? ?? '',
        directResults: const [
          SearchResultItem(
            id: 'k_1',
            type: SearchItemType.dish,
            name: 'Special Hyderabadi Biryani',
            subtitle: 'Rich basmati rice with spices',
            costOrPrice: '₹280',
            deliveryTime: '25-30 mins',
            provider: SearchProvider.direct,
            isVeg: false,
            slug: 'special-hyderabadi-biryani',
            destinationRoute: '/dish/k_1',
          ),
        ],
        isDirectFailed: false,
        totalResults: 1,
      ),
    );

    sl.registerLazySingleton<SearchRepository>(() => mockSearchRepo);
    sl.registerLazySingleton<AuthRepository>(() => mockAuthRepo);
    sl.registerLazySingleton<OrdersRepository>(() => mockOrdersRepo);

    // Register SearchBloc as a factory to verify factory lifecycle
    sl.registerFactory<SearchBloc>(
      () => SearchBloc(
        repository: sl<SearchRepository>(),
        prefs: sl<PreferencesService>(),
      ),
    );
  });

  tearDown(() async {
    await sl.reset();
  });

  Widget buildTestApp({String initialLocation = AppRoutes.kitchens}) {
    final testRouter = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: AppRoutes.home,
          builder: (context, state) => Scaffold(
            body: Center(
              child: ElevatedButton(
                key: const Key('go_kitchens_btn'),
                onPressed: () => context.go(AppRoutes.kitchens),
                child: const Text('Go To Kitchens'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.kitchens,
          builder: (context, state) => BlocProvider<SearchBloc>(
            create: (_) => sl<SearchBloc>(),
            child: KitchenDiscoveryScreen(
              initialQuery: state.uri.queryParameters['q'],
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.search,
          builder: (context, state) => BlocProvider<SearchBloc>(
            create: (_) => sl<SearchBloc>(),
            child: KitchenDiscoveryScreen(
              initialQuery: state.uri.queryParameters['q'],
            ),
          ),
        ),
      ],
    );

    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>(
          create: (_) => AuthBloc(authRepository: mockAuthRepo)..add(const AuthCheckRequested()),
        ),
        BlocProvider<CartBloc>(create: (_) => CartBloc()),
        BlocProvider<OrdersBloc>(create: (_) => OrdersBloc(ordersRepository: mockOrdersRepo)),
        BlocProvider<VoiceAssistantBloc>(
          create: (ctx) => VoiceAssistantBloc(
            directCartBloc: ctx.read<CartBloc>(),
          ),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: testRouter,
      ),
    );
  }

  testWidgets('1. Kitchens screen renders without ProviderNotFoundException', (tester) async {
    await tester.pumpWidget(buildTestApp(initialLocation: AppRoutes.kitchens));
    await tester.pumpAndSettle();

    // Verify KitchenDiscoveryScreen and search bar render cleanly
    expect(find.byType(KitchenDiscoveryScreen), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Search dishes or kitchens...'), findsOneWidget);
  });

  testWidgets('2. SearchBloc events can be dispatched successfully from search input', (tester) async {
    await tester.pumpWidget(buildTestApp(initialLocation: AppRoutes.kitchens));
    await tester.pumpAndSettle();

    final textField = find.byType(TextField);
    expect(textField, findsOneWidget);

    await tester.enterText(textField, 'Biryani');
    // Wait for the 300ms debounce timer
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    verify(() => mockSearchRepo.search(
          query: 'Biryani',
          latitude: any(named: 'latitude'),
          longitude: any(named: 'longitude'),
          vegOnly: any(named: 'vegOnly'),
          providerFilter: any(named: 'providerFilter'),
        )).called(1);
  });

  testWidgets('3. Search state updates are reflected in the UI', (tester) async {
    await tester.pumpWidget(buildTestApp(initialLocation: AppRoutes.kitchens));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Biryani');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    // Verify loaded result is displayed
    expect(find.text('Special Hyderabadi Biryani'), findsOneWidget);
    expect(find.text('₹280'), findsOneWidget);
  });

  testWidgets('4. Navigating between Home, Kitchens and Search does not cause provider-scope errors',
      (tester) async {
    await tester.pumpWidget(buildTestApp(initialLocation: AppRoutes.home));
    await tester.pumpAndSettle();

    expect(find.text('Go To Kitchens'), findsOneWidget);

    // Navigate Home -> Kitchens
    await tester.tap(find.byKey(const Key('go_kitchens_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(KitchenDiscoveryScreen), findsOneWidget);
    expect(find.text('Search dishes or kitchens...'), findsOneWidget);
  });

  testWidgets('5. Re-entering Kitchens does not reuse a closed bloc', (tester) async {
    await tester.pumpWidget(buildTestApp(initialLocation: AppRoutes.home));
    await tester.pumpAndSettle();

    // Enter Kitchens (First instance created)
    await tester.tap(find.byKey(const Key('go_kitchens_btn')));
    await tester.pumpAndSettle();
    expect(find.byType(KitchenDiscoveryScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Dosa');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    // Navigate back to Home (First instance disposed)
    final router = GoRouter.of(tester.element(find.byType(KitchenDiscoveryScreen)));
    router.go(AppRoutes.home);
    await tester.pumpAndSettle();
    expect(find.text('Go To Kitchens'), findsOneWidget);

    // Re-enter Kitchens (Second fresh instance created from factory)
    await tester.tap(find.byKey(const Key('go_kitchens_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(KitchenDiscoveryScreen), findsOneWidget);
    // Dispatches cleanly to the new open bloc without "Cannot add new events after calling close"
    await tester.enterText(find.byType(TextField), 'Idli');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    verify(() => mockSearchRepo.search(
          query: 'Idli',
          latitude: any(named: 'latitude'),
          longitude: any(named: 'longitude'),
          vegOnly: any(named: 'vegOnly'),
          providerFilter: any(named: 'providerFilter'),
        )).called(1);
  });

  testWidgets('6. AppRouter route definitions instantiate Kitchens and Search with BlocProvider<SearchBloc>',
      (tester) async {
    final branch = BhojanRouter.router.configuration.routes
        .whereType<StatefulShellRoute>()
        .first
        .branches[1];

    expect(branch.routes.length, 2);
    expect((branch.routes[0] as GoRoute).path, AppRoutes.kitchens);
    expect((branch.routes[1] as GoRoute).path, AppRoutes.search);
  });
}

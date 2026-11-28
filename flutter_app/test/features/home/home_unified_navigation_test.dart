import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orderbhojan/app/routes/app_router.dart';
import 'package:orderbhojan/features/home/domain/provider_filter.dart';
import 'package:orderbhojan/features/home/presentation/widgets/home_provider_filter_chips.dart';
import 'package:orderbhojan/features/home/presentation/widgets/home_voice_hero_card.dart';
import 'package:orderbhojan/features/assistant/services/voice_action_coordinator.dart';
import 'package:orderbhojan/features/assistant/services/voice_stream_service.dart';

class _FakeVoiceStreamService extends VoiceStreamService {
  VoiceStreamState _mockState = VoiceStreamState.idle;

  @override
  VoiceStreamState get state => _mockState;

  @override
  Future<bool> startStreaming({
    String? language = 'unknown',
    List<String>? keyterms,
  }) async {
    _mockState = VoiceStreamState.listening;
    return true;
  }

  @override
  Future<void> stopStreaming() async {
    _mockState = VoiceStreamState.processing;
  }

  @override
  Future<void> cancelStreaming() async {
    _mockState = VoiceStreamState.idle;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    final fakeStream = _FakeVoiceStreamService();
    VoiceActionCoordinator.resetForTesting(
      VoiceActionCoordinator.forTesting(streamService: fakeStream),
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.bhojanos.customer/platform'),
      (MethodCall methodCall) async {
        return true;
      },
    );
  });
  group('Milestone 6.2 - HomeProviderFilter Enum', () {
    test('contains all, kitchens in expected order without swiggy', () {
      expect(HomeProviderFilter.values.length, 2);
      expect(HomeProviderFilter.values[0], HomeProviderFilter.all);
      expect(HomeProviderFilter.values[1], HomeProviderFilter.kitchens);
    });

    test('displayName and subtitle return correct strings', () {
      expect(HomeProviderFilter.all.displayName, 'All Food');
      expect(HomeProviderFilter.kitchens.displayName, 'Home Kitchens');

      expect(HomeProviderFilter.all.subtitle, 'All local kitchens');
      expect(HomeProviderFilter.kitchens.subtitle, 'Direct kitchens');
    });
  });

  group('Milestone 6.2 - HomeProviderFilterChips Widget', () {
    testWidgets('renders provider chips without swiggy',
        (tester) async {
      HomeProviderFilter active = HomeProviderFilter.all;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return HomeProviderFilterChips(
                  activeFilter: active,
                  onFilterChanged: (newFilter) {
                    setState(() => active = newFilter);
                  },
                );
              },
            ),
          ),
        ),
      );

      // Verify labels
      expect(find.text('All Food'), findsOneWidget);
      expect(find.text('Home Kitchens'), findsOneWidget);
      expect(find.text('Swiggy'), findsNothing);

      // Verify badge
      expect(find.text('Direct'), findsOneWidget);
      expect(find.text('SIMULATED'), findsNothing);

      // Tap on 'Home Kitchens' chip
      await tester.tap(find.text('Home Kitchens'));
      await tester.pumpAndSettle();

      expect(active, HomeProviderFilter.kitchens);
    });
  });

  group('Milestone 6.2 - HomeVoiceHeroCard Widget', () {
    testWidgets('renders Sarvam AI voice ordering card with multilingual labels',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: HomeVoiceHeroCard(),
          ),
        ),
      );

      expect(find.text('Order with Voice'), findsOneWidget);
      expect(find.text('AI VOICE ORDERING'), findsOneWidget);
      expect(find.text('తెలుగు · हिंदी · English'), findsOneWidget);
      expect(find.text('Tap to speak'), findsOneWidget);

      // Verify prompt chips
      expect(find.text('Biryani under 200'), findsOneWidget);
      expect(find.text('Pure veg thali'), findsOneWidget);
      expect(find.text('Home meals near me'), findsOneWidget);
    });

    testWidgets('tapping hero card triggers VoiceActionCoordinator session',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: HomeVoiceHeroCard(),
          ),
        ),
      );

      // Tap on hero card
      await tester.tap(find.text('Order with Voice'));
      await tester.pumpAndSettle();

      // Verify coordinator was activated
      expect(VoiceActionCoordinator.instance.currentState.isVisible, isTrue);
      expect(VoiceActionCoordinator.instance.currentState.state, VoiceCapsuleState.listening);

      // Clean up session
      await VoiceActionCoordinator.instance.endSession();
    });
  });

  group('Milestone 6.2 - Navigation Route Definitions', () {
    test('core tab routes are defined and match spec without swiggy', () {
      expect(AppRoutes.home, '/');
      expect(AppRoutes.kitchens, '/kitchens');
      expect(AppRoutes.cart, '/cart');
      expect(AppRoutes.orders, '/orders');
      expect(AppRoutes.profile, '/profile');
      expect(AppRoutes.search, '/search');
    });

    test('BhojanRouter has 4 primary stateful shell branches configured (Home, Kitchens, Cart, Orders)', () {
      final router = BhojanRouter.router;
      expect(router, isNotNull);

      // Find the StatefulShellRoute
      final shellRoutes = router.configuration.routes
          .whereType<StatefulShellRoute>()
          .toList();

      expect(shellRoutes.isNotEmpty, isTrue);
      final shellRoute = shellRoutes.first;
      expect(shellRoute.branches.length, 4);

      // Verify Profile exists and Swiggy is removed from top-level GoRoutes
      final topLevelRoutes = router.configuration.routes
          .whereType<GoRoute>()
          .map((r) => r.path)
          .toSet();
      expect(topLevelRoutes.contains('/swiggy'), isFalse);
      expect(topLevelRoutes.contains(AppRoutes.profile), isTrue);
    });
  });
}

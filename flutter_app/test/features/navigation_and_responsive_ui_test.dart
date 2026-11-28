import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:orderbhojan/app/app.dart';
import 'package:orderbhojan/app/routes/app_router.dart';
import 'package:orderbhojan/core/di/injection.dart';
import 'package:orderbhojan/core/services/preferences_service.dart';
import 'package:orderbhojan/features/assistant/presentation/widgets/ambient_voice_overlay.dart';
import 'package:orderbhojan/features/assistant/services/voice_action_coordinator.dart';
import 'package:orderbhojan/features/assistant/services/voice_stream_service.dart';
import 'package:orderbhojan/features/cart/presentation/bloc/cart_bloc.dart';
import 'package:orderbhojan/features/cart/presentation/bloc/cart_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockVoiceStreamService extends VoiceStreamService {
  VoiceStreamState _mockState = VoiceStreamState.idle;

  @override
  VoiceStreamState get state => _mockState;

  @override
  Future<bool> startStreaming({String? language = 'unknown', List<String>? keyterms}) async {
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

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await configureDependencies(firebaseInitialized: false);

    final fakeStream = _MockVoiceStreamService();
    VoiceActionCoordinator.resetForTesting(
      VoiceActionCoordinator.forTesting(streamService: fakeStream),
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.bhojanos.customer/platform'),
      (MethodCall methodCall) async => true,
    );
  });

  Widget buildTestableApp({Size? size, double textScale = 1.0}) {
    return MediaQuery(
      data: MediaQueryData(
        size: size ?? const Size(360, 800),
        textScaler: TextScaler.linear(textScale),
      ),
      child: const OrderBhojanApp(),
    );
  }

  group('Phase 3.2A — 4-Destination Bottom Navigation & Architecture', () {
    test('Router defines 4 primary stateful branches', () {
      final router = BhojanRouter.router;
      final shellRoutes = router.configuration.routes
          .whereType<StatefulShellRoute>()
          .toList();

      expect(shellRoutes.isNotEmpty, isTrue);
      final shellRoute = shellRoutes.first;
      expect(shellRoute.branches.length, 4,
          reason: 'Must adopt exactly 4 primary navigation branches');

      // Verify Profile exists and Swiggy is removed from top-level routes
      final topLevelPaths = router.configuration.routes
          .whereType<GoRoute>()
          .map((r) => r.path)
          .toSet();
      expect(topLevelPaths.contains('/swiggy'), isFalse);
      expect(topLevelPaths.contains(AppRoutes.profile), isTrue);
    });

    testWidgets('Renders exactly 4 bottom nav items with zero label clipping',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));

      BhojanRouter.router.go(AppRoutes.home);
      await tester.pumpWidget(buildTestableApp(size: const Size(360, 800)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify the 4 primary tabs are present
      expect(find.text('Home'), findsWidgets);
      expect(find.text('Kitchens'), findsWidgets);
      expect(find.text('Cart'), findsWidgets);
      expect(find.text('Orders'), findsWidgets);

      // Verify bottom bar exists
      final bottomBarFinder = find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_BhojanBottomBar',
      );
      expect(bottomBarFinder, findsOneWidget);

      // Verify Semantics labels on navigation tabs
      expect(find.bySemanticsLabel('Home tab, 1 of 4'), findsOneWidget);
      expect(find.bySemanticsLabel('Kitchens tab, 2 of 4'), findsOneWidget);
      expect(find.bySemanticsLabel('Cart tab, 3 of 4'), findsOneWidget);
      expect(find.bySemanticsLabel('Orders tab, 4 of 4'), findsOneWidget);
    });

    testWidgets('Voice assistant is accessible via floating ambient entry point',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));

      BhojanRouter.router.go(AppRoutes.home);
      await tester.pumpWidget(buildTestableApp(size: const Size(360, 800)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Floating button exists
      final floatingVoiceBtn = find.bySemanticsLabel('Voice Assistant Aparna. Tap to speak.');
      expect(floatingVoiceBtn, findsOneWidget);

      // Tapping it starts session
      await tester.tap(floatingVoiceBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(VoiceActionCoordinator.instance.currentState.isVisible, isTrue);
      await VoiceActionCoordinator.instance.endSession();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    });
  });

  group('Phase 3.2B — Ambient Voice Capsule Fractional Animation & Non-Blocking Overlay', () {
    testWidgets('Capsule overlay uses AnimatedSlide without hardcoded -160 offset',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AmbientVoiceOverlay(
              child: Container(color: Colors.white),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check AnimatedSlide exists in AmbientVoiceOverlay
      final animatedSlideFinder = find.descendant(
        of: find.byType(AmbientVoiceOverlay),
        matching: find.byType(AnimatedSlide),
      );
      expect(animatedSlideFinder, findsOneWidget);

      final animatedSlideWidget = tester.widget<AnimatedSlide>(animatedSlideFinder);
      // When dismissed (session idle), offset must be non-zero (slid off-screen)
      expect(animatedSlideWidget.offset, const Offset(0, -1.3));

      // Check IgnorePointer is active when dismissed so underlying widgets receive touches
      final ignorePointerFinder = find.descendant(
        of: find.byType(AmbientVoiceOverlay),
        matching: find.byType(IgnorePointer),
      );
      expect(ignorePointerFinder, findsOneWidget);
      final ignorePointer = tester.widget<IgnorePointer>(ignorePointerFinder);
      expect(ignorePointer.ignoring, isTrue,
          reason: 'Dismissed capsule overlay must never intercept user touches');
    });
  });

  group('Phase 3.2C — Viewport Matrix & Text Scaling Robustness', () {
    final viewports = <String, Size>{
      'Small Android (320x640)': const Size(320, 640),
      'Standard Android (360x800)': const Size(360, 800),
      'Modern Android (393x873)': const Size(393, 873),
      'Large Android (432x960)': const Size(432, 960),
      'Tablet (800x1280)': const Size(800, 1280),
    };

    final textScales = [1.0, 1.3, 1.5];

    for (final entry in viewports.entries) {
      for (final textScale in textScales) {
        testWidgets('Zero overflow at ${entry.key} with textScale $textScale',
            (tester) async {
          await tester.binding.setSurfaceSize(entry.value);

          BhojanRouter.router.go(AppRoutes.home);
          await tester.pumpWidget(buildTestableApp(size: entry.value, textScale: textScale));

          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          // Verify zero overflow error on Home screen
          expect(tester.takeException(), isNull,
              reason: 'Zero RenderFlex overflow allowed at ${entry.key} with textScale $textScale');

          // Navigate to Kitchens tab
          BhojanRouter.router.go(AppRoutes.kitchens);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull);

          // Navigate to Orders tab
          BhojanRouter.router.go(AppRoutes.orders);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('Phase 3.2D & 3.2E — Edge-to-Edge & Accessibility Semantics', () {
    testWidgets('HomeScreen applies light status bar icons over dark hero header',
        (tester) async {
      BhojanRouter.router.go(AppRoutes.home);
      await tester.pumpWidget(buildTestableApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final annotatedRegions = find.byWidgetPredicate(
        (w) => w is AnnotatedRegion<SystemUiOverlayStyle>,
      );
      expect(annotatedRegions, findsWidgets);

      bool foundLightStatusIcon = false;
      for (final element in annotatedRegions.evaluate()) {
        final widget = element.widget as AnnotatedRegion<SystemUiOverlayStyle>;
        if (widget.value.statusBarIconBrightness == Brightness.light) {
          foundLightStatusIcon = true;
          break;
        }
      }
      expect(foundLightStatusIcon, isTrue,
          reason: 'HomeScreen must have light status bar icons over dark green hero header');
    });
  });
}

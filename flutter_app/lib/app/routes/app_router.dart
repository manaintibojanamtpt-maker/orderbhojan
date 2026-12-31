import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../core/di/injection.dart';
import '../../core/theme/app_colors.dart';
import '../../features/assistant/services/voice_action_coordinator.dart';
import '../../features/auth/presentation/screens/welcome_screen.dart';
import '../../features/cart/presentation/bloc/cart_bloc.dart';
import '../../features/cart/presentation/bloc/cart_state.dart';
import '../../features/cart/presentation/screens/cart_screen.dart';
import '../../features/checkout/presentation/screens/checkout_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/kitchen/presentation/screens/food_details_screen.dart';
import '../../features/kitchen/presentation/screens/kitchen_discovery_screen.dart';
import '../../features/kitchen/presentation/screens/kitchen_menu_screen.dart';
import '../../features/orders/presentation/screens/order_tracking_screen.dart';
import '../../features/orders/presentation/screens/orders_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/search/presentation/bloc/search_bloc.dart';
import '../../features/splash/presentation/screens/splash_screen.dart';

class AppRoutes {
  static const String splash = '/splash';
  static const String home = '/';
  static const String kitchens = '/kitchens';
  static const String search = '/search';
  static const String cart = '/cart';
  static const String orders = '/orders';
  static const String profile = '/profile';
  static const String restaurantDetails = '/restaurant/:id';
  static const String foodDetails = '/dish/:id';
  static const String checkout = '/checkout';
  static const String liveTracking = '/tracking/:orderId';
  static const String onboarding = '/onboarding';
}

/// Convenience alias
class AppRouter extends AppRoutes {}

class BhojanRouter {
  static final GlobalKey<NavigatorState> rootNavigatorKey =
      GlobalKey<NavigatorState>(debugLabel: 'root');

  static final GoRouter router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.splash,
    routes: [
      // 1. Fullscreen Stack Routes (No persistent bottom nav)
      GoRoute(
        path: AppRoutes.splash,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.profile,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.checkout,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const CheckoutScreen(),
      ),
      GoRoute(
        path: AppRoutes.liveTracking,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final orderId = state.pathParameters['orderId'] ?? '';
          final openFeedback = state.uri.queryParameters['openFeedback'] == 'true';
          return OrderTrackingScreen(
            orderId: orderId,
            openFeedbackOnStart: openFeedback,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.restaurantDetails,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final kitchenId =
              state.pathParameters['id'] ?? 'ammachis-kerala-kitchen';
          return KitchenMenuScreen(kitchenId: kitchenId);
        },
      ),
      GoRoute(
        path: AppRoutes.foodDetails,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final dishId = state.pathParameters['id'] ?? 'dish-biryani-1';
          return FoodDetailsScreen(dishId: dishId);
        },
      ),

      // 2. Persistent Bottom Navigation Stateful Shell (4 Primary Destinations: Home, Kitchens, Cart, Orders)
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return Scaffold(
            body: navigationShell,
            floatingActionButton: navigationShell.currentIndex == 2
                ? null
                : const _FloatingVoiceButton(),
            floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
            bottomNavigationBar:
                _BhojanBottomBar(navigationShell: navigationShell),
          );
        },
        branches: [
          // Branch 0: Home
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          // Branch 1: Kitchens (with /search compatibility alias)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.kitchens,
                builder: (context, state) => BlocProvider<SearchBloc>(
                  create: (_) => sl<SearchBloc>(),
                  child: KitchenDiscoveryScreen(
                    initialQuery: state.uri.queryParameters['q'] ??
                        (state.extra is String ? state.extra as String : null),
                  ),
                ),
              ),
              GoRoute(
                path: AppRoutes.search,
                builder: (context, state) => BlocProvider<SearchBloc>(
                  create: (_) => sl<SearchBloc>(),
                  child: KitchenDiscoveryScreen(
                    initialQuery: state.uri.queryParameters['q'] ??
                        (state.extra is String ? state.extra as String : null),
                  ),
                ),
              ),
            ],
          ),
          // Branch 2: Cart
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.cart,
                builder: (context, state) => const CartScreen(),
              ),
            ],
          ),
          // Branch 3: Orders
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.orders,
                builder: (context, state) => const OrdersScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

/// Floating ambient voice assistant entry button
/// Avoids permanent bottom-navigation slot while keeping Aparna 1-tap accessible.
class _FloatingVoiceButton extends StatelessWidget {
  const _FloatingVoiceButton();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<VoiceActionState>(
      stream: VoiceActionCoordinator.instance.stateStream,
      initialData: VoiceActionCoordinator.instance.currentState,
      builder: (context, snapshot) {
        final state = snapshot.data ?? VoiceActionCoordinator.instance.currentState;
        // Auto-hide when voice capsule is actively listening, speaking or processing to prevent duplicate UI
        final isSessionActive = state.state == VoiceCapsuleState.listening ||
            state.state == VoiceCapsuleState.speaking ||
            state.state == VoiceCapsuleState.processing;

        if (isSessionActive) {
          return const SizedBox.shrink();
        }

        return Semantics(
          label: 'Voice Assistant Aparna. Tap to speak.',
          button: true,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              elevation: 4,
              shadowColor: BhojanColors.primary.withValues(alpha: 0.35),
              child: InkWell(
                onTap: () {
                  VoiceActionCoordinator.instance.startVoiceSession();
                },
                customBorder: const CircleBorder(),
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [BhojanColors.primary, BhojanColors.primaryDark],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border: Border.all(
                      color: BhojanColors.goldAccent.withValues(alpha: 0.85),
                      width: 1.5,
                    ),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.mic_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BhojanBottomBar extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  const _BhojanBottomBar({required this.navigationShell});

  @override
  Widget build(BuildContext context) {
    final currentIndex = navigationShell.currentIndex;

    return Container(
      decoration: const BoxDecoration(
        color: BhojanColors.surface,
        border: Border(
          top: BorderSide(color: BhojanColors.outline, width: 0.6),
        ),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60.0),
          child: Row(
            children: [
              Expanded(
                child: _buildNavItem(
                  index: 0,
                  label: 'Home',
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home_rounded,
                  currentIndex: currentIndex,
                ),
              ),
              Expanded(
                child: _buildNavItem(
                  index: 1,
                  label: 'Kitchens',
                  icon: Icons.storefront_outlined,
                  selectedIcon: Icons.storefront_rounded,
                  currentIndex: currentIndex,
                ),
              ),
              Expanded(
                child: _buildCartNavItem(currentIndex),
              ),
              Expanded(
                child: _buildNavItem(
                  index: 3,
                  label: 'Orders',
                  icon: Icons.receipt_long_outlined,
                  selectedIcon: Icons.receipt_long_rounded,
                  currentIndex: currentIndex,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required String label,
    required IconData icon,
    required IconData selectedIcon,
    required int currentIndex,
  }) {
    final isSelected = index == currentIndex;

    return Semantics(
      label: '$label tab, ${index + 1} of 4',
      selected: isSelected,
      button: true,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          navigationShell.goBranch(
            index,
            initialLocation: index == currentIndex,
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          decoration: BoxDecoration(
            color: isSelected ? BhojanColors.lightGreenWash : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isSelected ? selectedIcon : icon,
                size: 22,
                color: isSelected ? BhojanColors.oliveGreen : BhojanColors.onSurfaceVariant,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? BhojanColors.oliveGreen : BhojanColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCartNavItem(int currentIndex) {
    final isSelected = currentIndex == 2;

    return Semantics(
      label: 'Cart tab, 3 of 4',
      selected: isSelected,
      button: true,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          navigationShell.goBranch(
            2,
            initialLocation: currentIndex == 2,
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          decoration: BoxDecoration(
            color: isSelected ? BhojanColors.lightGreenWash : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              BlocBuilder<CartBloc, CartState>(
                builder: (context, state) {
                  return Badge(
                    isLabelVisible: state.itemCount > 0,
                    label: Text('${state.itemCount}'),
                    backgroundColor: BhojanColors.oliveGreen,
                    textColor: Colors.white,
                    child: Icon(
                      isSelected ? Icons.shopping_bag_rounded : Icons.shopping_bag_outlined,
                      size: 22,
                      color: isSelected ? BhojanColors.oliveGreen : BhojanColors.onSurfaceVariant,
                    ),
                  );
                },
              ),
              const SizedBox(height: 2),
              Text(
                'Cart',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? BhojanColors.oliveGreen : BhojanColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

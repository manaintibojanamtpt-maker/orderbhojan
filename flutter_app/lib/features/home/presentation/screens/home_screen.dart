import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import '../../../../app/routes/app_router.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/preferences_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/widgets/bhojan_food_loader.dart';
import '../../../../core/widgets/veg_badge.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../../kitchen/data/models/dish_item.dart';
import '../../../kitchen/data/repositories/kitchen_repository.dart';
import '../../../kitchen/domain/entities/kitchen.dart';
import '../../../cart/domain/entities/cart_item.dart';
import '../../../cart/presentation/bloc/cart_bloc.dart';
import '../../../cart/presentation/bloc/cart_event.dart';
import '../../../assistant/presentation/widgets/voice_assistant_sheet.dart';
import '../../../assistant/services/voice_action_coordinator.dart';
import '../../data/services/home_hero_service.dart';
import '../../domain/provider_filter.dart';
import '../widgets/dynamic_home_hero_banner.dart';
import '../widgets/home_provider_filter_chips.dart';
import '../widgets/location_selector_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final KitchenRepository _kitchenRepository = sl<KitchenRepository>();
  final HomeHeroService _homeHeroService =
      HomeHeroService(dio: sl.isRegistered<Dio>() ? sl<Dio>() : null);
  HomeHeroConfig _heroConfig = HomeHeroConfig.defaultFallback;
  List<Kitchen> _kitchens = [];
  bool _isLoading = true;
  String? _kitchenError;
  bool _isStaleKitchens = false;
  int _loadGeneration = 0;
  bool _userSelectedLocation = false;
  String _selectedCategory = 'Biryani';
  bool _isPureVegSelected = false;
  String? _activeQuickFilter;
  String _currentAddress = '';
  List<DishItem> _fastDeliveryDishes = [];
  HomeProviderFilter _providerFilter = HomeProviderFilter.all;

  final List<Map<String, String>> _categories = [
    {
      'name': 'Biryani',
      'image':
          'https://images.unsplash.com/photo-1563379091339-03b21ab4a4f8?w=300&auto=format&fit=crop&q=80',
    },
    {
      'name': 'South Indian',
      'image':
          'https://images.unsplash.com/photo-1610057099443-fde8c4d50f91?w=300&auto=format&fit=crop&q=80',
    },
    {
      'name': 'Royal Thali',
      'image':
          'https://images.unsplash.com/photo-1546833999-b9f581a1996d?w=300&auto=format&fit=crop&q=80',
    },
    {
      'name': 'Curries',
      'image':
          'https://images.unsplash.com/photo-1589301760014-d929f3979dbc?w=300&auto=format&fit=crop&q=80',
    },
    {
      'name': 'Snacks & Chai',
      'image':
          'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?w=300&auto=format&fit=crop&q=80',
    },
    {
      'name': 'Ghar Ka Khana',
      'image':
          'https://images.unsplash.com/photo-1505253758473-96b3015f240a?w=300&auto=format&fit=crop&q=80',
    },
  ];

  @override
  void initState() {
    super.initState();
    final saved = sl<PreferencesService>().getActiveAddress();
    _currentAddress = saved.isNotEmpty ? saved : 'Set Delivery Location';
    _isPureVegSelected = sl<PreferencesService>().isPureVeg();
    _loadKitchens();
    _initAddressAndSync();
  }

  Future<void> _initAddressAndSync() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null && sl.isRegistered<FirebaseFirestore>()) {
        try {
          await sl<PreferencesService>().syncAddressesFromFirestore(
            uid: user.uid,
            firestore: sl<FirebaseFirestore>(),
          );
          if (mounted && !_userSelectedLocation) {
            final updated = sl<PreferencesService>().getActiveAddress();
            if (updated.isNotEmpty && updated != _currentAddress) {
              setState(() => _currentAddress = updated);
              _loadKitchens(forceRefresh: true);
            }
          }
        } catch (e) {
          debugPrint('[HomeScreen] Auto-sync address error: $e');
        }
      }
    } catch (e) {
      debugPrint('[HomeScreen] FirebaseAuth unavailable: $e');
    }
  }

  Future<void> _loadKitchens({bool forceRefresh = false}) async {
    final int gen = ++_loadGeneration;
    setState(() {
      _isLoading = true;
      _kitchenError = null;
    });

    // Fetch live platform hero config in background
    _homeHeroService.fetchHeroConfig().then((cfg) {
      if (mounted) setState(() => _heroConfig = cfg);
    }).catchError((_) {});

    final coords = sl<PreferencesService>().getActiveCoordinates();
    final result = await _kitchenRepository.getKitchens(
      vegOnly: _isPureVegSelected ? true : null,
      userLat: coords?['lat'],
      userLng: coords?['lng'],
      forceRefresh: forceRefresh,
    );
    if (!mounted || gen != _loadGeneration) return;
    if (result.hasFailure) {
      debugPrint('[HomeScreen] Kitchen load failure: ${result.failure!.message}');
    }
    setState(() {
      _kitchens = result.kitchens;
      _isStaleKitchens = result.isStale;
      _kitchenError = result.hasFailure && result.kitchens.isEmpty
          ? 'Could not load nearby kitchens right now.'
          : null;
      _isLoading = false;
    });

    final eligibleKitchens = _filteredKitchens;
    if (eligibleKitchens.isNotEmpty) {
      try {
        final topKitchen = eligibleKitchens.first;
        final dishesResult =
            await _kitchenRepository.getDishesForKitchen(topKitchen.id);
        if (!mounted || gen != _loadGeneration) return;
        final filteredDishes = _isPureVegSelected
            ? dishesResult.dishes.where((d) => d.isStrictlyVeg).take(4).toList()
            : dishesResult.dishes.take(4).toList();
        setState(() {
          _fastDeliveryDishes = filteredDishes;
        });
      } catch (e) {
        debugPrint('[HomeScreen] Fast delivery dishes load error: $e');
      }
    } else if (mounted && gen == _loadGeneration) {
      setState(() => _fastDeliveryDishes = []);
    }
  }

  void _togglePureVegMode(bool val) {
    setState(() => _isPureVegSelected = val);
    sl<PreferencesService>().setPureVeg(val);
    if (val) {
      context.read<CartBloc>().add(const EnforcePureVegCartRequested());
    }
    _loadKitchens(forceRefresh: true);
  }

  List<Kitchen> get _filteredKitchens {
    return _kitchens.where((k) {
      if (_isPureVegSelected && !k.isStrictlyPureVeg) return false;
      if (_activeQuickFilter == 'Rating 4.0+' && k.rating < 4.0) return false;
      if (_activeQuickFilter == 'Home Kitchens' && !k.isHomeKitchen)
        return false;
      if (_activeQuickFilter == 'Under 30 Mins' && k.distanceKm > 1.5)
        return false;
      if (_activeQuickFilter == 'Great Offers' && k.offer == null) return false;
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BhojanColors.scaffoldBackground,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light, // White status icons over dark green hero
          statusBarBrightness: Brightness.dark,      // iOS dark (white text)
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: Stack(
          children: [
          RefreshIndicator(
            onRefresh: _loadKitchens,
            color: BhojanColors.oliveGreen,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Signature Curved Green Gradient Hero Header (Reference Food Delivery UI)
                  Container(
                    decoration: const BoxDecoration(
                      gradient: BhojanColors.heroGradient,
                      borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x1F1B3B22),
                          blurRadius: 18,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Top Bar: Profile Avatar, Deliver To Dropdown, Orders Shortcut
                            Row(
                              children: [
                                // User Avatar with White Ring
                                BlocBuilder<AuthBloc, AuthState>(
                                  builder: (context, state) {
                                    final initial = (state is Authenticated && !state.user.isAnonymous)
                                        ? (state.user.displayName?.substring(0, 1).toUpperCase() ?? 'U')
                                        : 'G';
                                    return InkWell(
                                      onTap: () => context.push(AppRoutes.profile),
                                      borderRadius: BorderRadius.circular(20),
                                      child: Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(color: Colors.white, width: 2),
                                          color: BhojanColors.primaryDark,
                                        ),
                                        child: Center(
                                          child: Text(
                                            initial,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(width: 12),

                                // Deliver To Location Pill
                                Expanded(
                                  child: InkWell(
                                    onTap: () {
                                      LocationSelectorSheet.show(
                                        context,
                                        currentAddress: _currentAddress,
                                        onAddressSelected: (selected) {
                                          if (!mounted) return;
                                          _userSelectedLocation = true;
                                          setState(() => _currentAddress = selected);
                                          _loadKitchens(forceRefresh: true);
                                        },
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(16),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Row(
                                          children: [
                                            Icon(Icons.near_me, size: 12, color: Color(0xFFC5E89B)),
                                            SizedBox(width: 4),
                                            Text(
                                              'Deliver to',
                                              style: TextStyle(
                                                color: Color(0xFFE5F2DA),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                _currentAddress,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const Icon(Icons.keyboard_arrow_down, size: 18, color: Colors.white),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                                // Orders / Notification Shortcut
                                InkWell(
                                  onTap: () => context.push(AppRoutes.orders),
                                  borderRadius: BorderRadius.circular(20),
                                  child: Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.18),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white.withOpacity(0.25), width: 0.8),
                                    ),
                                    child: const Icon(Icons.receipt_long, size: 20, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 16),

                            // Search & Voice Pill Row inside curved green header
                            Row(
                              children: [
                                // Search Input Bar
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => context.go(AppRoutes.search),
                                    child: Container(
                                      height: 48,
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(24),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Color(0x14000000),
                                            blurRadius: 10,
                                            offset: Offset(0, 3),
                                          ),
                                        ],
                                      ),
                                      child: const Row(
                                        children: [
                                          Icon(Icons.search, size: 22, color: BhojanColors.oliveGreen),
                                          SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Search "comfort food", biryani...',
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                color: BhojanColors.textMuted,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // Circular Voice Assistant Button
                                GestureDetector(
                                  onTap: () =>
                                      VoiceActionCoordinator.instance.startVoiceSession(),
                                  child: Container(
                                    height: 48,
                                    width: 48,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Color(0x14000000),
                                          blurRadius: 10,
                                          offset: Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: const Center(
                                      child: Icon(
                                        Icons.mic,
                                        size: 22,
                                        color: BhojanColors.oliveGreen,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // VEG Switch Toggle
                                Container(
                                  height: 48,
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(24),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x14000000),
                                        blurRadius: 10,
                                        offset: Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'VEG',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: _isPureVegSelected
                                              ? BhojanColors.vegGreen
                                              : BhojanColors.onSurfaceVariant,
                                        ),
                                      ),
                                      Transform.scale(
                                        scale: 0.75,
                                        child: Switch(
                                          value: _isPureVegSelected,
                                          activeColor: BhojanColors.vegGreen,
                                          onChanged: _togglePureVegMode,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

              // Dynamic Super Admin Platform Home Hero Carousel
              DynamicHomeHeroBanner(config: _heroConfig),

              // Provider Filter Chips: All Food | Home Kitchens
              HomeProviderFilterChips(
                activeFilter: _providerFilter,
                onFilterChanged: (filter) {
                  setState(() => _providerFilter = filter);
                },
              ),

              if (_providerFilter == HomeProviderFilter.all ||
                  _providerFilter == HomeProviderFilter.kitchens) ...[
                // Categories Horizontal Rail (Squircle Tiles Reference Design)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    BhojanDimens.space16, 14, BhojanDimens.space16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Explore Categories',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: BhojanColors.onSurface,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Swipe →',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: BhojanColors.oliveGreen,
                      ),
                    ),
                  ],
                ),
              ),
              Builder(
                builder: (context) {
                  final scale = MediaQuery.textScalerOf(context).scale(1.0);
                  final railHeight = (96.0 * (scale > 1.0 ? 1.0 + (scale - 1.0) * 0.5 : 1.0)).clamp(96.0, 128.0);
                  return SizedBox(
                    height: railHeight,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                          horizontal: BhojanDimens.space16),
                      itemCount: _categories.length,
                      itemBuilder: (context, index) {
                        final cat = _categories[index];
                        final isSelected = cat['name'] == _selectedCategory;
                        return Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: InkWell(
                            onTap: () {
                              setState(() => _selectedCategory = cat['name']!);
                            },
                            borderRadius: BorderRadius.circular(18),
                            child: Container(
                              width: 80,
                              constraints: const BoxConstraints(minHeight: 88),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? BhojanColors.oliveGreen
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: isSelected
                                      ? Colors.transparent
                                      : BhojanColors.outline,
                                  width: 0.8,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: isSelected
                                        ? BhojanColors.oliveGreen.withOpacity(0.3)
                                        : Colors.black.withOpacity(0.04),
                                    blurRadius: isSelected ? 8 : 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.network(
                                      cat['image']!,
                                      width: 44,
                                      height: 44,
                                      cacheWidth: 100,
                                      cacheHeight: 100,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Icon(
                                        Icons.fastfood,
                                        size: 28,
                                        color: isSelected ? Colors.white : BhojanColors.oliveGreen,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    cat['name']!,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: isSelected
                                          ? Colors.white
                                          : BhojanColors.onSurface,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),

              const SizedBox(height: 8),

              // Quick Filter Bar
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: BhojanDimens.space16, vertical: 4),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      // Pure Veg Switch Chip
                      FilterChip(
                        avatar: const BhojanVegBadge(isVeg: true, size: 14),
                        label: const Text('Pure Veg'),
                        selected: _isPureVegSelected,
                        onSelected: _togglePureVegMode,
                        selectedColor: BhojanColors.lightGreenWash,
                        backgroundColor: BhojanColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: _isPureVegSelected ? BhojanColors.oliveGreen : BhojanColors.outline,
                            width: 0.8,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildQuickFilterChip('Rating 4.0+', Icons.star),
                      const SizedBox(width: 8),
                      _buildQuickFilterChip('Home Kitchens', Icons.cottage),
                      const SizedBox(width: 8),
                      _buildQuickFilterChip('Under 30 Mins', Icons.schedule),
                      const SizedBox(width: 8),
                      _buildQuickFilterChip('Great Offers', Icons.local_offer),
                    ],
                  ),
                ),
              ),

              // Fast Delivery Section (2-Column Product Cards Reference Design)
              if (_fastDeliveryDishes.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      BhojanDimens.space16, 16, BhojanDimens.space16, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: const [
                            Icon(Icons.bolt, size: 20, color: BhojanColors.oliveGreen),
                            SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Fast delivery • 20 min or less',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: BhojanColors.onSurface,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => context.go(AppRoutes.search),
                        child: Text(
                          'See All',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: BhojanColors.oliveGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: BhojanDimens.space16),
                  child: Builder(
                    builder: (context) {
                      final scale = MediaQuery.textScalerOf(context).scale(1.0);
                      final ratio = scale > 1.3 ? 0.56 : (scale > 1.1 ? 0.66 : 0.80);
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: ratio,
                        ),
                        itemCount: _fastDeliveryDishes.length,
                        itemBuilder: (context, index) {
                          return _buildCompactDishCard(_fastDeliveryDishes[index]);
                        },
                      );
                    },
                  ),
                ),
              ],

              // Featured Home Kitchens Section
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    BhojanDimens.space16, 16, BhojanDimens.space16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(Icons.soup_kitchen,
                              size: 20, color: BhojanColors.primary),
                          const SizedBox(width: 6),
                          const Flexible(
                            child: Text(
                              'Featured Home Kitchens',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: BhojanColors.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => context.go(AppRoutes.search),
                      child: const Row(
                        children: [
                          Text(
                            'See All',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: BhojanColors.primary,
                            ),
                          ),
                          Icon(Icons.chevron_right,
                              size: 16, color: BhojanColors.primary),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Kitchen Cards List
              if (_isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: BhojanFoodLoader(
                      size: 48,
                      message: 'Simmering authentic home flavours...',
                    ),
                  ),
                )
              else if (_kitchenError != null && _filteredKitchens.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        const Icon(Icons.cloud_off,
                            size: 40, color: BhojanColors.onSurfaceVariant),
                        const SizedBox(height: 8),
                        Text(
                          _kitchenError!,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton.icon(
                          onPressed: () => _loadKitchens(forceRefresh: true),
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              else if (_filteredKitchens.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        const Icon(Icons.search_off,
                            size: 40, color: BhojanColors.onSurfaceVariant),
                        const SizedBox(height: 8),
                        const Text(
                          'No kitchens match this filter',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _activeQuickFilter = null;
                            });
                            _togglePureVegMode(false);
                          },
                          child: const Text('Clear Filters'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 600) {
                      final cols = constraints.maxWidth >= 900 ? 3 : 2;
                      final scale = MediaQuery.textScalerOf(context).scale(1.0);
                      final ratio = scale > 1.3 ? 0.72 : (scale > 1.1 ? 0.78 : 0.85);
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                            horizontal: BhojanDimens.space16),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                          childAspectRatio: ratio,
                        ),
                        itemCount: _filteredKitchens.length,
                        itemBuilder: (context, index) {
                          final kitchen = _filteredKitchens[index];
                          return _buildKitchenCard(kitchen);
                        },
                      );
                    }
                    return ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                          horizontal: BhojanDimens.space16),
                      itemCount: _filteredKitchens.length,
                      itemBuilder: (context, index) {
                        final kitchen = _filteredKitchens[index];
                        return _buildKitchenCard(kitchen);
                      },
                    );
                  },
                ),
              ],

              const SizedBox(height: 100),
            ],
          ),
        ),
      ),
    ],
  ),
),
);
}

  Widget _buildCompactDishCard(DishItem dish) {
    return Container(
      decoration: BoxDecoration(
        color: BhojanColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: BhojanColors.outline, width: 0.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: InkWell(
        onTap: () => context.push('/dish/${dish.id}'),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
              // Product Image Centered
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: _buildDishImageWidget(dish.imageUrl, dish.name),
                ),
              ),
              const SizedBox(height: 8),

              // Calories & Time Badges
              Wrap(
                spacing: 4,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF0E6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.local_fire_department, size: 11, color: Color(0xFFE65100)),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            '${140 + (dish.price % 80)} Cal',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFE65100),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.schedule, size: 11, color: BhojanColors.oliveGreen),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          '${dish.prepTimeMinutes > 0 ? dish.prepTimeMinutes : 20}m',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: BhojanColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 6),

              // Title
              Text(
                dish.name,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: BhojanColors.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),

              const SizedBox(height: 8),

              // Price & Add Button Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '₹${dish.price}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: BhojanColors.onSurface,
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      if (dish.portionOptions.isNotEmpty) {
                        context.push('/dish/${dish.id}');
                      } else {
                        final kitchen = _kitchens.firstWhere(
                          (k) => k.id == dish.kitchenId,
                          orElse: () => _kitchens.first,
                        );
                        context.read<CartBloc>().add(
                              AddToCartRequested(
                                CartItem(
                                  id: '${dish.id}_${DateTime.now().millisecondsSinceEpoch}',
                                  dishId: dish.id,
                                  name: dish.name,
                                  unitPrice: dish.price,
                                  isVeg: dish.isVeg,
                                  kitchenId: dish.kitchenId,
                                  kitchenName: kitchen.name,
                                ),
                              ),
                            );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('${dish.name} added to cart!'),
                            backgroundColor: BhojanColors.primaryDark,
                            duration: const Duration(seconds: 1),
                          ),
                        );
                      }
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        gradient: BhojanColors.buttonGradient,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Center(
                        child: Icon(Icons.add, size: 18, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  }

  Widget _buildDishImageWidget(String imageUrl, String dishName) {
    if (imageUrl.startsWith('data:image')) {
      try {
        final commaIdx = imageUrl.indexOf(',');
        if (commaIdx != -1) {
          final base64Str =
              imageUrl.substring(commaIdx + 1).replaceAll(RegExp(r'\s+'), '');
          final bytes = base64Decode(base64.normalize(base64Str));
          if (bytes.isNotEmpty) {
            return Image.memory(
              bytes,
              height: 84,
              width: 84,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => _buildFallbackDishImage(dishName),
            );
          }
        }
      } catch (e) {
        debugPrint('[HomeScreen] base64 decode note: $e');
      }
    } else if (imageUrl.startsWith('http')) {
      return Image.network(
        imageUrl,
        height: 84,
        width: 84,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildFallbackDishImage(dishName),
      );
    }
    return _buildFallbackDishImage(dishName);
  }

  Widget _buildFallbackDishImage(String dishName) {
    final lower = dishName.toLowerCase();
    String fallbackUrl =
        'https://images.unsplash.com/photo-1546833999-b9f581a1996d?w=400&q=80';
    if (lower.contains('idli') ||
        lower.contains('ఇడ్లీ') ||
        lower.contains('इडली')) {
      fallbackUrl =
          'https://images.unsplash.com/photo-1589301760014-d929f3979dbc?w=400&q=80';
    } else if (lower.contains('dosa') ||
        lower.contains('దోసె') ||
        lower.contains('डोसा')) {
      fallbackUrl =
          'https://images.unsplash.com/photo-1668236543090-82eba5ee5976?w=400&q=80';
    } else if (lower.contains('wada') ||
        lower.contains('vada') ||
        lower.contains('వడ')) {
      fallbackUrl =
          'https://images.unsplash.com/photo-1626777552726-4a6b54c97e46?w=400&q=80';
    } else if (lower.contains('biryani') ||
        lower.contains('బిర్యానీ') ||
        lower.contains('बिरयानी')) {
      fallbackUrl =
          'https://images.unsplash.com/photo-1563379091339-03b21ab4a4f8?w=400&q=80';
    } else if (lower.contains('thali') ||
        lower.contains('భోజనం') ||
        lower.contains('थाली') ||
        lower.contains('meal')) {
      fallbackUrl =
          'https://images.unsplash.com/photo-1610057099443-fde8c4d50f91?w=400&q=80';
    } else if (lower.contains('rice') ||
        lower.contains('అన్నం') ||
        lower.contains('चावल')) {
      fallbackUrl =
          'https://images.unsplash.com/photo-1603133872878-684f208fb84b?w=400&q=80';
    } else if (lower.contains('curry') ||
        lower.contains('కూర') ||
        lower.contains('सब्जी')) {
      fallbackUrl =
          'https://images.unsplash.com/photo-1589301760014-d929f3979dbc?w=400&q=80';
    }

    return Image.network(
      fallbackUrl,
      height: 84,
      width: 84,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        height: 84,
        width: 84,
        color: BhojanColors.surfaceContainerLow,
        child: const Icon(Icons.restaurant,
            color: BhojanColors.oliveGreen, size: 28),
      ),
    );
  }

  Widget _buildQuickFilterChip(String label, IconData icon) {
    final isSelected = _activeQuickFilter == label;
    return FilterChip(
      avatar: Icon(icon,
          size: 14,
          color: isSelected ? BhojanColors.primaryDark : BhojanColors.primary),
      label: Text(label),
      selected: isSelected,
      onSelected: (val) {
        setState(() {
          _activeQuickFilter = val ? label : null;
        });
      },
      selectedColor: BhojanColors.primaryContainer,
      backgroundColor: BhojanColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isSelected ? BhojanColors.primary : BhojanColors.outline,
          width: 0.8,
        ),
      ),
    );
  }

  Widget _buildKitchenCard(Kitchen kitchen) {
    final isFavorite = sl<PreferencesService>().isKitchenFavorite(kitchen.id);
    return Container(
      margin: const EdgeInsets.only(bottom: BhojanDimens.space16),
      decoration: BoxDecoration(
        color: BhojanColors.surface,
        borderRadius: BhojanDimens.roundedCard,
        border: Border.all(color: BhojanColors.outline, width: 0.8),
        boxShadow: BhojanDimens.cardShadow,
      ),
      child: InkWell(
        onTap: () {
          context.push('/restaurant/${kitchen.id}');
        },
        borderRadius: BhojanDimens.roundedCard,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Image Stack
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(BhojanDimens.radiusLarge),
                  ),
                  child: Image.network(
                    kitchen.imageUrl,
                    height: 160,
                    width: double.infinity,
                    cacheWidth: 600,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Container(
                        height: 160,
                        color: BhojanColors.surfaceContainerLow,
                        child: const Center(
                          child: Icon(
                            Icons.restaurant_menu,
                            size: 36,
                            color: BhojanColors.outlineVariant,
                          ),
                        ),
                      );
                    },
                    errorBuilder: (_, __, ___) => Container(
                      height: 160,
                      color: BhojanColors.surfaceContainerHigh,
                      child: const Center(
                        child: Icon(
                          Icons.cottage_outlined,
                          size: 40,
                          color: BhojanColors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
                // Free Delivery Tag Pill (Reference Design)
                Positioned(
                  top: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.95),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.08),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.delivery_dining, size: 14, color: BhojanColors.oliveGreen),
                        SizedBox(width: 4),
                        Text(
                          'Free delivery',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: BhojanColors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Favorite Button
                Positioned(
                  top: 10,
                  right: 10,
                  child: InkWell(
                    onTap: () async {
                      final isFav = await sl<PreferencesService>()
                          .toggleFavoriteKitchen(kitchen.id);
                      if (mounted) {
                        setState(() {});
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(isFav
                                ? 'Added ${kitchen.name} to favorites!'
                                : 'Removed from favorites'),
                            duration: const Duration(seconds: 1),
                            backgroundColor: BhojanColors.primary,
                          ),
                        );
                      }
                    },
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.9),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isFavorite ? Icons.favorite : Icons.favorite_border,
                        size: 20,
                        color: isFavorite
                            ? BhojanColors.terracotta
                            : BhojanColors.onSurface,
                      ),
                    ),
                  ),
                ),
                // Badges overlay
                Positioned(
                  bottom: 10,
                  left: 10,
                  child: Row(
                    children: [
                      if (kitchen.chefName != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.75),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            kitchen.chefName!,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      if (kitchen.badgeText != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: BhojanColors.vegGreen.withOpacity(0.9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            kitchen.badgeText!,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),

            // Card Body Info
            Padding(
              padding: const EdgeInsets.all(BhojanDimens.space12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          kitchen.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: BhojanColors.onSurface,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!kitchen.isOpen)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.red.shade700,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Closed',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: BhojanColors.vegGreen,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star,
                                  size: 12, color: Colors.white),
                              const SizedBox(width: 2),
                              Text(
                                kitchen.rating.toString(),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    kitchen.cuisines.join(' • '),
                    style: const TextStyle(
                      fontSize: 13,
                      color: BhojanColors.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (!kitchen.isOpen) ...[
                        const Icon(Icons.schedule,
                            size: 15, color: Colors.red),
                        const Text(
                          'Currently closed • Opens at 9:00 AM',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.red,
                          ),
                        ),
                      ] else ...[
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.schedule,
                                size: 15, color: BhojanColors.primary),
                            const SizedBox(width: 4),
                            Text(
                              kitchen.etaText,
                              style: const TextStyle(
                                fontSize: 12,
                                color: BhojanColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const Text('•',
                            style:
                                TextStyle(color: BhojanColors.onSurfaceVariant)),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.near_me,
                                size: 15, color: BhojanColors.textMuted),
                            const SizedBox(width: 4),
                            Text(
                              '${kitchen.distanceKm} km',
                              style: const TextStyle(
                                fontSize: 12,
                                color: BhojanColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const Text('•',
                          style:
                              TextStyle(color: BhojanColors.onSurfaceVariant)),
                      BhojanVegBadge(isVeg: kitchen.isStrictlyPureVeg, size: 14),
                    ],
                  ),
                  if (kitchen.offer != null) ...[
                    const Divider(height: 16, color: BhojanColors.outline),
                    Text(
                      kitchen.offer!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: BhojanColors.vegGreen,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showVoiceAssistantSheet(BuildContext context) {
    VoiceAssistantSheet.show(context);
  }
}

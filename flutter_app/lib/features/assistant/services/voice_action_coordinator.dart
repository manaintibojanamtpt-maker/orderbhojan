import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../../app/routes/app_router.dart';
import '../../../../core/config/environment_config.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/preferences_service.dart';
import '../../cart/domain/entities/cart_item.dart';
import '../../cart/presentation/bloc/cart_bloc.dart';
import '../../cart/presentation/bloc/cart_event.dart';
import '../../kitchen/data/models/dish_item.dart';
import '../../kitchen/data/repositories/kitchen_repository.dart';
import '../../kitchen/domain/entities/kitchen.dart';
import 'livekit_voice_service.dart';
import 'voice_assistant_service.dart';
import 'voice_stream_service.dart';

enum VoiceCapsuleState {
  idle,
  connecting,
  listening,
  processing,
  speaking,
  muted,
  error,
}

class VoiceActionState {
  final bool isVisible;
  final VoiceCapsuleState state;
  final String spokenText;
  final String assistantReply;
  final String livePartialTranscript;
  final String? activeKitchenId;
  final String? activeKitchenName;
  final String? activeFilter;
  final String? errorMessage;

  const VoiceActionState({
    required this.isVisible,
    required this.state,
    this.spokenText = '',
    this.assistantReply = '',
    this.livePartialTranscript = '',
    this.activeKitchenId,
    this.activeKitchenName,
    this.activeFilter,
    this.errorMessage,
  });

  VoiceActionState copyWith({
    bool? isVisible,
    VoiceCapsuleState? state,
    String? spokenText,
    String? assistantReply,
    String? livePartialTranscript,
    String? activeKitchenId,
    String? activeKitchenName,
    String? activeFilter,
    String? errorMessage,
  }) {
    return VoiceActionState(
      isVisible: isVisible ?? this.isVisible,
      state: state ?? this.state,
      spokenText: spokenText ?? this.spokenText,
      assistantReply: assistantReply ?? this.assistantReply,
      livePartialTranscript:
          livePartialTranscript ?? this.livePartialTranscript,
      activeKitchenId: activeKitchenId ?? this.activeKitchenId,
      activeKitchenName: activeKitchenName ?? this.activeKitchenName,
      activeFilter: activeFilter ?? this.activeFilter,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

/// Coordinates live Sarvam Saaras V4 speech recognition with app UI mutations
/// (kitchen navigation, dish discovery, Veg/Non-veg filtering) and Aparna TTS voice responses.
class VoiceActionCoordinator {
  static VoiceActionCoordinator instance =
      VoiceActionCoordinator._internal();

  static void resetForTesting(VoiceActionCoordinator coordinator) {
    instance = coordinator;
  }

  @visibleForTesting
  void updateStateForTesting(VoiceActionState newState) => _updateState(newState);

  factory VoiceActionCoordinator.forTesting({
    VoiceStreamService? streamService,
    VoiceAssistantService? assistantService,
    KitchenRepository? kitchenRepository,
    LiveKitVoiceService? liveKitService,
    String Function()? currentPathProvider,
    String Function()? preferredLanguageProvider,
  }) {
    return VoiceActionCoordinator._internal(
      streamService: streamService,
      assistantService: assistantService,
      kitchenRepository: kitchenRepository,
      liveKitService: liveKitService,
      currentPathProvider: currentPathProvider,
      preferredLanguageProvider: preferredLanguageProvider,
    );
  }

  VoiceActionCoordinator._internal({
    VoiceStreamService? streamService,
    VoiceAssistantService? assistantService,
    KitchenRepository? kitchenRepository,
    LiveKitVoiceService? liveKitService,
    String Function()? currentPathProvider,
    String Function()? preferredLanguageProvider,
  })  : _streamService = streamService ?? VoiceStreamService(),
        _assistantService = assistantService ?? VoiceAssistantService(),
        _liveKitService = liveKitService ?? LiveKitVoiceService(),
        _currentPathProvider = currentPathProvider,
        _preferredLanguageProvider = preferredLanguageProvider,
        _kitchenRepository = kitchenRepository ??
            (sl.isRegistered<KitchenRepository>()
                ? sl<KitchenRepository>()
                : KitchenRepository()) {
    _initStreamListeners();
  }

  factory VoiceActionCoordinator() => instance;

  final VoiceStreamService _streamService;
  final VoiceAssistantService _assistantService;
  final LiveKitVoiceService _liveKitService;
  final KitchenRepository _kitchenRepository;
  final String Function()? _currentPathProvider;
  final String Function()? _preferredLanguageProvider;

  final _stateController =
      StreamController<VoiceActionState>.broadcast();
  Stream<VoiceActionState> get stateStream => _stateController.stream;

  VoiceActionState _currentState = const VoiceActionState(
    isVisible: false,
    state: VoiceCapsuleState.idle,
  );
  VoiceActionState get currentState => _currentState;

  StreamSubscription? _partialSub;
  StreamSubscription? _finalSub;
  StreamSubscription? _streamStateSub;
  StreamSubscription? _errorSub;
  StreamSubscription? _playbackSub;
  StreamSubscription? _lkStateSub;
  StreamSubscription? _lkTranscriptSub;
  StreamSubscription? _lkAgentReplySub;
  StreamSubscription? _lkUiActionSub;
  StreamSubscription? _lkErrorSub;

  void _updateState(VoiceActionState newState) {
    _currentState = newState;
    if (!_stateController.isClosed) {
      _stateController.add(newState);
    }
  }

  bool _isTurnStarting = false;

  void _initStreamListeners() {
    _playbackSub = _assistantService.isPlayingStream.listen((isPlaying) async {
      if (_currentState.isVisible) {
        if (isPlaying) {
          _updateState(_currentState.copyWith(
            state: VoiceCapsuleState.speaking,
          ));
        } else {
          // Playback completed: smoothly transition back to listening for natural conversational turn
          if (_currentState.state == VoiceCapsuleState.speaking) {
            await _startListeningTurn();
          }
        }
      }
    });

    _partialSub = _streamService.partialTranscriptStream.listen((partial) {
      if (_currentState.isVisible) {
        _updateState(_currentState.copyWith(
          livePartialTranscript: partial,
          state: VoiceCapsuleState.listening,
        ));
      }
    });

    _finalSub = _streamService.finalTranscriptStream.listen((finalText) async {
      if (_currentState.isVisible && finalText.trim().isNotEmpty) {
        // Halt microphone capture immediately to free audio hardware for playback
        await _streamService.stopStreaming();
        _updateState(_currentState.copyWith(
          spokenText: finalText.trim(),
          livePartialTranscript: '',
          state: VoiceCapsuleState.processing,
        ));
        unawaited(executeIntent(finalText.trim()));
      }
    });

    _streamStateSub = _streamService.stateStream.listen((sState) {
      if (_currentState.isVisible) {
        if (sState == VoiceStreamState.listening) {
          _updateState(_currentState.copyWith(
            state: VoiceCapsuleState.listening,
            errorMessage: null,
          ));
        } else if (sState == VoiceStreamState.permissionDenied) {
          _updateState(_currentState.copyWith(
            state: VoiceCapsuleState.error,
            errorMessage: 'Microphone permission denied',
          ));
        }
      }
    });

    _errorSub = _streamService.errorStream.listen((err) {
      if (_currentState.isVisible) {
        _updateState(_currentState.copyWith(
          state: VoiceCapsuleState.error,
          errorMessage: err,
        ));
      }
    });

    // Phase 3.3G: LiveKit + Sarvam real-time voice listeners
    _lkStateSub = _liveKitService.stateStream.listen((lkState) {
      if (!_currentState.isVisible) return;
      final mapped = switch (lkState) {
        LiveKitVoiceState.idle => VoiceCapsuleState.idle,
        LiveKitVoiceState.requestingPermission ||
        LiveKitVoiceState.connecting ||
        LiveKitVoiceState.reconnecting =>
          VoiceCapsuleState.connecting,
        LiveKitVoiceState.listening => VoiceCapsuleState.listening,
        LiveKitVoiceState.thinking => VoiceCapsuleState.processing,
        LiveKitVoiceState.speaking => VoiceCapsuleState.speaking,
        LiveKitVoiceState.muted => VoiceCapsuleState.muted,
        LiveKitVoiceState.permissionDenied ||
        LiveKitVoiceState.error =>
          VoiceCapsuleState.error,
      };
      _updateState(_currentState.copyWith(
        state: mapped,
        errorMessage: lkState == LiveKitVoiceState.listening
            ? null
            : _liveKitService.lastErrorMessage,
      ));
    });

    _lkTranscriptSub = _liveKitService.transcriptStream.listen((text) {
      if (_currentState.isVisible && text.trim().isNotEmpty) {
        _updateState(_currentState.copyWith(
          spokenText: text.trim(),
          livePartialTranscript: text.trim(),
        ));
      }
    });

    _lkAgentReplySub = _liveKitService.agentReplyStream.listen((reply) {
      if (_currentState.isVisible && reply.trim().isNotEmpty) {
        _updateState(_currentState.copyWith(
          assistantReply: reply.trim(),
        ));
      }
    });

    _lkUiActionSub = _liveKitService.uiActionStream.listen((action) {
      unawaited(_handleLiveKitUiAction(action));
    });

    _lkErrorSub = _liveKitService.errorStream.listen((err) {
      if (_currentState.isVisible) {
        _updateState(_currentState.copyWith(
          state: VoiceCapsuleState.error,
          errorMessage: err,
        ));
      }
    });
  }

  Future<void> _handleLiveKitUiAction(Map<String, dynamic> action) async {
    final type = (action['type'] ?? '').toString();
    switch (type) {
      case 'filter_veg':
        _updateState(_currentState.copyWith(activeFilter: 'Veg'));
        try {
          BhojanRouter.router.go('/kitchens?filter=veg');
        } catch (_) {}
      case 'open_kitchen':
        final slug = (action['slug'] ?? '').toString();
        if (slug.isNotEmpty) {
          _updateState(_currentState.copyWith(activeKitchenId: slug));
          try {
            BhojanRouter.router.push('/restaurant/$slug');
          } catch (_) {}
        }
      case 'cart_add':
        final slug = (action['restaurantSlug'] ?? '').toString();
        final itemId = (action['itemId'] ?? '').toString();
        final itemName = (action['itemName'] ?? '').toString();
        final unitPrice = (action['unitPrice'] as num?)?.toInt() ?? 0;
        final isVeg = action['isVeg'] != false;
        final qty = (action['quantity'] as num?)?.toInt() ?? 1;
        if (sl.isRegistered<CartBloc>() && itemId.isNotEmpty) {
          sl<CartBloc>().add(AddToCartRequested(CartItem(
            id: itemId,
            dishId: itemId,
            name: itemName,
            unitPrice: unitPrice,
            quantity: qty,
            isVeg: isVeg,
            kitchenId: slug,
            kitchenName: _currentState.activeKitchenName ?? slug,
          )));
        }
      case 'cart_update':
        final itemId = (action['itemId'] ?? '').toString();
        final qty = (action['quantity'] as num?)?.toInt() ?? 1;
        if (sl.isRegistered<CartBloc>() && itemId.isNotEmpty) {
          sl<CartBloc>().add(UpdateQuantityRequested(itemId, qty));
        }
      case 'cart_remove':
        final itemId = (action['itemId'] ?? '').toString();
        if (sl.isRegistered<CartBloc>() && itemId.isNotEmpty) {
          sl<CartBloc>().add(RemoveFromCartRequested(itemId));
        }
      case 'navigate_checkout':
        try {
          BhojanRouter.router.push('/checkout');
        } catch (_) {}
    }
  }

  String _resolvePreferredLanguageCode() {
    String raw = '';
    if (_preferredLanguageProvider != null) {
      raw = _preferredLanguageProvider();
    } else if (sl.isRegistered<PreferencesService>()) {
      raw = sl<PreferencesService>().getLanguage();
    }
    final normalized = raw.trim().toLowerCase();
    if (normalized == 'telugu' || normalized == 'te' || normalized == 'te-in') {
      return 'te-IN';
    }
    if (normalized == 'hindi' || normalized == 'hi' || normalized == 'hi-in') {
      return 'hi-IN';
    }
    return 'en-IN';
  }

  String _buildWarmGreeting(String languageCode, {required bool hasRestaurant}) {
    if (hasRestaurant) {
      return switch (languageCode) {
        'te-IN' => 'నమస్కారం! నేను మీకు ఎలా సహాయం చేయగలను?',
        'hi-IN' => 'नमस्ते! मैं आपकी क्या सहायता कर सकती हूँ?',
        _ => 'Hi! How can I help you?',
      };
    }
    return switch (languageCode) {
      'te-IN' =>
        'నమస్కారం! వాయిస్ ఆర్డరింగ్ ప్రారంభించడానికి ఒక రెస్టారెంట్‌ను ఎంచుకోండి.',
      'hi-IN' =>
        'नमस्ते! वॉइस ऑर्डरिंग शुरू करने के लिए कृपया कोई रेस्टोरेंट चुनें।',
      _ =>
        'Hi! How can I help you? Open a restaurant whenever you are ready to order.',
    };
  }

  String? _extractRestaurantIdFromRoute() {
    String currentPath = '';
    if (_currentPathProvider != null) {
      currentPath = _currentPathProvider();
    } else {
      try {
        currentPath =
            BhojanRouter.router.routerDelegate.currentConfiguration.uri.path;
      } catch (_) {}
    }
    final uri = Uri.tryParse(currentPath);
    final segments = uri?.pathSegments ?? const <String>[];
    if (segments.length >= 2 &&
        segments[0] == 'restaurant' &&
        segments[1].trim().isNotEmpty) {
      return Uri.decodeComponent(segments[1].trim());
    }
    return null;
  }

  String? _resolveTenantId({String? explicitKitchenId}) {
    final explicit = explicitKitchenId?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      return explicit;
    }
    final routeId = _extractRestaurantIdFromRoute();
    if (routeId != null && routeId.isNotEmpty) {
      return routeId;
    }
    return null;
  }

  /// Start a listening turn: attempts LiveKit real-time voice when enabled
  /// and a valid restaurant tenant context is available.
  Future<void> _startListeningTurn({String? language}) async {
    if (_isTurnStarting) return;
    _isTurnStarting = true;

    try {
      final resolvedLang =
          (language != null && language.trim().isNotEmpty && language != 'unknown')
              ? language.trim()
              : _resolvePreferredLanguageCode();

      if (EnvironmentConfig.useLiveKitVoice) {
        await _streamService.cancelStreaming();
        final activeId = _currentState.activeKitchenId?.trim();
        final tenantId = (activeId != null && activeId.isNotEmpty)
            ? activeId
            : _resolveTenantId();
        if (tenantId == null || tenantId.isEmpty) {
          // No restaurant selected yet: keep assistant open in warm idle state
          // with a friendly invitation instead of a premature error or 400 call.
          _updateState(_currentState.copyWith(
            state: VoiceCapsuleState.idle,
            assistantReply: _buildWarmGreeting(resolvedLang, hasRestaurant: false),
            errorMessage: null,
          ));
          return;
        }
        await _liveKitService.startSession(
          tenantId: tenantId,
          preferredLanguage: resolvedLang,
        );
        return;
      }

      // Legacy rollback path only (when EnvironmentConfig.useLiveKitVoice == false)
      // 1. Permission check
      final hasPerm = await _streamService.checkMicrophonePermission();
      if (!hasPerm) {
        final granted = await _streamService.requestMicrophonePermission();
        if (!granted) {
          _updateState(_currentState.copyWith(
            state: VoiceCapsuleState.error,
            errorMessage: 'Microphone permission denied',
          ));
          return;
        }
      }

      // 2. Set connecting state (never show listening prematurely)
      _updateState(_currentState.copyWith(
        state: VoiceCapsuleState.connecting,
        livePartialTranscript: '',
        errorMessage: null,
      ));

      // 3. Attempt cloud streaming (bounded by 2s connectTimeout)
      final cloudStarted = await _streamService.startStreaming(
        language: language ?? 'unknown',
      );

      if (cloudStarted) {
        // Native AudioRecord started via voice:ready; state stream updates to listening
        _updateState(_currentState.copyWith(
          state: VoiceCapsuleState.listening,
          errorMessage: null,
        ));
        return;
      }

      // 4. Cloud unavailable / timed out: Immediate Native Android STT fallback
      debugPrint('[VoiceActionCoordinator] Cloud STT unavailable, using on-device SpeechRecognizer');
      final recognizerAvailable =
          await _assistantService.isSpeechRecognitionAvailable();

      if (!recognizerAvailable) {
        _updateState(_currentState.copyWith(
          state: VoiceCapsuleState.error,
          errorMessage: _streamService.lastErrorMessage ?? 'Speech recognition unavailable',
        ));
        return;
      }

      // Enter listening state now that native recognizer is invoked
      _updateState(_currentState.copyWith(
        state: VoiceCapsuleState.listening,
        errorMessage: null,
      ));

      final spokenText = await _assistantService.listenFromMic(lang: language);
      if (!_currentState.isVisible) return;

      if (spokenText.trim().isNotEmpty) {
        _updateState(_currentState.copyWith(
          state: VoiceCapsuleState.processing,
          spokenText: spokenText.trim(),
        ));
        unawaited(executeIntent(spokenText.trim()));
      } else {
        // User cancelled or silent turn; reset to idle
        if (_currentState.state == VoiceCapsuleState.listening) {
          _updateState(_currentState.copyWith(
            state: VoiceCapsuleState.idle,
          ));
        }
      }
    } catch (e) {
      debugPrint('[VoiceActionCoordinator] _startListeningTurn error: $e');
      _updateState(_currentState.copyWith(
        state: VoiceCapsuleState.error,
        errorMessage: 'Voice input error: $e',
      ));
    } finally {
      _isTurnStarting = false;
    }
  }

  /// Start ambient voice session across any screen
  Future<void> startVoiceSession({
    String? kitchenId,
    String? kitchenName,
  }) async {
    await _assistantService.stopSpeaking();

    final resolvedLang = _resolvePreferredLanguageCode();
    final resolvedTenantId = _resolveTenantId(explicitKitchenId: kitchenId);
    final previousTenantId = _currentState.activeKitchenId?.trim();

    // Prevent cross-tenant or stale LiveKit rooms when switching restaurants
    // or opening the assistant on a screen without a selected restaurant.
    if (EnvironmentConfig.useLiveKitVoice &&
        _liveKitService.activeRoomName != null &&
        previousTenantId != resolvedTenantId) {
      await _liveKitService.endSession();
    }

    if (EnvironmentConfig.useLiveKitVoice &&
        (resolvedTenantId == null || resolvedTenantId.isEmpty)) {
      _updateState(VoiceActionState(
        isVisible: true,
        state: VoiceCapsuleState.idle,
        activeKitchenId: null,
        activeKitchenName: null,
        activeFilter: _currentState.activeFilter,
        spokenText: '',
        livePartialTranscript: '',
        assistantReply: _buildWarmGreeting(resolvedLang, hasRestaurant: false),
        errorMessage: null,
      ));
      return;
    }

    _updateState(VoiceActionState(
      isVisible: true,
      state: VoiceCapsuleState.connecting,
      activeKitchenId: resolvedTenantId,
      activeKitchenName: kitchenName ??
          (resolvedTenantId == previousTenantId
              ? _currentState.activeKitchenName
              : null),
      activeFilter: _currentState.activeFilter,
      spokenText: '',
      livePartialTranscript: '',
      assistantReply: _buildWarmGreeting(resolvedLang, hasRestaurant: true),
      errorMessage: null,
    ));

    await _startListeningTurn(language: resolvedLang);
  }

  /// Toggle mute/pause listening during active session
  Future<void> toggleMute() async {
    if (EnvironmentConfig.useLiveKitVoice) {
      if (_currentState.state == VoiceCapsuleState.speaking) {
        await _liveKitService.interruptAndListen();
        return;
      }
      if (_currentState.state == VoiceCapsuleState.listening ||
          _currentState.state == VoiceCapsuleState.connecting) {
        await _liveKitService.setMicrophoneMuted(true);
      } else if (_currentState.state == VoiceCapsuleState.muted) {
        await _liveKitService.setMicrophoneMuted(false);
      } else if (_currentState.state == VoiceCapsuleState.idle ||
          _currentState.state == VoiceCapsuleState.error) {
        await _startListeningTurn(language: 'unknown');
      }
      return;
    }

    if (_currentState.state == VoiceCapsuleState.speaking) {
      // Immediate barge-in: cancel speech output and listen to user
      await _assistantService.stopSpeaking();
      await _startListeningTurn(language: 'unknown');
      return;
    }
    if (_currentState.state == VoiceCapsuleState.listening ||
        _currentState.state == VoiceCapsuleState.connecting) {
      await _streamService.stopStreaming();
      _updateState(_currentState.copyWith(
        state: VoiceCapsuleState.muted,
      ));
    } else if (_currentState.state == VoiceCapsuleState.muted ||
        _currentState.state == VoiceCapsuleState.idle ||
        _currentState.state == VoiceCapsuleState.error) {
      await _startListeningTurn(language: 'unknown');
    }
  }

  /// Close ambient voice session
  Future<void> endSession() async {
    await _liveKitService.endSession();
    await _assistantService.stopSpeaking();
    await _streamService.cancelStreaming();
    _updateState(const VoiceActionState(
      isVisible: false,
      state: VoiceCapsuleState.idle,
    ));
  }

  /// Core Intent & Action Execution for Real Kitchen Navigation and Filtering
  Future<void> executeIntent(String transcript) async {
    final clean = transcript.trim().toLowerCase();
    debugPrint('[VoiceActionCoordinator] Analyzing intent for: "$clean"');

    _updateState(_currentState.copyWith(
      state: VoiceCapsuleState.processing,
      spokenText: transcript.trim(),
    ));

    try {
      final kitchensResult = await _kitchenRepository.getKitchens();
      final kitchens = kitchensResult.kitchens;

      // Determine active kitchen context: from current state or GoRouter path
      String? effectiveKitchenId = _currentState.activeKitchenId;
      if (effectiveKitchenId == null || effectiveKitchenId.isEmpty) {
        try {
          final currentPath = BhojanRouter.router.routerDelegate.currentConfiguration.uri.path;
          if (currentPath.startsWith('/restaurant/')) {
            effectiveKitchenId = currentPath.replaceFirst('/restaurant/', '');
          }
        } catch (_) {}
      }

      Kitchen? currentKitchen;
      if (effectiveKitchenId != null && effectiveKitchenId.isNotEmpty) {
        for (final k in kitchens) {
          if (k.id == effectiveKitchenId ||
              k.slug == effectiveKitchenId ||
              k.id.contains(effectiveKitchenId) ||
              effectiveKitchenId.contains(k.id)) {
            currentKitchen = k;
            break;
          }
        }
      }

      // Fetch dishes for active kitchen if known
      List<DishItem> activeDishes = [];
      if (effectiveKitchenId != null && effectiveKitchenId.isNotEmpty) {
        final dishResult = await _kitchenRepository.getDishesForKitchen(effectiveKitchenId);
        activeDishes = dishResult.dishes;
      }

      // 0. Explicit Cart & Checkout Intent (e.g. "checkout", "view cart", "open cart")
      // Only triggered immediately if there is NO dish or addition keyword in the query.
      if (_isExplicitCheckoutOrCartIntent(clean) && !_hasDishOrAdditionIntent(clean)) {
        await _handleCheckoutOrCartIntent(clean);
        return;
      }

      // 1. Dietary Filter Intent (Veg / Non-veg)
      if (_isVegFilterIntent(clean)) {
        await _handleFilterIntent('Veg',
            isTelugu: _isTelugu(clean), isHindi: _isHindi(clean));
        return;
      } else if (_isNonVegFilterIntent(clean)) {
        await _handleFilterIntent('Non-veg',
            isTelugu: _isTelugu(clean), isHindi: _isHindi(clean));
        return;
      }

      // 2. Kitchen Navigation Intent (e.g. "open mana inti", "ఇంటి భోజనం ఓపెన్ చేయి")
      final matchedKitchen = _resolveKitchenFromTranscript(clean, kitchens);
      final isExplicitNav = clean.contains('open') ||
          clean.contains('ఓపెన్') ||
          clean.contains('खोल') ||
          clean.contains('kitchen') ||
          clean.contains('వంటిల్లు') ||
          clean.contains('రెస్టారెంట్') ||
          clean.contains('restaurant');

      if (matchedKitchen != null && (isExplicitNav || !_isCartAdditionIntent(clean))) {
        await _handleKitchenNavigation(matchedKitchen, clean);
        return;
      }

      // 3. Dish & Cart Addition Intent (Match against active menu or all kitchens)
      // Handles: "Add 2 biryani", "Place order for 2 biryani", "Order 2 curd rice", "ఆర్డర్ చెయ్యి 2 దోసెలు", "ऑर्डर करो 2 बिरयानी"
      final matchedDishResult = await _resolveDishFromTranscript(
        clean,
        activeDishes: activeDishes,
        kitchens: kitchens,
        currentKitchen: currentKitchen,
      );

      if (matchedDishResult != null) {
        await _handleDishCartAddition(
          dish: matchedDishResult.dish,
          kitchen: matchedDishResult.kitchen,
          quantity: matchedDishResult.quantity,
          query: clean,
        );
        return;
      }

      if (matchedKitchen != null) {
        await _handleKitchenNavigation(matchedKitchen, clean);
        return;
      }

      // 4. Standalone Order / Checkout Intent (e.g. "place order", "order now", "ఆర్డర్ చేయండి", "ऑर्डर करो", "checkout")
      // When no dish is matched in transcript, standalone order/checkout commands navigate to checkout
      if (_isStandaloneCheckoutIntent(clean) || _isExplicitCheckoutOrCartIntent(clean)) {
        await _handleCheckoutOrCartIntent(clean);
        return;
      }

      // 4. Topmost / Best Category Search ("topmost biryani", "best thali")
      if (_isTopmostCategoryIntent(clean)) {
        final category = _extractCategory(clean);
        final topKitchen = _findTopmostKitchenForCategory(category, kitchens);
        if (topKitchen != null) {
          await _handleKitchenNavigation(topKitchen, clean,
              reason: 'topmost $category');
          return;
        }
      }

      // 5. Order Status Intent ("status of my order", "track my order")
      if (_isOrderStatusIntent(clean)) {
        await _handleOrderStatusNavigation(clean);
        return;
      }

      // 6. General Cart Addition Guard (fallback when dish name not identified)
      if (_isCartAdditionIntent(clean)) {
        await _handleCartAdditionGuard(clean);
        return;
      }

      // 8. Dish / General Food Discovery Intent ("show me biryani", "where is dosa", "under 200")
      if (_isDiscoveryIntent(clean)) {
        await _handleDiscoveryNavigation(clean);
        return;
      }

      // 9. Context-Aware Conversational Fallback / Waiter Greeting
      await _handleConversationalFallback(
        transcript,
        activeKitchen: currentKitchen,
        activeDishes: activeDishes,
      );
    } catch (e) {
      debugPrint('[VoiceActionCoordinator] Error executing intent: $e');
      _updateState(_currentState.copyWith(
        state: VoiceCapsuleState.error,
        errorMessage: 'Could not process voice command: $e',
      ));
    }
  }

  // --- Intent Resolvers ---

  bool _isTelugu(String text) => RegExp(r'[\u0C00-\u0C7F]').hasMatch(text);
  bool _isHindi(String text) => RegExp(r'[\u0900-\u097F]').hasMatch(text);

  bool _isVegFilterIntent(String query) {
    return query.contains('pure veg') ||
        query.contains('veg filter') ||
        query.contains('వెజ్') ||
        query.contains('శాకాహారం') ||
        query.contains('शाकाहारी') ||
        query.contains('वेज') ||
        query.contains('shakahari') ||
        query == 'veg' ||
        query == 'pure veg only';
  }

  bool _isNonVegFilterIntent(String query) {
    return query.contains('non-veg') ||
        query.contains('non veg') ||
        query.contains('నాన్ వెజ్') ||
        query.contains('నాన్-వెజ్') ||
        query.contains('మాంసాహారం') ||
        query.contains('मांसाहारी') ||
        query.contains('नॉन-वेज') ||
        query.contains('chicken') ||
        query.contains('mutton');
  }

  bool _isTopmostCategoryIntent(String query) {
    return query.contains('topmost') ||
        query.contains('top') ||
        query.contains('best') ||
        query.contains('టాప్') ||
        query.contains('టాప్మోస్ట్') ||
        query.contains('मस्त') ||
        query.contains('सबसे अच्छा') ||
        query.contains('टॉप') ||
        query.contains('మంచి');
  }

  String _extractCategory(String query) {
    if (query.contains('biryani') || query.contains('బిర్యానీ') || query.contains('बिरयानी')) return 'Biryani';
    if (query.contains('thali') || query.contains('తాళి') || query.contains('थाली') || query.contains('భోజనం')) {
      return 'Thalis';
    }
    if (query.contains('dosa') || query.contains('దోశ') || query.contains('डोसा') || query.contains('idli') || query.contains('ఇడ్లీ') || query.contains('इडली')) return 'Breakfast';
    return 'Homestyle';
  }

  Kitchen? _findTopmostKitchenForCategory(
      String category, List<Kitchen> kitchens) {
    final matching = kitchens.where((k) {
      final cLower = category.toLowerCase();
      return k.cuisines.any((c) => c.toLowerCase().contains(cLower)) ||
          k.name.toLowerCase().contains(cLower);
    }).toList();

    if (matching.isEmpty && kitchens.isNotEmpty) {
      // Return highest-rated kitchen overall
      final sorted = List<Kitchen>.from(kitchens)
        ..sort((a, b) => b.rating.compareTo(a.rating));
      return sorted.first;
    }

    matching.sort((a, b) => b.rating.compareTo(a.rating));
    return matching.isNotEmpty ? matching.first : null;
  }

  Kitchen? _resolveKitchenFromTranscript(
      String query, List<Kitchen> kitchens) {
    // Direct or fuzzy match against kitchen name, slug, or keywords
    for (final k in kitchens) {
      final nameLower = k.name.toLowerCase();
      final slugLower = k.slug.toLowerCase();

      // Check key phrases
      if (nameLower.contains('mana inti') &&
          (query.contains('mana inti') ||
              query.contains('మన ఇంటి') ||
              query.contains('manainti'))) {
        return k;
      }
      if (nameLower.contains('inti bhojanam') &&
          (query.contains('inti bhojanam') ||
              query.contains('ఇంటి భోజనం') ||
              query.contains('ghar kha khana'))) {
        return k;
      }
      if (query.contains(nameLower) || query.contains(slugLower)) {
        return k;
      }
    }
    return null;
  }

  bool _isOrderStatusIntent(String query) {
    return query.contains('order status') ||
        query.contains('status of my order') ||
        query.contains('track') ||
        query.contains('previous order') ||
        query.contains('past order') ||
        query.contains('where is my food') ||
        query.contains('ఆర్డర్ స్టేటస్') ||
        query.contains('ఎక్కడ ఉంది') ||
        query.contains('ऑर्डर स्टेटस') ||
        query.contains('कहाँ है');
  }

  bool _isExplicitCheckoutOrCartIntent(String query) {
    final clean = query.trim().toLowerCase();
    return clean.contains('checkout') ||
        clean.contains('check out') ||
        clean.contains('proceed to checkout') ||
        clean.contains('go to checkout') ||
        clean.contains('view cart') ||
        clean.contains('open cart') ||
        clean.contains('show cart') ||
        clean.contains('show my cart') ||
        clean.contains('my cart') ||
        clean.contains('go to cart') ||
        clean.contains('pay now') ||
        clean.contains('proceed to pay') ||
        clean.contains('make payment') ||
        clean.contains('చెక్‌అవుట్') ||
        clean.contains('చేక్ అవుట్') ||
        clean.contains('చెకౌట్') ||
        clean.contains('కార్ట్ చూడు') ||
        clean.contains('కార్ట్ చూపించు') ||
        clean.contains('కార్ట్ ఓపెన్') ||
        clean.contains('నా కార్ట్') ||
        clean.contains('బిల్ చెయ్యి') ||
        clean.contains('బిల్లు') ||
        clean.contains('పేమెంట్') ||
        clean.contains('चेकआउट') ||
        clean.contains('कार्ट दिखाओ') ||
        clean.contains('कार्ट खोलो') ||
        clean.contains('मेरा कार्ट') ||
        clean.contains('बिल बनाओ') ||
        clean.contains('पेमेंट करो');
  }

  bool _isStandaloneCheckoutIntent(String query) {
    final clean = query.trim().toLowerCase();
    return clean == 'place order' ||
        clean == 'place an order' ||
        clean == 'place the order' ||
        clean == 'order now' ||
        clean == 'order cheyi' ||
        clean == 'order cheyandi' ||
        clean == 'ఆర్డర్ చెయ్యి' ||
        clean == 'ఆర్డర్ చేయండి' ||
        clean == 'ఆర్డర్' ||
        clean == 'ऑर्डर करो' ||
        clean == 'ऑर्डर कर दो' ||
        clean == 'ऑर्डर दें';
  }

  bool _hasDishOrAdditionIntent(String clean) {
    return _isCartAdditionIntent(clean) ||
        _parseQuantity(clean) > 1 ||
        clean.contains('biryani') ||
        clean.contains('dosa') ||
        clean.contains('idli') ||
        clean.contains('rice') ||
        clean.contains('thali') ||
        clean.contains('curd') ||
        clean.contains('వడ') ||
        clean.contains('దోసె') ||
        clean.contains('దోస') ||
        clean.contains('ఇడ్లీ') ||
        clean.contains('బిర్యానీ') ||
        clean.contains('రైస్') ||
        clean.contains('భోజనం') ||
        clean.contains('दाल') ||
        clean.contains('चावल') ||
        clean.contains('रोटी');
  }

  bool _isCartAdditionIntent(String query) {
    return query.contains('add') ||
        query.contains('యాడ్') ||
        query.contains('dalo') ||
        query.contains('chahiye') ||
        query.contains('चाहिए') ||
        query.contains('kavali') ||
        query.contains('కావాలి') ||
        query.contains('idli') ||
        query.contains('ఇడ్లీ') ||
        query.contains('इडली') ||
        query.contains('dosa') ||
        query.contains('దోసె') ||
        query.contains('దోస') ||
        query.contains('डोसा') ||
        query.contains('would like') ||
        query.contains('order');
  }

  bool _isDiscoveryIntent(String query) {
    return query.contains('search') ||
        query.contains('find') ||
        query.contains('show') ||
        query.contains('under ') ||
        query.contains('below ') ||
        query.contains('चाहिए') ||
        query.contains('दिखाओ') ||
        query.contains('చూపించు') ||
        query.contains('ఎక్కడ');
  }

  // --- Handlers ---

  Future<void> _handleKitchenNavigation(Kitchen kitchen, String query,
      {String? reason}) async {
    final isTelugu = _isTelugu(query);
    final isHindi = _isHindi(query);
    final String reply = isTelugu
        ? 'మీ కోసం ${kitchen.name} ఓపెన్ చేసాను. ఏ వంటకం కావాలి?'
        : (isHindi
            ? 'मैंने आपके लिए ${kitchen.name} खोल दिया है। आप क्या ऑर्डर करना चाहेंगे?'
            : 'Opened ${kitchen.name} for you. What dish would you like to order?');

    final String lang = isTelugu ? 'te-IN' : (isHindi ? 'hi-IN' : 'en-IN');

    _updateState(_currentState.copyWith(
      state: VoiceCapsuleState.speaking,
      assistantReply: reply,
      activeKitchenId: kitchen.id,
      activeKitchenName: kitchen.name,
    ));

    // Real App Navigation directly to Kitchen Menu
    try {
      if (BhojanRouter.rootNavigatorKey.currentState != null) {
        unawaited(BhojanRouter.router.push('/restaurant/${kitchen.id}'));
      }
    } catch (e) {
      debugPrint('[VoiceActionCoordinator] Navigation error: $e');
    }

    // Speak response via authentic Sarvam Bulbul Aparna or on-device native TTS fallback (non-blocking)
    unawaited(_assistantService.speak(reply, lang: lang, voice: 'aparna'));
  }

  Future<void> _handleFilterIntent(String filter,
      {required bool isTelugu, bool isHindi = false}) async {
    final String reply = isTelugu
        ? (filter == 'Non-veg'
            ? 'మీ కోసం నాన్-వెజ్ ఫిల్టర్ అప్లై చేసాను. బిర్యానీ మరియు స్టార్టర్లను చూడండి!'
            : 'మీ కోసం వెజ్ ఫిల్టర్ అప్లై చేసాను. అందుబాటులో ఉన్న శాకాహార వంటకాలను చూడండి!')
        : (isHindi
            ? (filter == 'Non-veg'
                ? 'मैंने आपके लिए नॉन-वेज फ़िल्टर लगा दिया है। बिरयानी और स्टार्टर्स देख सकते हैं!'
                : 'मैंने आपके लिए वेज फ़िल्टर लगा दिया है। सभी शाकाहारी व्यंजन देख सकते हैं!')
            : (filter == 'Non-veg'
                ? "I've applied the Non-veg filter to show you chicken biryanis and starters. Take a look at the options available!"
                : "I've applied the Veg filter to show you available vegetarian options. Take a look!"));

    final String lang = isTelugu ? 'te-IN' : (isHindi ? 'hi-IN' : 'en-IN');

    _updateState(_currentState.copyWith(
      state: VoiceCapsuleState.speaking,
      assistantReply: reply,
      activeFilter: filter,
    ));

    unawaited(_assistantService.speak(reply, lang: lang, voice: 'aparna'));
  }

  Future<void> _handleOrderStatusNavigation(String query) async {
    final isTelugu = _isTelugu(query);
    final isHindi = _isHindi(query);
    const String route = AppRoutes.orders;

    final String reply = isTelugu
        ? 'మీ భోజన్ డైరెక్ట్ ఆర్డర్ స్టేటస్ తనిఖీ చేస్తున్నాను.'
        : (isHindi
            ? 'आपके भोजन डायरेक्ट ऑर्डर का स्टेटस चेक कर रहे हैं।'
            : 'Checking the live status of your BhojanOS Direct order.');

    final String lang = isTelugu ? 'te-IN' : (isHindi ? 'hi-IN' : 'en-IN');

    _updateState(_currentState.copyWith(
      state: VoiceCapsuleState.speaking,
      assistantReply: reply,
    ));

    try {
      if (BhojanRouter.rootNavigatorKey.currentState != null) {
        unawaited(BhojanRouter.router.push(route));
      }
    } catch (e) {
      debugPrint('[VoiceActionCoordinator] Order navigation error: $e');
    }

    unawaited(_assistantService.speak(reply, lang: lang, voice: 'aparna'));
  }

  Future<void> _handleDishCartAddition({
    required DishItem dish,
    required Kitchen kitchen,
    required int quantity,
    required String query,
  }) async {
    final isTelugu = _isTelugu(query);
    final isHindi = _isHindi(query);
    final totalPrice = dish.price * quantity;

    // 1. Dispatch real CartItem to CartBloc singleton
    final cartItem = CartItem(
      id: '${dish.id}_voice_${DateTime.now().millisecondsSinceEpoch}',
      dishId: dish.id,
      name: dish.name,
      unitPrice: dish.price,
      quantity: quantity,
      isVeg: dish.isVeg,
      kitchenId: kitchen.id,
      kitchenName: kitchen.name,
    );

    if (sl.isRegistered<CartBloc>()) {
      sl<CartBloc>().add(AddToCartRequested(cartItem));
    }

    // 2. Ensure user is on the kitchen menu screen so they see the live cart update
    try {
      if (BhojanRouter.rootNavigatorKey.currentState != null) {
        final currentPath = BhojanRouter.router.routerDelegate.currentConfiguration.uri.path;
        if (!currentPath.contains(kitchen.id)) {
          unawaited(BhojanRouter.router.push('/restaurant/${kitchen.id}'));
        }
      }
    } catch (e) {
      debugPrint('[VoiceActionCoordinator] Navigation error: $e');
    }

    // 3. Spoken confirmation in authentic Aparna persona
    final String reply = isTelugu
        ? 'మీ కార్ట్‌కి $quantity ${dish.name} (₹$totalPrice) యాడ్ చేసాను! ఇంకా ఏమైనా కావాలా?'
        : (isHindi
            ? 'मैंने आपके कार्ट में $quantity ${dish.name} (₹$totalPrice) जोड़ दिया है! कुछ और चाहिए?'
            : 'Added $quantity ${dish.name} (₹$totalPrice) to your cart from ${kitchen.name}!');

    final String lang = isTelugu ? 'te-IN' : (isHindi ? 'hi-IN' : 'en-IN');

    _updateState(_currentState.copyWith(
      state: VoiceCapsuleState.speaking,
      assistantReply: reply,
      activeKitchenId: kitchen.id,
      activeKitchenName: kitchen.name,
    ));

    unawaited(_assistantService.speak(reply, lang: lang, voice: 'aparna'));
  }

  Future<_DishMatchResult?> _resolveDishFromTranscript(
    String query, {
    List<DishItem>? activeDishes,
    required List<Kitchen> kitchens,
    Kitchen? currentKitchen,
  }) async {
    final clean = query.toLowerCase();
    final quantity = _parseQuantity(clean);

    // 1. If currently inside a kitchen menu, search its dishes first
    if (activeDishes != null && activeDishes.isNotEmpty && currentKitchen != null) {
      final matchedInMenu = _matchDishInList(clean, activeDishes);
      if (matchedInMenu != null) {
        return _DishMatchResult(
          dish: matchedInMenu,
          kitchen: currentKitchen,
          quantity: quantity,
        );
      }
    }

    // 2. Otherwise search across all available kitchen menus
    for (final k in kitchens) {
      final res = await _kitchenRepository.getDishesForKitchen(k.id);
      final matched = _matchDishInList(clean, res.dishes);
      if (matched != null) {
        return _DishMatchResult(
          dish: matched,
          kitchen: k,
          quantity: quantity,
        );
      }
    }

    return null;
  }

  DishItem? _matchDishInList(String query, List<DishItem> dishes) {
    DishItem? bestMatch;
    int bestScore = 0;

    for (final dish in dishes) {
      final nameLower = dish.name.toLowerCase();
      final cleanName = nameLower.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').trim();

      // Collect synonym keywords based on dish name
      final keywords = <String>[nameLower, cleanName];
      if (nameLower.contains('tomato rice')) {
        keywords.addAll(['tomato rice', 'tamata rice', 'టమాటో రైస్', 'టమాట రైస్', 'టోमैटो राइस', 'टमाटर चावल', 'rice']);
      } else if (nameLower.contains('dosa')) {
        keywords.addAll(['masala dosa', 'malasa dosa', 'plain dosa', 'dosa', 'dose', 'దోస', 'దోశ', 'దోసె', 'దోసెలు', 'డోసా', 'डोसा']);
      } else if (nameLower.contains('idli')) {
        keywords.addAll(['idli', 'idly', 'ఇడ్లీ', 'इडली']);
      } else if (nameLower.contains('wada') || nameLower.contains('vada')) {
        keywords.addAll(['medu wada', 'medu vada', 'wada', 'vada', 'వడ', 'वड़ा', 'वडा']);
      } else if (nameLower.contains('biryani')) {
        keywords.addAll(['chicken biryani', 'dum biryani', 'biryani', 'బిర్యానీ', 'बिरयानी']);
      } else if (nameLower.contains('thali')) {
        keywords.addAll(['andhra veg thali', 'veg thali', 'thali', 'తాళి', 'थाली', 'bhojanam', 'భోజనం']);
      } else if (nameLower.contains('pulihora')) {
        keywords.addAll(['special pulihora', 'pulihora', 'పులిహోర', 'tamarind rice']);
      } else if (nameLower.contains('curd rice')) {
        keywords.addAll(['curd rice', 'పెరుగన్నం', 'दही चावल']);
      }

      for (final kw in keywords) {
        if (kw.isNotEmpty && query.contains(kw)) {
          if (kw.length > bestScore) {
            bestScore = kw.length;
            bestMatch = dish;
          }
        }
      }
    }
    return bestMatch;
  }

  int _parseQuantity(String query) {
    final q = query.toLowerCase();
    final digitMatch = RegExp(r'\b(\d{1,2})\b').firstMatch(q);
    if (digitMatch != null) {
      final parsed = int.tryParse(digitMatch.group(1)!);
      if (parsed != null && parsed > 0 && parsed <= 20) {
        return parsed;
      }
    }

    if (q.contains('rendu') || q.contains('రెండు') || q.contains('दो ') || q.contains('two')) {
      return 2;
    }
    if (q.contains('moodu') || q.contains('మూడు') || q.contains('तीन') || q.contains('three')) {
      return 3;
    }
    if (q.contains('naalugu') || q.contains('నాలుగు') || q.contains('चार') || q.contains('four')) {
      return 4;
    }
    if (q.contains('aidu') || q.contains('ఐదు') || q.contains('पाँच') || q.contains('five')) {
      return 5;
    }
    return 1;
  }

  Future<void> _handleCheckoutOrCartIntent(String query) async {
    final isTelugu = _isTelugu(query);
    final isHindi = _isHindi(query);
    final String lang = isTelugu ? 'te-IN' : (isHindi ? 'hi-IN' : 'en-IN');

    final cartBloc = sl.isRegistered<CartBloc>() ? sl<CartBloc>() : null;
    final cartState = cartBloc?.state;
    final directItems = cartState?.items ?? [];
    final int totalAmount = (cartState?.grandTotal != null && (cartState?.grandTotal ?? 0) > 0)
        ? cartState!.grandTotal
        : (cartState?.subtotal ?? 0);
    final kitchenName = cartState?.kitchenName ?? 'your kitchen';

    // 1. If direct cart has items, proceed to checkout
    if (directItems.isNotEmpty) {
      final int count = directItems.fold<int>(0, (sum, i) => sum + i.quantity);
      final String reply = isTelugu
          ? 'ఖచ్చితంగా! మీ కార్ట్‌లో $count వంటకాలు ఉన్నాయి (మొత్తం ₹$totalAmount). ఆర్డర్ సమీక్షించడానికి చెక్‌అవుట్ ఓపెన్ చేస్తున్నాను.'
          : (isHindi
              ? 'ज़रूर! आपके कार्ट में $count व्यंजन हैं (कुल ₹$totalAmount)। चेकआउट स्क्रीन खोल रहे हैं।'
              : 'Opening checkout for your $count item${count > 1 ? 's' : ''} totaling ₹$totalAmount from $kitchenName.');

      _updateState(_currentState.copyWith(
        state: VoiceCapsuleState.speaking,
        assistantReply: reply,
      ));

      try {
        if (BhojanRouter.rootNavigatorKey.currentState != null) {
          final currentPath = BhojanRouter.router.routerDelegate.currentConfiguration.uri.path;
          if (currentPath == AppRoutes.checkout) {
            debugPrint('[VoiceActionCoordinator] Already at checkout route, skipping redundant push');
          } else {
            unawaited(BhojanRouter.router.push(AppRoutes.checkout));
          }
        }
      } catch (e) {
        debugPrint('[VoiceActionCoordinator] Checkout navigation error: $e');
        try {
          if (BhojanRouter.rootNavigatorKey.currentState != null) {
            final currentPath = BhojanRouter.router.routerDelegate.currentConfiguration.uri.path;
            if (currentPath != AppRoutes.cart && currentPath != AppRoutes.checkout) {
              unawaited(BhojanRouter.router.push(AppRoutes.cart));
            }
          }
        } catch (_) {}
      }

      unawaited(_assistantService.speak(reply, lang: lang, voice: 'aparna'));
      return;
    }

    // 2. Cart is empty - prompt user to add a dish
    final String emptyReply = isTelugu
        ? 'మీ కార్ట్ ప్రస్తుతం ఖాళీగా ఉంది. దయచేసి ముందుగా మెనూ నుండి మీకు నచ్చిన వంటకాన్ని ఎంచుకోండి.'
        : (isHindi
            ? 'आपका कार्ट अभी खाली है। कृपया पहले मेन्यू से कोई व्यंजन चुनें।'
            : 'Your cart is currently empty. Please add your favorite dish from the menu first.');

    _updateState(_currentState.copyWith(
      state: VoiceCapsuleState.speaking,
      assistantReply: emptyReply,
    ));

    unawaited(_assistantService.speak(emptyReply, lang: lang, voice: 'aparna'));
  }

  Future<void> _handleCartAdditionGuard(String query) async {
    final isTelugu = _isTelugu(query);
    final isHindi = _isHindi(query);
    final String reply = isTelugu
        ? 'మీ వంటకం గుర్తించబడింది. మెనూలో వివరాలు చూసి కస్టమైజ్ చేసుకోవడానికి సిద్ధంగా ఉంది!'
        : (isHindi
            ? 'आपकी पसंद नोट कर ली गई है। मेन्यू में मात्रा चुनकर कन्फर्म करें!'
            : 'I identified your dish request! Take a look at the menu options to review portions before adding.');

    final String lang = isTelugu ? 'te-IN' : (isHindi ? 'hi-IN' : 'en-IN');

    _updateState(_currentState.copyWith(
      state: VoiceCapsuleState.speaking,
      assistantReply: reply,
    ));

    unawaited(_assistantService.speak(reply, lang: lang, voice: 'aparna'));
  }

  Future<void> _handleDiscoveryNavigation(String query) async {
    final isTelugu = _isTelugu(query);
    final isHindi = _isHindi(query);
    final String reply = isTelugu
        ? 'మీ కోసం తాజా హోమ్‌మేడ్ వంటిళ్ళను ఎక్స్‌ప్లోర్ చేస్తున్నాను!'
        : (isHindi
            ? 'आपके लिए ताज़ा होममेड किचन ढूँढ रही हूँ। देखिये!'
            : 'Exploring authentic home kitchens for you. Take a look!');

    final String lang = isTelugu ? 'te-IN' : (isHindi ? 'hi-IN' : 'en-IN');

    _updateState(_currentState.copyWith(
      state: VoiceCapsuleState.speaking,
      assistantReply: reply,
    ));

    try {
      BhojanRouter.router.go(AppRoutes.search);
    } catch (e) {
      debugPrint('[VoiceActionCoordinator] Search navigation error: $e');
    }

    unawaited(_assistantService.speak(reply, lang: lang, voice: 'aparna'));
  }

  Future<void> _handleConversationalFallback(
    String transcript, {
    Kitchen? activeKitchen,
    List<DishItem> activeDishes = const [],
  }) async {
    final isTelugu = _isTelugu(transcript);
    final isHindi = _isHindi(transcript);

    // If active kitchen menu is open, guide customer with actual menu dishes
    if (activeKitchen != null && activeDishes.isNotEmpty) {
      final dishList = activeDishes.take(4).map((d) => d.name).join(', ');
      final String reply = isTelugu
          ? 'మీరు ${activeKitchen.name} మెనూలో ఉన్నారు. ఇందులో అందుబాటులో ఉన్న వంటకాలు: $dishList. మీరు ఏది ఆర్డర్ చేయాలనుకుంటున్నారు?'
          : (isHindi
              ? 'आप ${activeKitchen.name} के मेन्यू पर हैं। उपलब्ध व्यंजन: $dishList। आप क्या ऑर्डर करना चाहेंगे?'
              : "You're viewing ${activeKitchen.name}'s menu. Popular dishes are $dishList. Which one would you like to add?");

      final String lang = isTelugu ? 'te-IN' : (isHindi ? 'hi-IN' : 'en-IN');

      _updateState(_currentState.copyWith(
        state: VoiceCapsuleState.speaking,
        assistantReply: reply,
      ));

      unawaited(_assistantService.speak(reply, lang: lang, voice: 'aparna'));
      return;
    }

    final String reply = isTelugu
        ? 'నమస్తే! నేను అపర్ణని. మీరు కోరుకునే హోమ్‌స్టైల్ వంటిల్లు లేదా బిర్యానీ, థాలీ గురించి చెప్పండి.'
        : (isHindi
            ? 'नमस्ते! मैं अपर्णा हूँ। बताइये आज आप क्या खाना पसंद करेंगे?'
            : "Namaste! I'm Aparna. Tell me any kitchen name or favorite dish like Biryani or Thali to open it for you.");

    final String lang = isTelugu ? 'te-IN' : (isHindi ? 'hi-IN' : 'en-IN');

    _updateState(_currentState.copyWith(
      state: VoiceCapsuleState.speaking,
      assistantReply: reply,
    ));

    unawaited(_assistantService.speak(reply, lang: lang, voice: 'aparna'));
  }

  void dispose() {
    _isTurnStarting = false;
    _playbackSub?.cancel();
    _partialSub?.cancel();
    _finalSub?.cancel();
    _streamStateSub?.cancel();
    _errorSub?.cancel();
    unawaited(_streamService.cancelStreaming());
    _currentState = const VoiceActionState(
      isVisible: false,
      state: VoiceCapsuleState.idle,
    );
    if (!_stateController.isClosed) {
      _stateController.close();
    }
  }
}

class _DishMatchResult {
  final DishItem dish;
  final Kitchen kitchen;
  final int quantity;

  const _DishMatchResult({
    required this.dish,
    required this.kitchen,
    required this.quantity,
  });
}

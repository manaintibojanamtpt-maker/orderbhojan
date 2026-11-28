import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/routes/app_router.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../cart/domain/entities/cart_item.dart';
import '../../../cart/presentation/bloc/cart_bloc.dart';
import '../../../cart/presentation/bloc/cart_event.dart';
import '../../../kitchen/data/repositories/kitchen_repository.dart';
import '../../domain/models/assistant_intent.dart';
import '../../domain/services/assistant_intent_parser.dart';
import '../../services/voice_assistant_service.dart';
import '../../services/voice_stream_service.dart';
import 'assistant_cart_confirmation_card.dart';
import 'assistant_language_selector.dart';

class VoiceChatMessage {
  final String text;
  final bool isUser;
  final List<Map<String, dynamic>>? dishes;
  final AssistantCartProposal? proposal;
  final String? navigationRoute;
  final String? navigationLabel;

  VoiceChatMessage({
    required this.text,
    required this.isUser,
    this.dishes,
    this.proposal,
    this.navigationRoute,
    this.navigationLabel,
  });

  VoiceChatMessage copyWith({
    String? text,
    bool? isUser,
    List<Map<String, dynamic>>? dishes,
    AssistantCartProposal? proposal,
    String? navigationRoute,
    String? navigationLabel,
  }) {
    return VoiceChatMessage(
      text: text ?? this.text,
      isUser: isUser ?? this.isUser,
      dishes: dishes ?? this.dishes,
      proposal: proposal ?? this.proposal,
      navigationRoute: navigationRoute ?? this.navigationRoute,
      navigationLabel: navigationLabel ?? this.navigationLabel,
    );
  }
}

class VoiceAssistantSheet extends StatefulWidget {
  final String? kitchenId;
  final String? kitchenName;

  const VoiceAssistantSheet({super.key, this.kitchenId, this.kitchenName});

  static Future<void> show(
    BuildContext context, {
    String? kitchenId,
    String? kitchenName,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => VoiceAssistantSheet(
        kitchenId: kitchenId,
        kitchenName: kitchenName,
      ),
    );
  }

  @override
  State<VoiceAssistantSheet> createState() => _VoiceAssistantSheetState();
}

class _VoiceAssistantSheetState extends State<VoiceAssistantSheet>
    with SingleTickerProviderStateMixin {
  final VoiceAssistantService _service = VoiceAssistantService();
  final VoiceStreamService _streamService = VoiceStreamService();
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late AnimationController _pulseController;
  bool _isListening = false;
  bool _isLoading = false;
  String _liveInterimTranscript = '';
  String _selectedLanguage = 'unknown'; // 'unknown', 'te-IN', 'hi-IN', 'en-IN'
  StreamSubscription? _partialSub;
  StreamSubscription? _finalSub;
  StreamSubscription? _stateSub;
  StreamSubscription? _errorSub;
  List<String> _cachedKeyterms = [];

  final List<VoiceChatMessage> _messages = [
    VoiceChatMessage(
      text:
          "Namaste! I'm Aparna, your OrderBhojan conversational assistant. Speak naturally in Telugu, Hindi, or English — tell me what you'd like to eat or which kitchen you're looking for!",
      isUser: false,
    ),
  ];

  final List<String> _quickPrompts = [
    '2 Masala Dosa add cheyi',
    'Find biryani under 200',
    'Show pure veg nearby',
    'Show home kitchens near me',
    'What is my order status?',
  ];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _initStreamListeners();
    _loadRestaurantKeyterms();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _service.speak(
        "Namaste! I'm Aparna. What delicious meal would you like to order today?",
        lang: _selectedLanguage,
        voice: 'aparna',
      );
    });
  }

  void _initStreamListeners() {
    _partialSub = _streamService.partialTranscriptStream.listen((partial) {
      if (mounted) {
        setState(() {
          _liveInterimTranscript = partial;
        });
      }
    });

    _finalSub = _streamService.finalTranscriptStream.listen((finalText) {
      if (mounted) {
        setState(() {
          _liveInterimTranscript = '';
          _isListening = false;
        });
        if (finalText.trim().isNotEmpty) {
          _handleTranscribedSpeech(finalText.trim());
        }
      }
    });

    _stateSub = _streamService.stateStream.listen((streamState) {
      if (mounted) {
        setState(() {
          _isListening = streamState == VoiceStreamState.listening ||
              streamState == VoiceStreamState.connecting;
        });
        if (streamState == VoiceStreamState.permissionDenied) {
          _showPermissionDeniedDialog();
        }
      }
    });

    _errorSub = _streamService.errorStream.listen((errorMsg) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: BhojanColors.terracotta,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    });
  }

  Future<void> _loadRestaurantKeyterms() async {
    try {
      if (widget.kitchenId != null && widget.kitchenId!.isNotEmpty) {
        final repo = sl.isRegistered<KitchenRepository>()
            ? sl<KitchenRepository>()
            : KitchenRepository();
        final menu = await repo.getDishesForKitchen(widget.kitchenId!);
        final terms = <String>[];
        if (widget.kitchenName != null) terms.add(widget.kitchenName!);
        for (final item in menu.dishes) {
          terms.add(item.name);
        }
        if (mounted) {
          setState(() {
            _cachedKeyterms = terms.take(50).toList();
          });
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _textController.dispose();
    _scrollController.dispose();
    _partialSub?.cancel();
    _finalSub?.cancel();
    _stateSub?.cancel();
    _errorSub?.cancel();
    _streamService.stopStreaming();
    _service.stopSpeaking();
    super.dispose();
  }

  void _showPermissionDeniedDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Microphone Permission Needed'),
        content: const Text(
          'OrderBhojan Voice Assistant needs microphone access to listen to your voice orders in Telugu, Hindi, or English. You can also type your order below.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Use Keyboard'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _streamService.openAppSettings();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: BhojanColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  void _handleTranscribedSpeech(String transcript) {
    _sendMessage(transcript);
  }

  void _sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    _textController.clear();
    setState(() {
      _messages.add(VoiceChatMessage(text: trimmed, isUser: true));
      _isLoading = true;
      _isListening = false;
    });
    _scrollToBottom();

    // Call intent parser
    final response = AssistantIntentParser.parse(
      message: trimmed,
      preferredLanguage: _selectedLanguage,
      currentKitchenId: widget.kitchenId,
      currentKitchenName: widget.kitchenName,
    );

    String? navLabel;
    if (response.navigationRoute != null) {
      if (response.navigationRoute == '/orders') {
        navLabel = 'Track Live Order';
      } else if (response.navigationRoute == '/search') {
        navLabel = 'View Search Results';
      } else if (response.navigationRoute == '/kitchens') {
        navLabel = 'View Home Kitchens';
      } else if (response.navigationRoute == '/checkout') {
        navLabel = 'Proceed to Direct Checkout';
      }
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
        _messages.add(
          VoiceChatMessage(
            text: response.reply,
            isUser: false,
            proposal: response.cartProposal,
            navigationRoute: response.navigationRoute,
            navigationLabel: navLabel,
          ),
        );
      });
      _scrollToBottom();

      // Audio output via authentic Sarvam Bulbul Aparna TTS
      unawaited(_service.speak(
        response.reply,
        lang: response.language,
        voice: 'aparna',
      ));
    }
  }

  void _confirmProposal(int messageIndex, AssistantCartProposal proposal) {
    if (proposal.status != CartProposalStatus.pending) return;

    if (proposal.provider == 'direct') {
      final cartItem = CartItem(
        id: '${proposal.dishId}_voice_${DateTime.now().millisecondsSinceEpoch}',
        dishId: proposal.dishId,
        name: proposal.dishName,
        unitPrice: proposal.unitPrice,
        quantity: proposal.quantity,
        isVeg: proposal.isVeg,
        kitchenId: proposal.restaurantId,
        kitchenName: proposal.restaurantName,
      );
      context.read<CartBloc>().add(AddToCartRequested(cartItem));
    }

    final confirmedProposal =
        proposal.copyWith(status: CartProposalStatus.confirmed);
    final simNotice = proposal.isSimulated ? ' [SIMULATED]' : '';
    final confirmationText =
        'Confirmed! Added ${proposal.quantity}x ${proposal.dishName} from ${proposal.restaurantName}$simNotice to your cart.';

    setState(() {
      _messages[messageIndex] = _messages[messageIndex].copyWith(
        proposal: confirmedProposal,
      );
      _messages.add(VoiceChatMessage(
        text: confirmationText,
        isUser: false,
        navigationRoute: AppRoutes.cart,
        navigationLabel: 'View in Cart',
      ));
    });
    _scrollToBottom();

    _service.speak(
      confirmationText,
      lang: _selectedLanguage,
      voice: 'aparna',
    );
  }

  void _cancelProposal(int messageIndex, AssistantCartProposal proposal) {
    if (proposal.status != CartProposalStatus.pending) return;

    final cancelledProposal =
        proposal.copyWith(status: CartProposalStatus.cancelled);
    const cancellationText =
        'Proposal cancelled. Your cart remains unchanged. What else would you like?';

    setState(() {
      _messages[messageIndex] = _messages[messageIndex].copyWith(
        proposal: cancelledProposal,
      );
      _messages.add(VoiceChatMessage(
        text: cancellationText,
        isUser: false,
      ));
    });
    _scrollToBottom();

    _service.speak(
      cancellationText,
      lang: _selectedLanguage,
      voice: 'aparna',
    );
  }

  void _startMicInput() async {
    await _service.stopSpeaking();
    if (_streamService.state == VoiceStreamState.listening) {
      await _streamService.stopStreaming();
      return;
    }

    setState(() {
      _isLoading = true;
      _liveInterimTranscript = '';
    });

    final started = await _streamService.startStreaming(
      language: _selectedLanguage,
      keyterms: _cachedKeyterms,
    );

    if (started) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isListening = true;
        });
      }
    } else {
      // Cloud STT unavailable: fall back immediately to on-device SpeechRecognizer
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isListening = true;
        });
      }
      final spoken = await _service.listenFromMic(lang: _selectedLanguage);
      if (mounted) {
        setState(() => _isListening = false);
        if (spoken.trim().isNotEmpty) {
          _handleTranscribedSpeech(spoken.trim());
        }
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: BhojanColors.scaffoldBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Handle Bar
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: BhojanColors.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header Banner
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: BhojanColors.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.graphic_eq,
                      color: BhojanColors.goldAccent,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Aparna • OrderBhojan Voice Assistant',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: BhojanColors.onSurface,
                          ),
                        ),
                        Text(
                          'Multilingual Indic AI • Telugu • Hindi • English',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: BhojanColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close,
                        color: BhojanColors.onSurfaceVariant),
                    onPressed: () {
                      _service.stopSpeaking();
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
            ),

            // Language Selector Row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                children: [
                  const Text(
                    'Language:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: BhojanColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AssistantLanguageSelector(
                      selectedLanguage: _selectedLanguage,
                      onLanguageSelected: (code) {
                        setState(() => _selectedLanguage = code);
                      },
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 1, color: BhojanColors.outline),

            // Messages List
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length + (_isLoading ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _messages.length) {
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 16, right: 32),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: BhojanColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: BhojanColors.outline, width: 0.8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: BhojanColors.primary,
                              ),
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Aparna is thinking...',
                              style: TextStyle(
                                fontSize: 12,
                                color: BhojanColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  final msg = _messages[index];
                  return _buildMessageBubble(index, msg);
                },
              ),
            ),

            // Quick Prompts Rail
            Container(
              height: 40,
              margin: const EdgeInsets.symmetric(vertical: 4),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _quickPrompts.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final prompt = _quickPrompts[index];
                  return ActionChip(
                    label: Text(
                      prompt,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: BhojanColors.onSurface,
                      ),
                    ),
                    backgroundColor: BhojanColors.surface,
                    side: const BorderSide(
                        color: BhojanColors.outline, width: 0.8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    onPressed: () => _sendMessage(prompt),
                  );
                },
              ),
            ),

            // Bottom Mic & Input Area
            Container(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 8 + bottomInset),
              decoration: const BoxDecoration(
                color: BhojanColors.surface,
                border: Border(
                  top: BorderSide(color: BhojanColors.outline, width: 0.8),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      // Large Voice Mic Action Button
                      GestureDetector(
                        onTap: _startMicInput,
                        child: AnimatedBuilder(
                          animation: _pulseController,
                          builder: (context, child) {
                            return Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const LinearGradient(
                                  colors: [
                                    BhojanColors.terracotta,
                                    Color(0xFFC85A32),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: BhojanColors.terracotta.withValues(
                                      alpha: _isListening
                                          ? 0.5 + _pulseController.value * 0.3
                                          : 0.3,
                                    ),
                                    blurRadius: _isListening
                                        ? 16 + _pulseController.value * 8
                                        : 8,
                                    spreadRadius: _isListening
                                        ? 2 + _pulseController.value * 4
                                        : 0,
                                  ),
                                ],
                              ),
                              child: Icon(
                                _isListening ? Icons.graphic_eq : Icons.mic,
                                color: Colors.white,
                                size: 26,
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Text Field Fallback
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_liveInterimTranscript.isNotEmpty)
                              Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: BhojanColors.primaryContainer
                                      .withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: BhojanColors.primary
                                        .withValues(alpha: 0.3),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.graphic_eq,
                                        size: 14, color: BhojanColors.primary),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        _liveInterimTranscript,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          fontStyle: FontStyle.italic,
                                          color: BhojanColors.onSurface,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    InkWell(
                                      onTap: () =>
                                          _streamService.cancelStreaming(),
                                      child: const Icon(Icons.close,
                                          size: 14,
                                          color: BhojanColors.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                            Container(
                              decoration: BoxDecoration(
                                color: BhojanColors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                    color: BhojanColors.outline, width: 0.8),
                              ),
                              child: TextField(
                                controller: _textController,
                                onSubmitted: _sendMessage,
                                decoration: InputDecoration(
                                  hintText: _isListening
                                      ? 'Listening to you speak...'
                                      : 'Speak or type dishes in your language...',
                                  hintStyle: const TextStyle(
                                    fontSize: 13,
                                    color: BhojanColors.textMuted,
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  suffixIcon: IconButton(
                                    icon: const Icon(
                                      Icons.arrow_upward_rounded,
                                      color: BhojanColors.primary,
                                    ),
                                    onPressed: () =>
                                        _sendMessage(_textController.text),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isListening
                        ? 'Listening to your microphone... Speak naturally now'
                        : 'Tap the mic or select a prompt to explore and order',
                    style: const TextStyle(
                      fontSize: 11,
                      color: BhojanColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(int index, VoiceChatMessage msg) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: BhojanColors.primary,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(4),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
            boxShadow: BhojanDimens.cardShadow,
          ),
          child: Text(
            msg.text,
            style: const TextStyle(
              fontSize: 14,
              color: Colors.white,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16, right: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  radius: 12,
                  backgroundColor: BhojanColors.primaryContainer,
                  child: Icon(Icons.auto_awesome,
                      size: 14, color: BhojanColors.primaryDark),
                ),
                const SizedBox(width: 8),
                const Text(
                  'OrderBhojan AI • Aparna',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: BhojanColors.primaryDark,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.volume_up, size: 18),
                  color: BhojanColors.primary,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Replay audio',
                  onPressed: () {
                    _service.speak(
                      msg.text,
                      lang: _selectedLanguage,
                      voice: 'aparna',
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: BhojanColors.surface,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                ),
                border: Border.all(color: BhojanColors.outline, width: 0.8),
                boxShadow: BhojanDimens.cardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    msg.text,
                    style: const TextStyle(
                      fontSize: 14,
                      color: BhojanColors.onSurface,
                      height: 1.35,
                    ),
                  ),

                  // Strict Cart Confirmation Card
                  if (msg.proposal != null) ...[
                    const SizedBox(height: 10),
                    AssistantCartConfirmationCard(
                      proposal: msg.proposal!,
                      onConfirm: () => _confirmProposal(index, msg.proposal!),
                      onCancel: () => _cancelProposal(index, msg.proposal!),
                    ),
                  ],

                  // Navigation Action Link (if applicable)
                  if (msg.navigationRoute != null &&
                      msg.navigationLabel != null) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                        label: Text(
                          msg.navigationLabel!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: BhojanColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: () {
                          Navigator.pop(context);
                          context.go(msg.navigationRoute!);
                        },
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
}

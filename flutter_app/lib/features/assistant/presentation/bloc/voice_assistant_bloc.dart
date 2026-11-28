import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../domain/models/assistant_intent.dart';
import '../../domain/services/assistant_intent_parser.dart';
import '../../services/voice_assistant_service.dart';
import '../../services/voice_stream_service.dart';
import '../../../cart/domain/entities/cart_item.dart';
import '../../../cart/presentation/bloc/cart_bloc.dart';
import '../../../cart/presentation/bloc/cart_event.dart';
import 'voice_assistant_event.dart';
import 'voice_assistant_state.dart';

class VoiceAssistantBloc
    extends Bloc<VoiceAssistantEvent, VoiceAssistantState> {
  final VoiceAssistantService _assistantService;
  final VoiceStreamService _streamService;
  final CartBloc _directCartBloc;

  StreamSubscription? _partialSub;
  StreamSubscription? _finalSub;
  StreamSubscription? _stateSub;
  StreamSubscription? _errorSub;
  StreamSubscription? _playbackSub;

  VoiceAssistantBloc({
    VoiceAssistantService? assistantService,
    VoiceStreamService? streamService,
    required CartBloc directCartBloc,
  })  : _assistantService = assistantService ?? VoiceAssistantService(),
        _streamService = streamService ?? VoiceStreamService(),
        _directCartBloc = directCartBloc,
        super(VoiceAssistantState(
          messages: [
            VoiceChatMessageModel(
              id: 'init_welcome',
              text:
                  "Namaste! I'm Aparna, your OrderBhojan voice assistant. Speak naturally in Telugu, Hindi, or English — ask for dishes or home kitchens!",
              isUser: false,
              timestamp: DateTime.now(),
            ),
          ],
        )) {
    _initListeners();

    on<StartListeningEvent>(_onStartListening);
    on<StopListeningEvent>(_onStopListening);
    on<PartialTranscriptionReceivedEvent>(_onPartialTranscription);
    on<FinalTranscriptionReceivedEvent>(_onFinalTranscription);
    on<SubmitTextQueryEvent>(_onSubmitTextQuery);
    on<ChangeLanguageEvent>(_onChangeLanguage);
    on<ConfirmCartProposalEvent>(_onConfirmCartProposal);
    on<CancelCartProposalEvent>(_onCancelCartProposal);
    on<ToggleAudioPlaybackEvent>(_onToggleAudioPlayback);
    on<DismissAssistantEvent>(_onDismissAssistant);
    on<PlaybackStateChangedEvent>((event, emit) {
      emit(state.copyWith(isPlayingAudio: event.isPlaying));
    });
  }

  void _initListeners() {
    _partialSub = _streamService.partialTranscriptStream.listen((partial) {
      add(PartialTranscriptionReceivedEvent(partial));
    });

    _finalSub = _streamService.finalTranscriptStream.listen((finalText) {
      if (finalText.trim().isNotEmpty) {
        add(FinalTranscriptionReceivedEvent(finalText.trim()));
      }
    });

    _playbackSub = _assistantService.isPlayingStream.listen((isPlaying) {
      add(PlaybackStateChangedEvent(isPlaying));
    });
  }

  Future<void> _onStartListening(
    StartListeningEvent event,
    Emitter<VoiceAssistantState> emit,
  ) async {
    await _assistantService.stopSpeaking();

    final hasPerm = await _streamService.checkMicrophonePermission();
    if (!hasPerm) {
      final granted = await _streamService.requestMicrophonePermission();
      if (!granted) {
        emit(state.copyWith(
          permissionDenied: true,
          errorMessage: 'Microphone permission required for voice interaction',
        ));
        return;
      }
    }

    final lang = event.language ?? state.selectedLanguage;
    emit(state.copyWith(
      isListening: true,
      livePartialTranscript: '',
      clearErrorMessage: true,
      selectedLanguage: lang,
    ));

    final started = await _streamService.startStreaming(
      language: lang,
      keyterms: event.keyterms,
    );

    if (!started) {
      final msg = _streamService.lastErrorMessage ??
          'Could not connect to Sarvam Voice Gateway';
      emit(state.copyWith(
        isListening: false,
        errorMessage: msg,
      ));
    }
  }

  Future<void> _onStopListening(
    StopListeningEvent event,
    Emitter<VoiceAssistantState> emit,
  ) async {
    await _streamService.stopStreaming();
    emit(state.copyWith(isListening: false));
  }

  void _onPartialTranscription(
    PartialTranscriptionReceivedEvent event,
    Emitter<VoiceAssistantState> emit,
  ) {
    emit(state.copyWith(livePartialTranscript: event.partial));
  }

  Future<void> _onFinalTranscription(
    FinalTranscriptionReceivedEvent event,
    Emitter<VoiceAssistantState> emit,
  ) async {
    final transcript = event.transcript.trim();
    if (transcript.isEmpty) return;

    await _processUserTurn(transcript, emit);
  }

  Future<void> _onSubmitTextQuery(
    SubmitTextQueryEvent event,
    Emitter<VoiceAssistantState> emit,
  ) async {
    final query = event.query.trim();
    if (query.isEmpty) return;

    await _processUserTurn(query, emit);
  }

  Future<void> _processUserTurn(
    String input,
    Emitter<VoiceAssistantState> emit,
  ) async {
    emit(state.copyWith(
      isListening: false,
      isProcessing: true,
      livePartialTranscript: '',
      lastFinalTranscript: input,
      clearErrorMessage: true,
    ));

    final userMsg = VoiceChatMessageModel(
      id: 'msg_user_${DateTime.now().millisecondsSinceEpoch}',
      text: input,
      isUser: true,
      language: state.selectedLanguage,
      timestamp: DateTime.now(),
    );

    final updatedMessages = List<VoiceChatMessageModel>.from(state.messages)
      ..add(userMsg);

    // Call intent parser
    final response = AssistantIntentParser.parse(
      message: input,
      preferredLanguage: state.selectedLanguage,
    );

    final assistantMsg = VoiceChatMessageModel(
      id: 'msg_bot_${DateTime.now().millisecondsSinceEpoch}',
      text: response.reply,
      isUser: false,
      language: response.language,
      cartProposal: response.cartProposal,
      responseData: response,
      timestamp: DateTime.now(),
    );

    updatedMessages.add(assistantMsg);

    emit(state.copyWith(
      isProcessing: false,
      messages: updatedMessages,
      activeProposal: response.cartProposal,
      navigationRoute: response.navigationRoute,
    ));

    // Speak reply using Sarvam Bulbul Aparna TTS
    await _assistantService.speakWithSarvam(
      response.reply,
      lang: response.language,
      voice: 'aparna',
    );
  }

  void _onChangeLanguage(
    ChangeLanguageEvent event,
    Emitter<VoiceAssistantState> emit,
  ) {
    emit(state.copyWith(selectedLanguage: event.languageCode));
  }

  Future<void> _onConfirmCartProposal(
    ConfirmCartProposalEvent event,
    Emitter<VoiceAssistantState> emit,
  ) async {
    final proposal = event.proposal;

    if (proposal.provider == 'direct') {
      // Direct BhojanOS Kitchen Cart Mutation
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
      _directCartBloc.add(AddToCartRequested(cartItem));
    }

    final confirmedProposal =
        proposal.copyWith(status: CartProposalStatus.confirmed);

    final simNotice = proposal.isSimulated ? ' [SIMULATED]' : '';
    final confirmationText =
        'Added ${proposal.quantity}x ${proposal.dishName} from ${proposal.restaurantName}$simNotice to your cart! You can view it in your Cart anytime.';

    final confirmMsg = VoiceChatMessageModel(
      id: 'msg_confirm_${DateTime.now().millisecondsSinceEpoch}',
      text: confirmationText,
      isUser: false,
      language: state.selectedLanguage,
      cartProposal: confirmedProposal,
      timestamp: DateTime.now(),
    );

    final updatedMessages = List<VoiceChatMessageModel>.from(state.messages)
      ..add(confirmMsg);

    emit(state.copyWith(
      messages: updatedMessages,
      clearActiveProposal: true,
    ));

    await _assistantService.speakWithSarvam(
      confirmationText,
      lang: state.selectedLanguage,
      voice: 'aparna',
    );
  }

  Future<void> _onCancelCartProposal(
    CancelCartProposalEvent event,
    Emitter<VoiceAssistantState> emit,
  ) async {
    final proposal = event.proposal;
    final cancelledProposal =
        proposal.copyWith(status: CartProposalStatus.cancelled);

    const cancellationText =
        'Proposal cancelled. Your cart remains unchanged. What else can I help you with?';

    final cancelMsg = VoiceChatMessageModel(
      id: 'msg_cancel_${DateTime.now().millisecondsSinceEpoch}',
      text: cancellationText,
      isUser: false,
      language: state.selectedLanguage,
      cartProposal: cancelledProposal,
      timestamp: DateTime.now(),
    );

    final updatedMessages = List<VoiceChatMessageModel>.from(state.messages)
      ..add(cancelMsg);

    emit(state.copyWith(
      messages: updatedMessages,
      clearActiveProposal: true,
    ));

    await _assistantService.speakWithSarvam(
      cancellationText,
      lang: state.selectedLanguage,
      voice: 'aparna',
    );
  }

  Future<void> _onToggleAudioPlayback(
    ToggleAudioPlaybackEvent event,
    Emitter<VoiceAssistantState> emit,
  ) async {
    if (state.isPlayingAudio) {
      await _assistantService.stopSpeaking();
      emit(state.copyWith(isPlayingAudio: false));
    } else {
      emit(state.copyWith(isPlayingAudio: true));
      await _assistantService.speakWithSarvam(
        event.text,
        lang: state.selectedLanguage,
        voice: 'aparna',
      );
    }
  }

  void _onDismissAssistant(
    DismissAssistantEvent event,
    Emitter<VoiceAssistantState> emit,
  ) {
    _assistantService.stopSpeaking();
    _streamService.stopStreaming();
    emit(state.copyWith(
      isListening: false,
      clearActiveProposal: true,
      clearErrorMessage: true,
      clearNavigationRoute: true,
    ));
  }

  @override
  Future<void> close() {
    _partialSub?.cancel();
    _finalSub?.cancel();
    _stateSub?.cancel();
    _errorSub?.cancel();
    _playbackSub?.cancel();
    return super.close();
  }
}

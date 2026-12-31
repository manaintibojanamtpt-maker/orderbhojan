import 'package:equatable/equatable.dart';
import '../../domain/models/assistant_intent.dart';

class VoiceChatMessageModel extends Equatable {
  final String id;
  final String text;
  final bool isUser;
  final String language;
  final AssistantCartProposal? cartProposal;
  final AssistantResponse? responseData;
  final DateTime timestamp;

  const VoiceChatMessageModel({
    required this.id,
    required this.text,
    required this.isUser,
    this.language = 'unknown',
    this.cartProposal,
    this.responseData,
    required this.timestamp,
  });

  @override
  List<Object?> get props => [id, text, isUser, language, cartProposal, responseData, timestamp];
}

class VoiceAssistantState extends Equatable {
  final String selectedLanguage; // 'unknown', 'te-IN', 'hi-IN', 'en-IN'
  final bool isListening;
  final bool isProcessing;
  final bool isPlayingAudio;
  final String livePartialTranscript;
  final String lastFinalTranscript;
  final List<VoiceChatMessageModel> messages;
  final AssistantCartProposal? activeProposal;
  final bool permissionDenied;
  final String? errorMessage;
  final String? navigationRoute;

  const VoiceAssistantState({
    this.selectedLanguage = 'unknown',
    this.isListening = false,
    this.isProcessing = false,
    this.isPlayingAudio = false,
    this.livePartialTranscript = '',
    this.lastFinalTranscript = '',
    this.messages = const [],
    this.activeProposal,
    this.permissionDenied = false,
    this.errorMessage,
    this.navigationRoute,
  });

  VoiceAssistantState copyWith({
    String? selectedLanguage,
    bool? isListening,
    bool? isProcessing,
    bool? isPlayingAudio,
    String? livePartialTranscript,
    String? lastFinalTranscript,
    List<VoiceChatMessageModel>? messages,
    AssistantCartProposal? activeProposal,
    bool clearActiveProposal = false,
    bool? permissionDenied,
    String? errorMessage,
    bool clearErrorMessage = false,
    String? navigationRoute,
    bool clearNavigationRoute = false,
  }) {
    return VoiceAssistantState(
      selectedLanguage: selectedLanguage ?? this.selectedLanguage,
      isListening: isListening ?? this.isListening,
      isProcessing: isProcessing ?? this.isProcessing,
      isPlayingAudio: isPlayingAudio ?? this.isPlayingAudio,
      livePartialTranscript:
          livePartialTranscript ?? this.livePartialTranscript,
      lastFinalTranscript: lastFinalTranscript ?? this.lastFinalTranscript,
      messages: messages ?? this.messages,
      activeProposal:
          clearActiveProposal ? null : (activeProposal ?? this.activeProposal),
      permissionDenied: permissionDenied ?? this.permissionDenied,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      navigationRoute:
          clearNavigationRoute ? null : (navigationRoute ?? this.navigationRoute),
    );
  }

  @override
  List<Object?> get props => [
        selectedLanguage,
        isListening,
        isProcessing,
        isPlayingAudio,
        livePartialTranscript,
        lastFinalTranscript,
        messages,
        activeProposal,
        permissionDenied,
        errorMessage,
        navigationRoute,
      ];
}

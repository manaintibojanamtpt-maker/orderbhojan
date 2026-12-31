import 'package:equatable/equatable.dart';
import '../../domain/models/assistant_intent.dart';

abstract class VoiceAssistantEvent extends Equatable {
  const VoiceAssistantEvent();

  @override
  List<Object?> get props => [];
}

class StartListeningEvent extends VoiceAssistantEvent {
  final String? language;
  final List<String> keyterms;

  const StartListeningEvent({this.language, this.keyterms = const []});

  @override
  List<Object?> get props => [language, keyterms];
}

class StopListeningEvent extends VoiceAssistantEvent {
  const StopListeningEvent();
}

class PartialTranscriptionReceivedEvent extends VoiceAssistantEvent {
  final String partial;

  const PartialTranscriptionReceivedEvent(this.partial);

  @override
  List<Object?> get props => [partial];
}

class FinalTranscriptionReceivedEvent extends VoiceAssistantEvent {
  final String transcript;

  const FinalTranscriptionReceivedEvent(this.transcript);

  @override
  List<Object?> get props => [transcript];
}

class SubmitTextQueryEvent extends VoiceAssistantEvent {
  final String query;

  const SubmitTextQueryEvent(this.query);

  @override
  List<Object?> get props => [query];
}

class ChangeLanguageEvent extends VoiceAssistantEvent {
  final String languageCode; // 'unknown', 'te-IN', 'hi-IN', 'en-IN'

  const ChangeLanguageEvent(this.languageCode);

  @override
  List<Object?> get props => [languageCode];
}

class ConfirmCartProposalEvent extends VoiceAssistantEvent {
  final AssistantCartProposal proposal;

  const ConfirmCartProposalEvent(this.proposal);

  @override
  List<Object?> get props => [proposal];
}

class CancelCartProposalEvent extends VoiceAssistantEvent {
  final AssistantCartProposal proposal;

  const CancelCartProposalEvent(this.proposal);

  @override
  List<Object?> get props => [proposal];
}

class ToggleAudioPlaybackEvent extends VoiceAssistantEvent {
  final String text;

  const ToggleAudioPlaybackEvent(this.text);

  @override
  List<Object?> get props => [text];
}

class DismissAssistantEvent extends VoiceAssistantEvent {
  const DismissAssistantEvent();
}

class PlaybackStateChangedEvent extends VoiceAssistantEvent {
  final bool isPlaying;

  const PlaybackStateChangedEvent(this.isPlaying);

  @override
  List<Object?> get props => [isPlaying];
}

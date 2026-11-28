import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderbhojan/features/assistant/domain/models/assistant_intent.dart';
import 'package:orderbhojan/features/assistant/presentation/bloc/voice_assistant_bloc.dart';
import 'package:orderbhojan/features/assistant/presentation/bloc/voice_assistant_event.dart';
import 'package:orderbhojan/features/assistant/presentation/bloc/voice_assistant_state.dart';
import 'package:orderbhojan/features/assistant/services/voice_assistant_service.dart';
import 'package:orderbhojan/features/assistant/services/voice_stream_service.dart';
import 'package:orderbhojan/features/cart/presentation/bloc/cart_bloc.dart';

class _MockVoiceAssistantService extends VoiceAssistantService {
  final _controller = StreamController<bool>.broadcast();
  @override
  Stream<bool> get isPlayingStream => _controller.stream;

  @override
  Future<bool> speakWithSarvam(
    String text, {
    String? lang,
    String? voice,
  }) async {
    return true;
  }

  @override
  Future<void> speak(String text, {String? lang, String? voice}) async {}

  @override
  Future<void> stopSpeaking() async {}
}

class _MockVoiceStreamService extends VoiceStreamService {
  final _partialController = StreamController<String>.broadcast();
  final _finalController = StreamController<String>.broadcast();

  @override
  Stream<String> get partialTranscriptStream => _partialController.stream;

  @override
  Stream<String> get finalTranscriptStream => _finalController.stream;

  @override
  Future<bool> startStreaming({
    String? language = 'unknown',
    List<String>? keyterms,
  }) async {
    return true;
  }

  @override
  Future<void> stopStreaming() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VoiceAssistantBloc Unit Tests (Milestone 6.6)', () {
    late CartBloc directCartBloc;
    late _MockVoiceAssistantService mockAssistantService;
    late _MockVoiceStreamService mockStreamService;
    late VoiceAssistantBloc voiceBloc;

    setUp(() {
      directCartBloc = CartBloc();
      mockAssistantService = _MockVoiceAssistantService();
      mockStreamService = _MockVoiceStreamService();
      voiceBloc = VoiceAssistantBloc(
        assistantService: mockAssistantService,
        streamService: mockStreamService,
        directCartBloc: directCartBloc,
      );
    });

    tearDown(() {
      voiceBloc.close();
      directCartBloc.close();
    });

    test('1. Initial state has welcome message and default language', () {
      expect(voiceBloc.state.messages.isNotEmpty, isTrue);
      expect(voiceBloc.state.messages.first.isUser, isFalse);
      expect(voiceBloc.state.selectedLanguage, 'unknown');
      expect(voiceBloc.state.activeProposal, isNull);
      expect(voiceBloc.state.isListening, isFalse);
    });

    test('2. Language change event updates state correctly', () async {
      voiceBloc.add(const ChangeLanguageEvent('te-IN'));
      await expectLater(
        voiceBloc.stream,
        emits(predicate<VoiceAssistantState>((s) => s.selectedLanguage == 'te-IN')),
      );

      voiceBloc.add(const ChangeLanguageEvent('hi-IN'));
      await expectLater(
        voiceBloc.stream,
        emits(predicate<VoiceAssistantState>((s) => s.selectedLanguage == 'hi-IN')),
      );
    });

    test('3. Submitting text query creates assistant response', () async {
      voiceBloc.add(const SubmitTextQueryEvent('Show home kitchens near me'));
      await expectLater(
        voiceBloc.stream,
        emitsThrough(
          predicate<VoiceAssistantState>((s) {
            return s.messages.any((m) => m.isUser && m.text == 'Show home kitchens near me') &&
                s.messages.any((m) => !m.isUser && m.text.contains('home kitchens'));
          }),
        ),
      );
    });

    test('4. Cart proposal safety: cancel proposal does not mutate any cart', () async {
      voiceBloc.add(const SubmitTextQueryEvent('Add two masala dosas'));
      await expectLater(
        voiceBloc.stream,
        emitsThrough(
          predicate<VoiceAssistantState>((s) => s.activeProposal != null),
        ),
      );

      final proposal = voiceBloc.state.activeProposal!;
      expect(proposal.status, CartProposalStatus.pending);
      expect(directCartBloc.state.isEmpty, isTrue);

      voiceBloc.add(CancelCartProposalEvent(proposal));
      await expectLater(
        voiceBloc.stream,
        emitsThrough(
          predicate<VoiceAssistantState>((s) => s.activeProposal == null),
        ),
      );

      expect(directCartBloc.state.isEmpty, isTrue);
    });

    test('5. Cart proposal confirmation: Direct cart mutation with explicit confirmation', () async {
      voiceBloc.add(const SubmitTextQueryEvent('Add two masala dosas'));
      await expectLater(
        voiceBloc.stream,
        emitsThrough(
          predicate<VoiceAssistantState>((s) => s.activeProposal != null),
        ),
      );

      final proposal = voiceBloc.state.activeProposal!;
      voiceBloc.add(ConfirmCartProposalEvent(proposal));
      await expectLater(
        voiceBloc.stream,
        emitsThrough(
          predicate<VoiceAssistantState>((s) => s.activeProposal == null),
        ),
      );

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(directCartBloc.state.itemCount, 2);
      expect(directCartBloc.state.items.first.name, 'Masala Dosa');
    });

    test('6. Dismiss assistant resets state', () async {
      voiceBloc.add(const DismissAssistantEvent());
      await expectLater(
        voiceBloc.stream,
        emits(predicate<VoiceAssistantState>((s) => !s.isListening && s.activeProposal == null)),
      );
    });
  });
}

import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:mocktail/mocktail.dart';
import 'package:orderbhojan/core/config/environment_config.dart';
import 'package:orderbhojan/features/assistant/services/livekit_voice_service.dart';
import 'package:orderbhojan/features/assistant/services/voice_action_coordinator.dart';
import 'package:orderbhojan/features/assistant/services/voice_assistant_service.dart';
import 'package:orderbhojan/features/assistant/services/voice_stream_service.dart';
import 'package:orderbhojan/features/kitchen/data/repositories/kitchen_repository.dart';
import 'package:orderbhojan/features/kitchen/domain/entities/kitchen.dart';

class MockRoom extends Mock implements lk.Room {}

class MockLocalParticipant extends Mock implements lk.LocalParticipant {}

class FakeEventsListener extends Fake
    implements lk.EventsListener<lk.RoomEvent> {
  final _controller = StreamController<lk.RoomEvent>.broadcast();

  void emit(lk.RoomEvent event) => _controller.add(event);

  @override
  lk.CancelListenFunc on<E>(
    FutureOr<void> Function(E) callback, {
    bool Function(E)? filter,
  }) {
    final sub = _controller.stream
        .where((e) => e is E && (filter == null || filter(e as E)))
        .listen((e) => callback(e as E));
    return () => sub.cancel();
  }

  @override
  Future<bool> dispose() async {
    await _controller.close();
    return true;
  }
}

class MockKitchenRepository extends Mock implements KitchenRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('LiveKitVoiceService emits permissionDenied when mic permission is denied',
      () async {
    final service = LiveKitVoiceService(
      checkPermissionOverride: () async => false,
      requestPermissionOverride: () async => false,
    );

    final states = <LiveKitVoiceState>[];
    final sub = service.stateStream.listen(states.add);

    final started = await service.startSession(tenantId: 'inti-pune');
    await Future<void>.delayed(Duration.zero);

    expect(started, isFalse);
    expect(states, contains(LiveKitVoiceState.permissionDenied));
    expect(service.lastErrorMessage, contains('Microphone permission'));

    await sub.cancel();
    await service.dispose();
  });

  test(
      'LiveKitVoiceService connects, handles reconnect/disconnect, prevents overlapping sessions, and cleans up',
      () async {
    final rooms = <MockRoom>[];
    final listeners = <FakeEventsListener>[];

    final service = LiveKitVoiceService(
      checkPermissionOverride: () async => true,
      tokenFetcher: ({tenantId, preferredLanguage = 'unknown'}) async =>
          const LiveKitTokenBundle(
        url: 'wss://test.livekit.cloud',
        token: 'jwt-token',
        roomName: 'obv_test_room',
        identity: 'cust_test_1',
        expiresAt: 9999999999,
      ),
      roomFactory: () {
        final room = MockRoom();
        final local = MockLocalParticipant();
        final listener = FakeEventsListener();
        rooms.add(room);
        listeners.add(listener);

        when(() => room.localParticipant).thenReturn(local);
        when(() => room.createListener()).thenReturn(listener);
        when(() => room.connect(any(), any())).thenAnswer((_) async {});
        when(() => room.disconnect()).thenAnswer((_) async {});
        when(() => room.dispose()).thenAnswer((_) async => true);
        when(() => local.setMicrophoneEnabled(any()))
            .thenAnswer((_) async => null);
        when(() => local.identity).thenReturn('cust_test_1');
        return room;
      },
    );

    expect(await service.startSession(tenantId: 'inti-pune'), isTrue);
    expect(service.state, LiveKitVoiceState.listening);
    expect(service.activeRoomName, 'obv_test_room');
    verify(() => rooms.first.connect('wss://test.livekit.cloud', 'jwt-token'))
        .called(1);

    // Network reconnect -> listening
    listeners.first.emit(const lk.RoomReconnectingEvent());
    await Future<void>.delayed(Duration.zero);
    expect(service.state, LiveKitVoiceState.reconnecting);

    listeners.first.emit(const lk.RoomReconnectedEvent());
    await Future<void>.delayed(Duration.zero);
    expect(service.state, LiveKitVoiceState.listening);

    // Starting a second session cleans up the first room cleanly (no overlap)
    expect(await service.startSession(tenantId: 'inti-pune'), isTrue);
    verify(() => rooms.first.disconnect()).called(1);
    verify(() => rooms.first.dispose()).called(1);

    // Network disconnect -> error state
    listeners.last
        .emit(lk.RoomDisconnectedEvent(reason: lk.DisconnectReason.unknown));
    await Future<void>.delayed(Duration.zero);
    expect(service.state, LiveKitVoiceState.error);

    // Closing assistant cleans up active room & returns to idle
    await service.endSession();
    expect(service.state, LiveKitVoiceState.idle);
    expect(service.activeRoomName, isNull);
    verify(() => rooms.last.disconnect()).called(1);
    verify(() => rooms.last.dispose()).called(1);

    await service.dispose();
  });

  test('VoiceAssistantService suppresses native Android TTS fallback in LiveKit mode',
      () async {
    expect(EnvironmentConfig.useLiveKitVoice, isTrue);

    final platformCalls = <String>[];
    const channel = MethodChannel('com.bhojanos.customer/platform');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      platformCalls.add(call.method);
      return true;
    });

    final assistant = VoiceAssistantService();
    final sources = <VoiceOutputSource>[];
    final sub = assistant.outputSourceStream.listen(sources.add);
    await assistant.speak('Testing no native TTS fallback', lang: 'en-IN');
    await Future<void>.delayed(Duration.zero);

    expect(platformCalls, isNot(contains('speak')));
    expect(sources, contains(VoiceOutputSource.voiceError));
    await sub.cancel();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('VoiceActionCoordinator never invokes Google SpeechRecognizer fallback in LiveKit mode',
      () async {
    final platformCalls = <String>[];
    const channel = MethodChannel('com.bhojanos.customer/platform');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      platformCalls.add(call.method);
      return false;
    });

    final lkService = LiveKitVoiceService(
      checkPermissionOverride: () async => false,
      requestPermissionOverride: () async => false,
    );
    final coordinator = VoiceActionCoordinator.forTesting(
      streamService: VoiceStreamService(),
      assistantService: VoiceAssistantService(),
      kitchenRepository: MockKitchenRepository(),
      liveKitService: lkService,
    );

    await coordinator.startVoiceSession(kitchenId: 'inti-pune');
    await Future<void>.delayed(Duration.zero);

    expect(platformCalls, isNot(contains('startListening')));
    expect(platformCalls, isNot(contains('isSpeechRecognitionAvailable')));
    expect(coordinator.currentState.state, VoiceCapsuleState.error);

    await lkService.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('VoiceActionCoordinator Welcome & Tenant Resolution Regression Tests', () {
    LiveKitVoiceService buildMockLiveKitService({
      required List<({String? tenantId, String preferredLanguage})> tokenCalls,
      required List<MockRoom> createdRooms,
    }) {
      var roomCounter = 0;
      return LiveKitVoiceService(
        checkPermissionOverride: () async => true,
        tokenFetcher: ({tenantId, preferredLanguage = 'unknown'}) async {
          tokenCalls.add(
              (tenantId: tenantId, preferredLanguage: preferredLanguage));
          roomCounter += 1;
          return LiveKitTokenBundle(
            url: 'wss://test.livekit.cloud',
            token: 'jwt-$roomCounter',
            roomName: 'obv_room_$roomCounter',
            identity: 'cust_test_$roomCounter',
            expiresAt: 9999999999,
          );
        },
        roomFactory: () {
          final room = MockRoom();
          final local = MockLocalParticipant();
          final listener = FakeEventsListener();
          createdRooms.add(room);

          when(() => room.localParticipant).thenReturn(local);
          when(() => room.createListener()).thenReturn(listener);
          when(() => room.connect(any(), any())).thenAnswer((_) async {});
          when(() => room.disconnect()).thenAnswer((_) async {});
          when(() => room.dispose()).thenAnswer((_) async => true);
          when(() => local.setMicrophoneEnabled(any()))
              .thenAnswer((_) async => null);
          when(() => local.identity).thenReturn('cust_test_1');
          return room;
        },
      );
    }

    test('1. Home screen with no restaurant shows warm greeting in idle state without token request',
        () async {
      final tokenCalls = <({String? tenantId, String preferredLanguage})>[];
      final rooms = <MockRoom>[];
      final lkService = buildMockLiveKitService(
        tokenCalls: tokenCalls,
        createdRooms: rooms,
      );

      final coordinator = VoiceActionCoordinator.forTesting(
        streamService: VoiceStreamService(),
        assistantService: VoiceAssistantService(),
        kitchenRepository: MockKitchenRepository(),
        liveKitService: lkService,
        currentPathProvider: () => '/',
        preferredLanguageProvider: () => 'English',
      );

      await coordinator.startVoiceSession();
      await Future<void>.delayed(Duration.zero);

      expect(coordinator.currentState.isVisible, isTrue);
      expect(coordinator.currentState.state, VoiceCapsuleState.idle);
      expect(coordinator.currentState.errorMessage, isNull);
      expect(coordinator.currentState.assistantReply, contains('Hi! How can I help you?'));
      expect(coordinator.currentState.activeKitchenId, isNull);
      expect(tokenCalls, isEmpty);

      await lkService.dispose();
    });

    test('2. Restaurant details route resolves slug and preserves Telugu language',
        () async {
      final tokenCalls = <({String? tenantId, String preferredLanguage})>[];
      final rooms = <MockRoom>[];
      final lkService = buildMockLiveKitService(
        tokenCalls: tokenCalls,
        createdRooms: rooms,
      );

      final coordinator = VoiceActionCoordinator.forTesting(
        streamService: VoiceStreamService(),
        assistantService: VoiceAssistantService(),
        kitchenRepository: MockKitchenRepository(),
        liveKitService: lkService,
        currentPathProvider: () => '/restaurant/mana-inti',
        preferredLanguageProvider: () => 'Telugu',
      );

      await coordinator.startVoiceSession();
      await Future<void>.delayed(Duration.zero);

      expect(coordinator.currentState.isVisible, isTrue);
      expect(coordinator.currentState.state, VoiceCapsuleState.listening);
      expect(coordinator.currentState.activeKitchenId, 'mana-inti');
      expect(coordinator.currentState.assistantReply, contains('నమస్కారం'));
      expect(tokenCalls.length, 1);
      expect(tokenCalls.first.tenantId, 'mana-inti');
      expect(tokenCalls.first.preferredLanguage, 'te-IN');

      await coordinator.endSession();
      await lkService.dispose();
    });

    test('3 & 4. Selected restaurant, switching restaurants, and returning home prevent cross-tenant sessions',
        () async {
      final tokenCalls = <({String? tenantId, String preferredLanguage})>[];
      final rooms = <MockRoom>[];
      var currentPath = '/restaurant/kitchen-a';
      final lkService = buildMockLiveKitService(
        tokenCalls: tokenCalls,
        createdRooms: rooms,
      );

      final coordinator = VoiceActionCoordinator.forTesting(
        streamService: VoiceStreamService(),
        assistantService: VoiceAssistantService(),
        kitchenRepository: MockKitchenRepository(),
        liveKitService: lkService,
        currentPathProvider: () => currentPath,
        preferredLanguageProvider: () => 'English',
      );

      // Select kitchen-a
      await coordinator.startVoiceSession(
        kitchenId: 'kitchen-a',
        kitchenName: 'Kitchen A',
      );
      await Future<void>.delayed(Duration.zero);
      expect(tokenCalls.last.tenantId, 'kitchen-a');
      expect(rooms.length, 1);

      // Navigate to kitchen-b and open assistant -> disconnects kitchen-a first
      currentPath = '/restaurant/kitchen-b';
      await coordinator.startVoiceSession();
      await Future<void>.delayed(Duration.zero);
      verify(() => rooms.first.disconnect()).called(1);
      expect(tokenCalls.last.tenantId, 'kitchen-b');
      expect(coordinator.currentState.activeKitchenId, 'kitchen-b');

      // Navigate back to Home -> disconnects kitchen-b, shows warm idle greeting, no token call
      currentPath = '/';
      await coordinator.startVoiceSession();
      await Future<void>.delayed(Duration.zero);
      verify(() => rooms.last.disconnect()).called(1);
      expect(coordinator.currentState.state, VoiceCapsuleState.idle);
      expect(coordinator.currentState.activeKitchenId, isNull);
      expect(tokenCalls.length, 2);

      await lkService.dispose();
    });

    test('5 & 6. Reopening after disconnect reconnects cleanly with no duplicate local TTS greeting',
        () async {
      final platformCalls = <String>[];
      const channel = MethodChannel('com.bhojanos.customer/platform');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        platformCalls.add(call.method);
        return true;
      });

      final tokenCalls = <({String? tenantId, String preferredLanguage})>[];
      final rooms = <MockRoom>[];
      final lkService = buildMockLiveKitService(
        tokenCalls: tokenCalls,
        createdRooms: rooms,
      );

      final coordinator = VoiceActionCoordinator.forTesting(
        streamService: VoiceStreamService(),
        assistantService: VoiceAssistantService(),
        kitchenRepository: MockKitchenRepository(),
        liveKitService: lkService,
        currentPathProvider: () => '/restaurant/inti-pune',
        preferredLanguageProvider: () => 'English',
      );

      await coordinator.startVoiceSession();
      await Future<void>.delayed(Duration.zero);
      expect(coordinator.currentState.state, VoiceCapsuleState.listening);

      await coordinator.endSession();
      expect(coordinator.currentState.isVisible, isFalse);

      // Reopen after disconnect
      await coordinator.startVoiceSession();
      await Future<void>.delayed(Duration.zero);
      expect(coordinator.currentState.isVisible, isTrue);
      expect(coordinator.currentState.state, VoiceCapsuleState.listening);
      expect(tokenCalls.length, 2);
      // Greeting audio is delivered once by LiveKit/Sarvam agent, never duplicated locally
      expect(platformCalls, isNot(contains('speak')));
      expect(platformCalls, isNot(contains('playSarvamAudio')));

      await coordinator.endSession();
      await lkService.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
  });
}

import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import '../../../core/config/environment_config.dart';

enum LiveKitVoiceState {
  idle,
  requestingPermission,
  permissionDenied,
  connecting,
  listening,
  thinking,
  speaking,
  muted,
  reconnecting,
  error,
}

class LiveKitTokenBundle {
  final String url;
  final String token;
  final String roomName;
  final String identity;
  final int expiresAt;

  const LiveKitTokenBundle({
    required this.url,
    required this.token,
    required this.roomName,
    required this.identity,
    required this.expiresAt,
  });

  factory LiveKitTokenBundle.fromJson(Map<String, dynamic> json) {
    return LiveKitTokenBundle(
      url: (json['url'] ?? '').toString(),
      token: (json['token'] ?? '').toString(),
      roomName: (json['roomName'] ?? '').toString(),
      identity: (json['identity'] ?? '').toString(),
      expiresAt: (json['expiresAt'] as num?)?.toInt() ?? 0,
    );
  }
}

typedef LiveKitRoomFactory = lk.Room Function();
typedef LiveKitTokenFetcher = Future<LiveKitTokenBundle> Function({
  String? tenantId,
  String preferredLanguage,
});
typedef LiveKitPermissionChecker = Future<bool> Function();

/// Managed real-time LiveKit client for BhojanOS Sarvam voice sessions.
/// Plays genuine Sarvam audio streamed over WebRTC from the LiveKit room
/// without native Android TextToSpeech or Google SpeechRecognizer fallbacks.
class LiveKitVoiceService {
  static const MethodChannel _platformChannel =
      MethodChannel('com.bhojanos.customer/platform');

  final Dio _dio;
  final LiveKitRoomFactory _roomFactory;
  final LiveKitTokenFetcher? _tokenFetcher;
  final LiveKitPermissionChecker? _checkPermissionOverride;
  final LiveKitPermissionChecker? _requestPermissionOverride;

  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _roomListener;
  bool _isStarting = false;
  bool _isDisposed = false;

  LiveKitVoiceState _state = LiveKitVoiceState.idle;
  LiveKitVoiceState get state => _state;
  String? _lastErrorMessage;
  String? get lastErrorMessage => _lastErrorMessage;
  String? _activeRoomName;
  String? get activeRoomName => _activeRoomName;

  final _stateController = StreamController<LiveKitVoiceState>.broadcast();
  Stream<LiveKitVoiceState> get stateStream => _stateController.stream;

  final _transcriptController = StreamController<String>.broadcast();
  Stream<String> get transcriptStream => _transcriptController.stream;

  final _agentReplyController = StreamController<String>.broadcast();
  Stream<String> get agentReplyStream => _agentReplyController.stream;

  final _uiActionController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get uiActionStream => _uiActionController.stream;

  final _errorController = StreamController<String>.broadcast();
  Stream<String> get errorStream => _errorController.stream;

  LiveKitVoiceService({
    Dio? dio,
    LiveKitRoomFactory? roomFactory,
    LiveKitTokenFetcher? tokenFetcher,
    LiveKitPermissionChecker? checkPermissionOverride,
    LiveKitPermissionChecker? requestPermissionOverride,
  })  : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: EnvironmentConfig.apiBaseUrl,
              connectTimeout: EnvironmentConfig.connectTimeout,
              receiveTimeout: EnvironmentConfig.receiveTimeout,
            )),
        _roomFactory = roomFactory ??
            (() => lk.Room(
                  roomOptions: const lk.RoomOptions(
                    adaptiveStream: true,
                    dynacast: true,
                    defaultAudioPublishOptions: lk.AudioPublishOptions(
                      dtx: true,
                    ),
                  ),
                )),
        _tokenFetcher = tokenFetcher,
        _checkPermissionOverride = checkPermissionOverride,
        _requestPermissionOverride = requestPermissionOverride;

  void _setState(LiveKitVoiceState next) {
    if (_state != next && !_stateController.isClosed) {
      _state = next;
      _stateController.add(next);
    }
  }

  Future<bool> checkMicrophonePermission() async {
    if (_checkPermissionOverride != null) {
      return _checkPermissionOverride();
    }
    try {
      final res =
          await _platformChannel.invokeMethod('checkMicrophonePermission');
      return res == true || res == 'granted';
    } catch (e) {
      debugPrint('[LiveKitVoiceService] checkMicrophonePermission error: $e');
      return false;
    }
  }

  Future<bool> requestMicrophonePermission() async {
    if (_requestPermissionOverride != null) {
      return _requestPermissionOverride();
    }
    try {
      final res =
          await _platformChannel.invokeMethod('requestMicrophonePermission');
      return res == true || res == 'granted';
    } catch (e) {
      debugPrint('[LiveKitVoiceService] requestMicrophonePermission error: $e');
      return false;
    }
  }

  Future<LiveKitTokenBundle> fetchSessionToken({
    String? tenantId,
    String preferredLanguage = 'unknown',
  }) async {
    if (_tokenFetcher != null) {
      return _tokenFetcher(
        tenantId: tenantId,
        preferredLanguage: preferredLanguage,
      );
    }

    String? idToken;
    try {
      idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
    } catch (_) {}

    if (idToken == null || idToken.isEmpty) {
      throw Exception('Please sign in to start a live voice ordering session.');
    }

    final response = await _dio.post(
      '/api/voice/livekit/token',
      data: {
        if (tenantId != null && tenantId.isNotEmpty) 'tenantId': tenantId,
        'preferredLanguage': preferredLanguage,
      },
      options: Options(headers: {'Authorization': 'Bearer $idToken'}),
    );

    final data = response.data;
    if (data is! Map<String, dynamic> || data['success'] != true) {
      throw Exception(
          (data is Map ? data['error'] : null) ?? 'Failed to provision voice session.');
    }

    final bundle = LiveKitTokenBundle.fromJson(data);
    if (bundle.url.isEmpty || bundle.token.isEmpty) {
      throw Exception('Incomplete LiveKit session credentials from backend.');
    }
    return bundle;
  }

  /// Start a new LiveKit voice session, preventing overlapping sessions.
  Future<bool> startSession({
    String? tenantId,
    String preferredLanguage = 'unknown',
  }) async {
    if (_isDisposed || _isStarting) return false;
    _isStarting = true;

    try {
      // Prevent overlapping sessions
      if (_room != null) {
        await endSession();
      }

      _setState(LiveKitVoiceState.requestingPermission);
      bool hasMic = await checkMicrophonePermission();
      if (!hasMic) {
        hasMic = await requestMicrophonePermission();
      }
      if (!hasMic) {
        _lastErrorMessage =
            'Microphone permission is required for voice ordering.';
        _setState(LiveKitVoiceState.permissionDenied);
        if (!_errorController.isClosed) {
          _errorController.add(_lastErrorMessage!);
        }
        return false;
      }

      _lastErrorMessage = null;
      _setState(LiveKitVoiceState.connecting);

      final bundle = await fetchSessionToken(
        tenantId: tenantId,
        preferredLanguage: preferredLanguage,
      );
      _activeRoomName = bundle.roomName;

      final room = _roomFactory();
      _room = room;
      _attachRoomListeners(room);

      await room.connect(bundle.url, bundle.token);
      await room.localParticipant?.setMicrophoneEnabled(true);

      _setState(LiveKitVoiceState.listening);
      return true;
    } catch (e) {
      String msg;
      if (e is DioException) {
        // Never surface the raw DioException or server body to the user.
        final code = e.response?.statusCode;
        final serverMsg =
            (e.response?.data is Map) ? (e.response!.data as Map)['error'] : null;
        // Preserve detailed, sanitized diagnostics for developers only.
        debugPrint(
            '[LiveKitVoiceService] token fetch failed: http=$code code=$serverMsg type=${e.type.name}');
        switch (code) {
          case 401:
            msg = 'Authentication required to start voice ordering. Please try again.';
          case 403:
            msg = 'Restaurant access could not be verified. Please try again.';
          case 400:
            msg = 'Voice service temporarily unavailable. Please try again.';
          default:
            msg = 'Voice service temporarily unavailable. Please try again.';
        }
      } else {
        // Non-Dio errors are already developer-facing strings (e.g. sign-in prompt).
        final s = e.toString().replaceFirst('Exception: ', '').trim();
        msg = s.isNotEmpty ? s : 'Unable to connect to live voice assistant. Please try again.';
      }
      _lastErrorMessage = msg;
      _setState(LiveKitVoiceState.error);
      if (!_errorController.isClosed) {
        _errorController.add(_lastErrorMessage!);
      }
      await _cleanupRoomResources();
      return false;
    } finally {
      _isStarting = false;
    }
  }

  void _attachRoomListeners(lk.Room room) {
    _roomListener?.dispose();
    final listener = room.createListener();
    _roomListener = listener;

    listener
      ..on<lk.RoomReconnectingEvent>((_) {
        _setState(LiveKitVoiceState.reconnecting);
      })
      ..on<lk.RoomReconnectedEvent>((_) {
        _setState(LiveKitVoiceState.listening);
      })
      ..on<lk.RoomDisconnectedEvent>((event) {
        if (_state != LiveKitVoiceState.idle) {
          _lastErrorMessage = event.reason != null
              ? 'Voice connection lost. Tap mic to retry.'
              : null;
          _setState(event.reason != null
              ? LiveKitVoiceState.error
              : LiveKitVoiceState.idle);
          if (_lastErrorMessage != null && !_errorController.isClosed) {
            _errorController.add(_lastErrorMessage!);
          }
        }
      })
      ..on<lk.ActiveSpeakersChangedEvent>((event) {
        final agentSpeaking = event.speakers.any(
          (p) => p.identity != room.localParticipant?.identity,
        );
        if (agentSpeaking) {
          _setState(LiveKitVoiceState.speaking);
        } else if (_state == LiveKitVoiceState.speaking) {
          _setState(LiveKitVoiceState.listening);
        }
      })
      ..on<lk.DataReceivedEvent>((event) {
        if (event.topic == 'bhojan.ui_action') {
          try {
            final decoded =
                jsonDecode(utf8.decode(event.data)) as Map<String, dynamic>;
            final action = decoded['action'];
            if (action is Map<String, dynamic> &&
                !_uiActionController.isClosed) {
              _uiActionController.add(action);
            }
          } catch (e) {
            debugPrint('[LiveKitVoiceService] UI action parse error: $e');
          }
        }
      })
      ..on<lk.TranscriptionEvent>((event) {
        final text = event.segments.map((s) => s.text).join(' ').trim();
        if (text.isEmpty) return;
        final isLocal =
            event.participant.identity == room.localParticipant?.identity;
        if (isLocal) {
          if (!_transcriptController.isClosed) {
            _transcriptController.add(text);
          }
        } else {
          if (!_agentReplyController.isClosed) {
            _agentReplyController.add(text);
          }
        }
      });
  }

  Future<void> setMicrophoneMuted(bool muted) async {
    final local = _room?.localParticipant;
    if (local == null) return;
    await local.setMicrophoneEnabled(!muted);
    _setState(muted ? LiveKitVoiceState.muted : LiveKitVoiceState.listening);
  }

  /// Interrupt agent audio (barge-in) by ensuring mic is active and notifying room.
  Future<void> interruptAndListen() async {
    final room = _room;
    if (room == null) return;
    await room.localParticipant?.setMicrophoneEnabled(true);
    try {
      await room.localParticipant?.publishData(
        utf8.encode(jsonEncode({'type': 'barge_in'})),
        reliable: true,
        topic: 'bhojan.control',
      );
    } catch (_) {}
    _setState(LiveKitVoiceState.listening);
  }

  Future<void> _cleanupRoomResources() async {
    final listener = _roomListener;
    _roomListener = null;
    await listener?.dispose();

    final room = _room;
    _room = null;
    _activeRoomName = null;
    if (room != null) {
      try {
        await room.localParticipant?.setMicrophoneEnabled(false);
      } catch (_) {}
      try {
        await room.disconnect();
      } catch (_) {}
      try {
        await room.dispose();
      } catch (_) {}
    }
  }

  Future<void> endSession() async {
    await _cleanupRoomResources();
    _lastErrorMessage = null;
    _setState(LiveKitVoiceState.idle);
  }

  Future<void> dispose() async {
    _isDisposed = true;
    await endSession();
    await _stateController.close();
    await _transcriptController.close();
    await _agentReplyController.close();
    await _uiActionController.close();
    await _errorController.close();
  }
}

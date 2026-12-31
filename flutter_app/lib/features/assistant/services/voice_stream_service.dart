import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:socket_io_client/socket_io_client.dart' as socket_io;
import '../../../core/config/environment_config.dart';

enum VoiceStreamState {
  idle,
  requestingPermission,
  permissionDenied,
  connecting,
  listening,
  processing,
  error,
}

class VoiceStreamTranscript {
  final String text;
  final bool isFinal;
  final String? language;
  final double? confidence;

  const VoiceStreamTranscript({
    required this.text,
    required this.isFinal,
    this.language,
    this.confidence,
  });
}

class VoiceStreamService {
  static const MethodChannel _platformChannel =
      MethodChannel('com.bhojanos.customer/platform');
  static const EventChannel _audioStreamChannel =
      EventChannel('com.bhojanos.customer/pcm_audio_stream');

  static const Duration defaultConnectTimeout = Duration(seconds: 2);
  final Duration connectTimeout;
  bool _isConnecting = false;
  bool get isConnecting => _isConnecting;

  socket_io.Socket? _socket;
  StreamSubscription? _audioSubscription;
  Timer? _silenceTimer;
  Timer? _finalFallbackTimer;
  String _accumulatedTranscript = '';

  VoiceStreamState _state = VoiceStreamState.idle;
  VoiceStreamState get state => _state;
  String? _lastErrorMessage;
  String? get lastErrorMessage => _lastErrorMessage;

  VoiceStreamService({Duration? connectTimeout})
      : connectTimeout = connectTimeout ?? defaultConnectTimeout;

  final _stateController = StreamController<VoiceStreamState>.broadcast();
  Stream<VoiceStreamState> get stateStream => _stateController.stream;

  final _partialTranscriptController = StreamController<String>.broadcast();
  Stream<String> get partialTranscriptStream =>
      _partialTranscriptController.stream;

  final _finalTranscriptController = StreamController<String>.broadcast();
  Stream<String> get finalTranscriptStream =>
      _finalTranscriptController.stream;

  final _errorController = StreamController<String>.broadcast();
  Stream<String> get errorStream => _errorController.stream;

  String? _currentSessionId;
  String? get currentSessionId => _currentSessionId;

  void _setState(VoiceStreamState newState) {
    if (_state != newState) {
      _state = newState;
      _stateController.add(_state);
    }
  }

  /// Check whether RECORD_AUDIO runtime permission is granted
  Future<bool> checkMicrophonePermission() async {
    try {
      final dynamic res = await _platformChannel.invokeMethod(
          'checkMicrophonePermission');
      if (res is bool) return res;
      return res == 'granted';
    } catch (e) {
      debugPrint('[VoiceStreamService] checkMicrophonePermission error: $e');
      return false;
    }
  }

  /// Request runtime RECORD_AUDIO permission
  Future<bool> requestMicrophonePermission() async {
    try {
      _setState(VoiceStreamState.requestingPermission);
      final dynamic res = await _platformChannel.invokeMethod(
          'requestMicrophonePermission');
      final granted = res is bool ? res : (res == 'granted');
      if (!granted) {
        _lastErrorMessage = 'Microphone permission required for voice';
        _setState(VoiceStreamState.permissionDenied);
      }
      return granted;
    } catch (e) {
      debugPrint('[VoiceStreamService] requestMicrophonePermission error: $e');
      _lastErrorMessage = 'Microphone permission error: $e';
      _setState(VoiceStreamState.permissionDenied);
      return false;
    }
  }

  /// Open Android system app settings
  Future<void> openAppSettings() async {
    try {
      await _platformChannel.invokeMethod('openAppSettings');
    } catch (e) {
      debugPrint('[VoiceStreamService] openAppSettings error: $e');
    }
  }

  /// Start streaming microphone audio to Sarvam Saaras V4 via BhojanOS Gateway
  Future<bool> startStreaming({
    String language = 'unknown',
    List<String> keyterms = const [],
  }) async {
    if (_isConnecting) {
      debugPrint('[VoiceStreamService] Connection already in progress; skipping duplicate start');
      return false;
    }
    _isConnecting = true;

    // 1. Permission check & request
    final hasPerm = await checkMicrophonePermission();
    if (!hasPerm) {
      final granted = await requestMicrophonePermission();
      if (!granted) {
        _lastErrorMessage = 'Microphone permission required for voice';
        _isConnecting = false;
        return false;
      }
    }

    _setState(VoiceStreamState.connecting);

    try {
      // 2. Tear down any existing session
      await _cleanupSession();

      // 3. Resolve user auth token or 'guest'
      String token = 'guest';
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          final idToken = await user.getIdToken();
          if (idToken != null && idToken.isNotEmpty) {
            token = idToken;
          }
        }
      } catch (_) {}

      // 4. Sanitize restaurant keyterms (up to 50 terms, max 64 chars each)
      final sanitizedKeyterms = keyterms
          .map((k) => k.trim())
          .filter((k) => k.isNotEmpty && k.length <= 64)
          .take(50)
          .toList();

      _currentSessionId = 'vs_${DateTime.now().millisecondsSinceEpoch}';

      // 5. Connect to BhojanOS Voice Gateway WebSocket
      const socketUrl = EnvironmentConfig.marketplaceBaseUrl;
      final queryParams = {
        'sessionId': _currentSessionId!,
        'lang': language,
        if (sanitizedKeyterms.isNotEmpty)
          'keyterms': jsonEncode(sanitizedKeyterms),
      };

      final options = socket_io.OptionBuilder()
          .setPath('/api/voice/stream')
          .setTransports(['websocket', 'polling'])
          .disableReconnection()
          .disableAutoConnect()
          .setAuth({'token': token})
          .setQuery(queryParams)
          .build();

      final socket = socket_io.io(socketUrl, options);
      _socket = socket;

      final completer = Completer<bool>();

      socket.onConnect((_) {
        debugPrint('[VoiceStreamService] Socket connected to /api/voice/stream');
      });

      socket.on('reconnect_attempt', (attempt) {
        debugPrint('[VoiceStreamService] Reconnecting to voice server (attempt $attempt)...');
      });

      socket.on('voice:ready', (data) async {
        debugPrint('[VoiceStreamService] Voice session ready: $data');
        _lastErrorMessage = null;
        // 6. Start native AudioRecord (16kHz, 16-bit Mono, Little-Endian)
        try {
          final started = await _platformChannel.invokeMethod<bool>(
              'startAudioRecording');
          if (started == true) {
            _audioSubscription = _audioStreamChannel
                .receiveBroadcastStream()
                .listen(
              (dynamic pcmChunk) {
                if (_state == VoiceStreamState.listening && _socket != null) {
                  // Forward raw PCM audio chunk to backend gateway
                  _socket?.emit('audio:chunk', pcmChunk);
                }
              },
              onError: (err) {
                debugPrint('[VoiceStreamService] Audio stream error: $err');
                _lastErrorMessage = 'Microphone audio capture error: $err';
                _errorController.add('Microphone audio capture error: $err');
                _setState(VoiceStreamState.error);
              },
            );

            _setState(VoiceStreamState.listening);
            if (!completer.isCompleted) completer.complete(true);
          } else {
            _lastErrorMessage = 'Failed to start microphone recording.';
            _errorController.add('Failed to start microphone recording.');
            _setState(VoiceStreamState.error);
            if (!completer.isCompleted) completer.complete(false);
          }
        } catch (e) {
          debugPrint('[VoiceStreamService] Native startAudioRecording failed: $e');
          _lastErrorMessage = 'Failed to initialize microphone hardware: $e';
          _errorController.add('Failed to initialize microphone hardware: $e');
          _setState(VoiceStreamState.error);
          if (!completer.isCompleted) completer.complete(false);
        }
      });

      socket.on('voice:transcript:partial', (data) {
        if (data is Map) {
          final text = (data['transcript'] as String? ?? '').trim();
          if (text.isNotEmpty) {
            _accumulatedTranscript = text;
            _partialTranscriptController.add(text);

            // Adaptive Silence Detection / VAD: 1200ms of inactivity ends the user turn
            _silenceTimer?.cancel();
            _silenceTimer = Timer(const Duration(milliseconds: 1200), () async {
              debugPrint('[VoiceStreamService] Silence detected after speech, signaling audio:end');
              _silenceTimer?.cancel();
              _silenceTimer = null;
              if (_state == VoiceStreamState.listening) {
                _setState(VoiceStreamState.processing);
                _socket?.emit('audio:end');

                // Halt microphone recording to yield audio hardware to output
                await _audioSubscription?.cancel();
                _audioSubscription = null;
                try {
                  await _platformChannel.invokeMethod('stopAudioRecording');
                } catch (_) {}

                // Safety fallback: if backend doesn't emit voice:transcript:final within 600ms, use accumulated
                _finalFallbackTimer?.cancel();
                _finalFallbackTimer = Timer(const Duration(milliseconds: 600), () {
                  if (_accumulatedTranscript.isNotEmpty) {
                    debugPrint('[VoiceStreamService] Final transcript fallback triggered: "$_accumulatedTranscript"');
                    _finalTranscriptController.add(_accumulatedTranscript);
                    _accumulatedTranscript = '';
                  }
                });
              }
            });
          }
        }
      });

      socket.on('voice:transcript:final', (data) {
        _silenceTimer?.cancel();
        _silenceTimer = null;
        _finalFallbackTimer?.cancel();
        _finalFallbackTimer = null;
        if (data is Map) {
          final text = (data['transcript'] as String? ?? '').trim();
          final resolvedText = text.isNotEmpty ? text : _accumulatedTranscript;
          if (resolvedText.isNotEmpty) {
            debugPrint('[VoiceStreamService] Received final transcript: "$resolvedText"');
            _finalTranscriptController.add(resolvedText);
            _accumulatedTranscript = '';
            _setState(VoiceStreamState.processing);
          }
        }
      });

      socket.on('voice:backpressure', (data) {
        debugPrint('[VoiceStreamService] Voice gateway congestion: $data');
      });

      socket.on('voice:error', (data) {
        debugPrint('[VoiceStreamService] Voice gateway error: $data');
        final message = (data is Map ? data['message'] : null) ?? 'Voice streaming error';
        _lastErrorMessage = message.toString();
        _errorController.add(message.toString());
        _setState(VoiceStreamState.error);
      });

      socket.onConnectError((err) {
        debugPrint('[VoiceStreamService] Connection error: $err');
        _lastErrorMessage = 'Unable to connect to Voice Gateway: $err';
        _errorController.add('Unable to connect to Voice Gateway: $err');
        _setState(VoiceStreamState.error);
        _cleanupSession();
        if (!completer.isCompleted) completer.complete(false);
      });

      socket.connect();

      // Bounded cloud timeout (default 2s): falls back gracefully to local on-device STT
      return await completer.future.timeout(
        connectTimeout,
        onTimeout: () {
          debugPrint('[VoiceStreamService] Voice session ready timed out after ${connectTimeout.inMilliseconds}ms');
          _lastErrorMessage = 'Connecting to Sarvam Voice Gateway timed out';
          _setState(VoiceStreamState.error);
          _cleanupSession();
          return false;
        },
      );
    } catch (e) {
      debugPrint('[VoiceStreamService] startStreaming exception: $e');
      _lastErrorMessage = 'Voice service initialization failed: $e';
      _errorController.add('Voice service initialization failed: $e');
      _setState(VoiceStreamState.error);
      await _cleanupSession();
      return false;
    } finally {
      _isConnecting = false;
    }
  }

  /// Signal that user stopped speaking; halts audio input and awaits final transcript
  Future<void> stopStreaming() async {
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _finalFallbackTimer?.cancel();
    _finalFallbackTimer = null;

    if (_state != VoiceStreamState.listening && _state != VoiceStreamState.processing) return;
    _setState(VoiceStreamState.processing);

    try {
      // 1. Tell backend utterance ended
      _socket?.emit('audio:end');

      // 2. Stop native audio capture
      await _audioSubscription?.cancel();
      _audioSubscription = null;
      await _platformChannel.invokeMethod('stopAudioRecording');

      // 3. Flush accumulated transcript if final hasn't fired yet
      if (_accumulatedTranscript.isNotEmpty) {
        _finalTranscriptController.add(_accumulatedTranscript);
        _accumulatedTranscript = '';
      }
    } catch (e) {
      debugPrint('[VoiceStreamService] stopStreaming error: $e');
    }
  }

  /// Cancel current voice turn immediately
  Future<void> cancelStreaming() async {
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _finalFallbackTimer?.cancel();
    _finalFallbackTimer = null;
    _accumulatedTranscript = '';

    _setState(VoiceStreamState.idle);
    try {
      _socket?.emit('voice:cancel');
      await _cleanupSession();
    } catch (e) {
      debugPrint('[VoiceStreamService] cancelStreaming error: $e');
    }
  }

  Future<void> _cleanupSession() async {
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _finalFallbackTimer?.cancel();
    _finalFallbackTimer = null;
    _accumulatedTranscript = '';

    try {
      await _audioSubscription?.cancel();
      _audioSubscription = null;
    } catch (_) {}

    try {
      await _platformChannel.invokeMethod('stopAudioRecording');
    } catch (_) {}

    try {
      _socket?.disconnect();
      _socket?.dispose();
      _socket = null;
    } catch (_) {}
  }

  void dispose() {
    _cleanupSession();
    _stateController.close();
    _partialTranscriptController.close();
    _finalTranscriptController.close();
    _errorController.close();
  }
}

extension _IterableFilter<T> on Iterable<T> {
  Iterable<T> filter(bool Function(T) test) => where(test);
}

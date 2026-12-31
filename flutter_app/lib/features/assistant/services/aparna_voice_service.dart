import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../../core/config/environment_config.dart';

enum AparnaVoiceState {
  idle,
  requestingPermission,
  permissionDenied,
  listening,
  processing,
  speaking,
  muted,
  error,
}

typedef AparnaPermissionChecker = Future<bool> Function();
typedef AparnaTokenProvider = Future<String?> Function();

/// Authenticated REST-based conversational voice client for Aparna.
/// Records 16kHz PCM audio on-device, sends it to POST /api/voice/aparna/turn
/// (Saaras v4 STT -> Sarvam 105B + BhojanOS tools -> Bulbul v4 TTS),
/// dispatches UI actions, and plays Aparna's voice response.
class AparnaVoiceService {
  static const MethodChannel _platformChannel =
      MethodChannel('com.bhojanos.customer/platform');
  static const EventChannel _audioStreamChannel =
      EventChannel('com.bhojanos.customer/pcm_audio_stream');

  static const int _sampleRate = 16000;
  static const double _speechRmsThreshold = 120.0;
  static const Duration _silenceCutoff = Duration(milliseconds: 600);
  static const Duration _idleBufferReset = Duration(seconds: 6);
  static const Duration _maxRecordDuration = Duration(seconds: 12);

  final Dio _dio;
  final AparnaPermissionChecker? _checkPermissionOverride;
  final AparnaPermissionChecker? _requestPermissionOverride;
  final AparnaTokenProvider? _tokenProviderOverride;

  String? _sessionId;
  String? get sessionId => _sessionId;

  bool _sessionActive = false;
  bool _isListening = false;
  bool _isDisposed = false;
  bool _hasSpeech = false;
  double _noiseFloorRms = 80.0;
  DateTime? _recordingStartedAt;
  DateTime? _lastSpeechAt;
  Timer? _vadTimer;
  StreamSubscription? _audioSub;
  final BytesBuilder _pcmBuffer = BytesBuilder(copy: false);

  // Active turn context
  String _preferredLanguage = 'unknown';
  String _scope = 'marketplace';
  String? _tenantId;
  double? _lat;
  double? _lng;
  List<Map<String, dynamic>> Function()? _cartItemsProvider;
  Map<String, String?> Function()? _customerInfoProvider;

  AparnaVoiceState _state = AparnaVoiceState.idle;
  AparnaVoiceState get state => _state;
  String? _lastErrorMessage;
  String? get lastErrorMessage => _lastErrorMessage;

  final _stateController = StreamController<AparnaVoiceState>.broadcast();
  Stream<AparnaVoiceState> get stateStream => _stateController.stream;

  final _transcriptController = StreamController<String>.broadcast();
  Stream<String> get transcriptStream => _transcriptController.stream;

  final _agentReplyController = StreamController<String>.broadcast();
  Stream<String> get agentReplyStream => _agentReplyController.stream;

  final _uiActionController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get uiActionStream => _uiActionController.stream;

  final _errorController = StreamController<String>.broadcast();
  Stream<String> get errorStream => _errorController.stream;

  AparnaVoiceService({
    Dio? dio,
    AparnaPermissionChecker? checkPermissionOverride,
    AparnaPermissionChecker? requestPermissionOverride,
    AparnaTokenProvider? tokenProviderOverride,
  })  : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: EnvironmentConfig.apiBaseUrl,
              connectTimeout: const Duration(seconds: 20),
              sendTimeout: const Duration(seconds: 25),
              receiveTimeout: const Duration(seconds: 45),
            )),
        _checkPermissionOverride = checkPermissionOverride,
        _requestPermissionOverride = requestPermissionOverride,
        _tokenProviderOverride = tokenProviderOverride;

  void _setState(AparnaVoiceState next) {
    if (_isDisposed) return;
    _state = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  void _emitError(String message) {
    _lastErrorMessage = message;
    if (!_errorController.isClosed) {
      _errorController.add(message);
    }
    _setState(AparnaVoiceState.error);
  }

  Future<bool> _checkMicPermission() async {
    if (_checkPermissionOverride != null) return _checkPermissionOverride();
    try {
      final res = await _platformChannel.invokeMethod('checkMicrophonePermission');
      return res == true || res == 'granted';
    } catch (_) {
      return false;
    }
  }

  Future<bool> _requestMicPermission() async {
    if (_requestPermissionOverride != null) return _requestPermissionOverride();
    try {
      final res =
          await _platformChannel.invokeMethod('requestMicrophonePermission');
      return res == true || res == 'granted';
    } catch (_) {
      return false;
    }
  }

  Future<String?> _getFirebaseIdToken() async {
    if (_tokenProviderOverride != null) return _tokenProviderOverride();
    try {
      return await FirebaseAuth.instance.currentUser?.getIdToken();
    } catch (_) {
      return null;
    }
  }

  void updateContext({
    String? tenantId,
    String? scope,
    String? preferredLanguage,
    double? lat,
    double? lng,
    List<Map<String, dynamic>> Function()? cartItemsProvider,
    Map<String, String?> Function()? customerInfoProvider,
  }) {
    _tenantId = tenantId?.trim().isNotEmpty == true ? tenantId!.trim() : null;
    _scope = scope ?? (_tenantId != null ? 'restaurant' : 'marketplace');
    if (preferredLanguage != null && preferredLanguage.trim().isNotEmpty) {
      _preferredLanguage = preferredLanguage.trim();
    }
    if (lat != null) _lat = lat;
    if (lng != null) _lng = lng;
    if (cartItemsProvider != null) _cartItemsProvider = cartItemsProvider;
    if (customerInfoProvider != null) {
      _customerInfoProvider = customerInfoProvider;
    }
  }

  Future<void> startSession({
    String? tenantId,
    String? scope,
    String preferredLanguage = 'unknown',
    double? lat,
    double? lng,
    List<Map<String, dynamic>> Function()? cartItemsProvider,
    Map<String, String?> Function()? customerInfoProvider,
  }) async {
    updateContext(
      tenantId: tenantId,
      scope: scope,
      preferredLanguage: preferredLanguage,
      lat: lat,
      lng: lng,
      cartItemsProvider: cartItemsProvider,
      customerInfoProvider: customerInfoProvider,
    );
    _sessionActive = true;
    await _startListeningInternal();
  }

  Future<void> _startListeningInternal() async {
    if (!_sessionActive || _isDisposed) return;
    if (_isListening) {
      _setState(AparnaVoiceState.listening);
      return;
    }

    final hasPerm = await _checkMicPermission();
    if (!hasPerm) {
      _setState(AparnaVoiceState.requestingPermission);
      final granted = await _requestMicPermission();
      if (!granted) {
        _emitError('Microphone permission is required to talk with Aparna.');
        _setState(AparnaVoiceState.permissionDenied);
        return;
      }
    }

    try {
      await _platformChannel.invokeMethod('stopSarvamAudio');
    } catch (_) {}

    _pcmBuffer.clear();
    _hasSpeech = false;
    _noiseFloorRms = 80.0;
    _recordingStartedAt = DateTime.now();
    _lastSpeechAt = null;
    _lastErrorMessage = null;

    await _audioSub?.cancel();
    _audioSub = _audioStreamChannel.receiveBroadcastStream().listen(
      (chunk) {
        if (!_isListening || chunk is! Uint8List) return;
        _pcmBuffer.add(chunk);
        final rms = _computePcm16Rms(chunk);
        final adaptiveThreshold = math.max(_speechRmsThreshold, _noiseFloorRms * 2.2);
        if (rms >= adaptiveThreshold) {
          if (!_hasSpeech) {
            debugPrint('[AparnaVoiceService] Speech detected (rms=${rms.toStringAsFixed(1)}, threshold=${adaptiveThreshold.toStringAsFixed(1)})');
          }
          _hasSpeech = true;
          _lastSpeechAt = DateTime.now();
        } else if (!_hasSpeech) {
          // Track ambient noise floor without letting loud spikes skew it
          _noiseFloorRms = (_noiseFloorRms * 0.9) + (math.min(rms, 300.0) * 0.1);
        }
      },
      onError: (err) {
        debugPrint('[AparnaVoiceService] Audio stream error: $err');
      },
    );

    try {
      await _platformChannel.invokeMethod('startAudioRecording');
    } catch (e) {
      _isListening = false;
      await _audioSub?.cancel();
      _emitError('Unable to access microphone: $e');
      return;
    }

    _isListening = true;
    _setState(AparnaVoiceState.listening);

    _vadTimer?.cancel();
    _vadTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!_isListening) return;
      final now = DateTime.now();
      final elapsed = now.difference(_recordingStartedAt ?? now);
      if (elapsed >= _maxRecordDuration) {
        unawaited(finishListeningAndSend());
        return;
      }
      if (_hasSpeech && _lastSpeechAt != null) {
        if (now.difference(_lastSpeechAt!) >= _silenceCutoff) {
          unawaited(finishListeningAndSend());
        }
      } else if (!_hasSpeech && elapsed >= _idleBufferReset) {
        // Keep listening continuously without auto-muting: trim stale silence buffer
        _pcmBuffer.clear();
        _recordingStartedAt = now;
      }
    });
  }

  Future<void> _stopRecordingOnly() async {
    _isListening = false;
    _vadTimer?.cancel();
    _vadTimer = null;
    await _audioSub?.cancel();
    _audioSub = null;
    try {
      await _platformChannel.invokeMethod('stopAudioRecording');
    } catch (_) {}
  }

  /// Stops recording and submits the captured speech to /api/voice/aparna/turn.
  Future<void> finishListeningAndSend() async {
    if (!_isListening) return;
    await _stopRecordingOnly();
    final pcmBytes = _pcmBuffer.takeBytes();
    // Require at least ~0.25s of audio (16000 * 2 * 0.25 = 8000 bytes)
    if (pcmBytes.length < 8000 || !_hasSpeech) {
      if (_sessionActive && !_isDisposed && _state != AparnaVoiceState.muted) {
        await _startListeningInternal();
      }
      return;
    }

    final wavBytes = encodeWavPcm16(pcmBytes, sampleRate: _sampleRate);
    await _sendTurn(audioBase64: base64Encode(wavBytes), mimeType: 'audio/wav');
  }

  Future<void> sendTextTurn(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    _sessionActive = true;
    await _stopRecordingOnly();
    await _sendTurn(transcript: trimmed);
  }

  String? _lastTurnAudioBase64;
  String? _lastTurnMimeType;
  String? _lastTurnTranscript;
  bool get canRetryLastTurn =>
      _lastTurnAudioBase64 != null || _lastTurnTranscript != null;

  Future<void> retryLastTurn() async {
    if (!canRetryLastTurn) return;
    _sessionActive = true;
    await _sendTurn(
      audioBase64: _lastTurnAudioBase64,
      mimeType: _lastTurnMimeType,
      transcript: _lastTurnTranscript,
    );
  }

  Future<void> _sendTurn({
    String? audioBase64,
    String? mimeType,
    String? transcript,
  }) async {
    _lastTurnAudioBase64 = audioBase64;
    _lastTurnMimeType = mimeType;
    _lastTurnTranscript = transcript;

    final idToken = await _getFirebaseIdToken();
    if (idToken == null || idToken.trim().isEmpty) {
      debugPrint('[AparnaVoiceService] Auth failed: missing Firebase ID token');
      _emitError('Please sign in to use Aparna voice assistant.');
      return;
    }

    _setState(AparnaVoiceState.processing);
    final turnId = 'turn_${DateTime.now().microsecondsSinceEpoch}_${math.Random().nextInt(99999)}';
    final startedAt = DateTime.now();
    final effectiveBaseUrl = _dio.options.baseUrl.isNotEmpty
        ? _dio.options.baseUrl
        : EnvironmentConfig.apiBaseUrl;
    const endpointPath = '/api/voice/aparna/turn';

    final customerInfo = _customerInfoProvider?.call() ?? const {};
    final cartItems = _cartItemsProvider?.call();
    final payload = <String, dynamic>{
      'turnId': turnId,
      if (_sessionId != null) 'sessionId': _sessionId,
      if (audioBase64 != null) 'audioBase64': audioBase64,
      if (mimeType != null) 'mimeType': mimeType,
      if (transcript != null) 'transcript': transcript,
      'preferredLanguage': _preferredLanguage,
      'scope': _scope,
      if (_tenantId != null) 'tenantId': _tenantId,
      if (_tenantId != null) 'restaurantSlug': _tenantId,
      if (_lat != null) 'lat': _lat,
      if (_lng != null) 'lng': _lng,
      if (cartItems != null) 'cartItems': cartItems,
      if ((customerInfo['phone'] ?? '').isNotEmpty)
        'customerPhone': customerInfo['phone'],
      if ((customerInfo['name'] ?? '').isNotEmpty)
        'customerName': customerInfo['name'],
      if ((customerInfo['address'] ?? '').isNotEmpty)
        'deliveryAddress': customerInfo['address'],
      'includeAudio': true,
    };

    try {
      Response<dynamic>? response;
      for (int attempt = 0; attempt < 2; attempt++) {
        try {
          response = await _dio.post(
            endpointPath,
            data: payload,
            options: Options(
              headers: <String, String>{
                'Authorization': 'Bearer $idToken',
                'Content-Type': 'application/json',
                'X-Turn-Id': turnId,
              },
            ),
          );
          break;
        } on DioException catch (e) {
          final isTransientConnect =
              e.type == DioExceptionType.connectionTimeout ||
              e.type == DioExceptionType.connectionError;
          if (attempt == 0 && isTransientConnect) {
            debugPrint(
              '[AparnaVoiceService] Transient ${e.type.name} on $effectiveBaseUrl$endpointPath turnId=$turnId, retrying once...',
            );
            await Future<void>.delayed(const Duration(milliseconds: 500));
            continue;
          }
          rethrow;
        }
      }

      if (response == null) {
        _emitError('Could not reach Aparna.');
        _scheduleRestoreListeningAfterError();
        return;
      }

      final elapsedMs = DateTime.now().difference(startedAt).inMilliseconds;
      final data = response.data is Map<String, dynamic>
          ? response.data as Map<String, dynamic>
          : <String, dynamic>{};

      final requestId = data['requestId']?.toString() ?? 'unknown';
      debugPrint(
        '[AparnaVoiceService] HTTP ${response.statusCode} baseUrl=$effectiveBaseUrl path=$endpointPath turnId=$turnId requestId=$requestId elapsedMs=$elapsedMs',
      );
      if (data['success'] != true) {
        final msg = (data['error'] ?? 'Voice assistant failed.').toString();
        debugPrint('[AparnaVoiceService] Turn failed requestId=$requestId stage=${data['stage']} code=${data['code']} error=$msg');
        _emitError(msg);
        _scheduleRestoreListeningAfterError();
        return;
      }
      _lastTurnAudioBase64 = null;
      _lastTurnTranscript = null;

      final returnedSession = data['sessionId']?.toString();
      if (returnedSession != null && returnedSession.isNotEmpty) {
        _sessionId = returnedSession;
      }

      final recognized = (data['transcript'] ?? '').toString().trim();
      if (recognized.isNotEmpty && !_transcriptController.isClosed) {
        _transcriptController.add(recognized);
      }

      final reply = (data['reply'] ?? '').toString().trim();
      if (reply.isNotEmpty && !_agentReplyController.isClosed) {
        _agentReplyController.add(reply);
      }

      // Sync scope/tenant updates from server tools
      final newTenant = data['restaurantSlug']?.toString() ?? data['tenantId']?.toString();
      if (newTenant != null && newTenant.isNotEmpty) {
        _tenantId = newTenant;
        _scope = 'restaurant';
      }

      final actions = data['uiActions'];
      if (actions is List) {
        for (final raw in actions) {
          if (raw is Map && !_uiActionController.isClosed) {
            _uiActionController.add(Map<String, dynamic>.from(raw));
          }
        }
      }

      final audioB64 = data['audioBase64']?.toString();
      if (audioB64 == null || audioB64.isEmpty) {
        debugPrint('[AparnaVoiceService] Warning: empty audioBase64 for requestId=$requestId');
      } else if (_sessionActive) {
        _setState(AparnaVoiceState.speaking);
        final audioBytes = base64Decode(audioB64);
        final magic = audioBytes.length >= 4
            ? String.fromCharCodes(audioBytes.sublist(0, 4))
            : 'short';
        debugPrint(
          '[AparnaVoiceService] Playing TTS requestId=$requestId bytes=${audioBytes.length} magic=$magic speaker=${data['speaker']}',
        );
        final played = await _platformChannel.invokeMethod<bool>(
          'playSarvamAudio',
          {'audioBytes': audioBytes},
        );
        debugPrint('[AparnaVoiceService] Playback completed requestId=$requestId played=$played');
        if (!_sessionActive || _isDisposed || _state == AparnaVoiceState.muted) {
          return;
        }
        if (played == true) {
          await _startListeningInternal();
          return;
        }
      }

      if (_sessionActive && !_isDisposed && _state != AparnaVoiceState.muted) {
        await _startListeningInternal();
      }
    } on DioException catch (e) {
      final elapsedMs = DateTime.now().difference(startedAt).inMilliseconds;
      final statusCode = e.response?.statusCode;
      final serverData = e.response?.data;
      final reqId = serverData is Map ? serverData['requestId']?.toString() : null;
      final serverCode = serverData is Map ? serverData['code']?.toString() : null;
      final serverMsg = serverData is Map ? serverData['error']?.toString() : null;
      debugPrint(
        '[AparnaVoiceService] Failed baseUrl=$effectiveBaseUrl path=$endpointPath turnId=$turnId requestId=${reqId ?? 'none'} http=${statusCode ?? 'none'} dioType=${e.type.name} code=${serverCode ?? 'none'} elapsedMs=$elapsedMs body=$serverData',
      );
      final userMessage = switch (statusCode) {
        401 || 403 => 'Please sign in again to continue talking with Aparna.',
        404 => 'Aparna voice service is unavailable on this server (404).',
        429 => 'Too many voice requests right now. Please wait a moment.',
        _ when statusCode != null && statusCode >= 500 =>
          serverMsg ?? 'Aparna service is temporarily unavailable ($statusCode).',
        _ when e.type == DioExceptionType.connectionTimeout =>
          'Connection to Aparna timed out. Tap mic to retry.',
        _ when e.type == DioExceptionType.receiveTimeout =>
          'Aparna took too long to respond. Tap mic to retry.',
        _ when e.type == DioExceptionType.connectionError =>
          'Could not reach Aparna. Check your internet connection.',
        _ => serverMsg ?? 'Could not reach Aparna (${statusCode ?? e.type.name}).',
      };
      _emitError(userMessage);
      _scheduleRestoreListeningAfterError();
    } catch (e) {
      debugPrint('[AparnaVoiceService] Unexpected turn error: $e');
      _emitError('Voice turn error: $e');
      _scheduleRestoreListeningAfterError();
    }
  }

  void _scheduleRestoreListeningAfterError() {
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (_sessionActive &&
          !_isDisposed &&
          _state == AparnaVoiceState.error &&
          !_isListening) {
        unawaited(_startListeningInternal());
      }
    });
  }

  Future<void> interruptAndListen() async {
    try {
      await _platformChannel.invokeMethod('stopSarvamAudio');
    } catch (_) {}
    if (_sessionActive) {
      await _startListeningInternal();
    }
  }

  Future<void> setMicrophoneMuted(bool muted) async {
    if (muted) {
      await _stopRecordingOnly();
      if (_sessionActive) {
        _setState(AparnaVoiceState.muted);
      }
    } else if (_sessionActive) {
      await _startListeningInternal();
    }
  }

  Future<void> endSession() async {
    _sessionActive = false;
    _sessionId = null;
    await _stopRecordingOnly();
    try {
      await _platformChannel.invokeMethod('stopSarvamAudio');
    } catch (_) {}
    _setState(AparnaVoiceState.idle);
  }

  static double _computePcm16Rms(Uint8List bytes) {
    if (bytes.length < 2) return 0.0;
    final sampleCount = bytes.length ~/ 2;
    double sumSquares = 0.0;
    final data = ByteData.sublistView(bytes);
    for (int i = 0; i < sampleCount; i++) {
      final sample = data.getInt16(i * 2, Endian.little).toDouble();
      sumSquares += sample * sample;
    }
    return math.sqrt(sumSquares / sampleCount);
  }

  /// Wraps raw 16-bit mono PCM bytes with a standard 44-byte RIFF/WAVE header.
  static Uint8List encodeWavPcm16(
    Uint8List pcmBytes, {
    int sampleRate = 16000,
    int channels = 1,
    int bitsPerSample = 16,
  }) {
    final byteRate = sampleRate * channels * (bitsPerSample ~/ 8);
    final blockAlign = channels * (bitsPerSample ~/ 8);
    final dataSize = pcmBytes.length;
    final header = ByteData(44);

    // "RIFF"
    header.setUint8(0, 0x52);
    header.setUint8(1, 0x49);
    header.setUint8(2, 0x46);
    header.setUint8(3, 0x46);
    header.setUint32(4, 36 + dataSize, Endian.little);
    // "WAVE"
    header.setUint8(8, 0x57);
    header.setUint8(9, 0x41);
    header.setUint8(10, 0x56);
    header.setUint8(11, 0x45);
    // "fmt "
    header.setUint8(12, 0x66);
    header.setUint8(13, 0x6D);
    header.setUint8(14, 0x74);
    header.setUint8(15, 0x20);
    header.setUint32(16, 16, Endian.little); // PCM chunk size
    header.setUint16(20, 1, Endian.little); // PCM format
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    // "data"
    header.setUint8(36, 0x64);
    header.setUint8(37, 0x61);
    header.setUint8(38, 0x74);
    header.setUint8(39, 0x61);
    header.setUint32(40, dataSize, Endian.little);

    final out = Uint8List(44 + dataSize);
    out.setRange(0, 44, header.buffer.asUint8List());
    out.setRange(44, 44 + dataSize, pcmBytes);
    return out;
  }

  void dispose() {
    _isDisposed = true;
    _vadTimer?.cancel();
    _audioSub?.cancel();
    _stateController.close();
    _transcriptController.close();
    _agentReplyController.close();
    _uiActionController.close();
    _errorController.close();
  }
}

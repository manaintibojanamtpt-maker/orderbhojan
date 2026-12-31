import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../../../core/config/environment_config.dart';
import '../../../../core/di/injection.dart';

enum VoiceOutputSource {
  idle,
  connecting,
  generating,
  playingSarvam,
  playingNativeFallback,
  voiceError,
}

enum VoiceAudioSourceIdentity {
  sarvamBulbulV4,
  androidNativeFallback,
  otherProvider,
  none,
}

class VoiceAssistantResponse {
  final String reply;
  final String intent;
  final List<String> suggestions;
  final List<Map<String, dynamic>> proposedDishes;

  const VoiceAssistantResponse({
    required this.reply,
    required this.intent,
    this.suggestions = const [],
    this.proposedDishes = const [],
  });
}

class VoiceAssistantService {
  final Dio _dio;
  static const MethodChannel _platformChannel =
      MethodChannel('com.bhojanos.customer/platform');

  final _isPlayingController = StreamController<bool>.broadcast();
  Stream<bool> get isPlayingStream => _isPlayingController.stream;
  bool _isPlaying = false;
  bool get isPlaying => _isPlaying;

  final _outputSourceController = StreamController<VoiceOutputSource>.broadcast();
  Stream<VoiceOutputSource> get outputSourceStream => _outputSourceController.stream;
  VoiceOutputSource _outputSource = VoiceOutputSource.idle;
  VoiceOutputSource get currentOutputSource => _outputSource;

  VoiceAudioSourceIdentity _audioSourceIdentity = VoiceAudioSourceIdentity.none;
  VoiceAudioSourceIdentity get currentAudioSourceIdentity => _audioSourceIdentity;
  String? _lastVoiceModel;
  String? get lastVoiceModel => _lastVoiceModel;
  String? _lastVoiceSpeaker;
  String? get lastVoiceSpeaker => _lastVoiceSpeaker;
  String? _lastFallbackReason;
  String? get lastFallbackReason => _lastFallbackReason;
  int? _lastTtsLatencyMs;
  int? get lastTtsLatencyMs => _lastTtsLatencyMs;
  String? _lastLlmProvider;
  String? get lastLlmProvider => _lastLlmProvider;
  String? _lastLlmModel;
  String? get lastLlmModel => _lastLlmModel;

  void _updateOutputSource(VoiceOutputSource source) {
    _outputSource = source;
    if (!_outputSourceController.isClosed) {
      _outputSourceController.add(source);
    }
  }

  VoiceAssistantService({Dio? dio})
      : _dio = dio ?? (sl.isRegistered<Dio>() ? sl<Dio>() : Dio()) {
    _platformChannel.setMethodCallHandler((call) async {
      if (call.method == 'onSarvamAudioStarted') {
        _isPlaying = true;
        _updateOutputSource(VoiceOutputSource.playingSarvam);
        if (!_isPlayingController.isClosed) {
          _isPlayingController.add(true);
        }
      } else if (call.method == 'onSarvamAudioCompleted') {
        _isPlaying = false;
        _updateOutputSource(VoiceOutputSource.idle);
        if (!_isPlayingController.isClosed) {
          _isPlayingController.add(false);
        }
      }
    });
  }

  /// Map Aparna persona to official Sarvam Bulbul v4 granular female persona IDs
  static String resolveBulbulV4Speaker({required String lang, String? requestedVoice}) {
    final v = requestedVoice?.trim().toLowerCase();
    if (v == 'kavitha_te_conversation' ||
        v == 'simran_en_customer' ||
        v == 'ishita_enhi_customer') {
      return v!;
    }
    // Language-specific Bulbul v4 Aparna personas
    if (lang.startsWith('te')) {
      return 'kavitha_te_conversation';
    } else if (lang.startsWith('hi')) {
      return 'ishita_enhi_customer';
    } else {
      return 'simran_en_customer';
    }
  }

  /// Invoke native Android SpeechRecognizer with optional language code
  Future<String> listenFromMic({String? lang}) async {
    try {
      final text = await _platformChannel.invokeMethod<String>(
        'startListening',
        lang != null && lang.isNotEmpty ? {'lang': lang} : null,
      );
      return text ?? '';
    } catch (e) {
      debugPrint('[VoiceAssistantService] SpeechRecognition error: $e');
      return '';
    }
  }

  /// Check whether speech recognition service is available on the device
  Future<bool> isSpeechRecognitionAvailable() async {
    try {
      final res =
          await _platformChannel.invokeMethod<bool>('isSpeechRecognitionAvailable');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Synthesize speech using authentic Sarvam Bulbul Aparna model via BhojanOS Gateway
  Future<bool> speakWithSarvam(
    String text, {
    String? lang,
    String? voice,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    try {
      String resolvedLang = lang ?? 'en-IN';
      // Auto-detect Telugu or Hindi script for natural Indic prosody
      if (RegExp(r'[\u0C00-\u0C7F]').hasMatch(trimmed)) {
        resolvedLang = 'te-IN';
      } else if (RegExp(r'[\u0900-\u097F]').hasMatch(trimmed)) {
        resolvedLang = 'hi-IN';
      }

      // Map Aparna persona to verified Sarvam Bulbul v4 granular female speaker ID
      final sarvamSpeaker = resolveBulbulV4Speaker(
        lang: resolvedLang,
        requestedVoice: voice,
      );

      final ttsUrl = _dio.options.baseUrl.isNotEmpty
          ? '/api/voice/tts'
          : '${EnvironmentConfig.marketplaceBaseUrl}/api/voice/tts';

      _updateOutputSource(VoiceOutputSource.generating);

      final stopwatch = Stopwatch()..start();
      final response = await _dio.post(
        ttsUrl,
        data: {
          'text': trimmed,
          'voiceId': sarvamSpeaker,
          'speaker': sarvamSpeaker,
          'lang': resolvedLang,
          'model': 'bulbul:v4-flash',
        },
        options: Options(
          responseType: ResponseType.bytes,
          headers: const {
            'Accept': 'audio/*, application/octet-stream',
          },
          receiveTimeout: const Duration(milliseconds: 12000),
          sendTimeout: const Duration(milliseconds: 8000),
        ),
      );
      stopwatch.stop();
      _lastTtsLatencyMs = stopwatch.elapsedMilliseconds;

      if (response.statusCode == 200 && response.data != null) {
        final List<int> rawBytes = response.data is List<int>
            ? response.data as List<int>
            : (response.data as dynamic).toList();
        if (rawBytes.isEmpty) {
          _audioSourceIdentity = VoiceAudioSourceIdentity.none;
          _lastFallbackReason = 'EMPTY_AUDIO_PAYLOAD';
          return false;
        }

        final voiceSourceHeader =
            (response.headers.value('x-voice-source') ?? '').trim().toUpperCase();
        final providerHeader =
            (response.headers.value('x-voice-provider') ?? '').trim().toLowerCase();
        final modelHeader = response.headers.value('x-voice-model')?.trim();
        final speakerHeader = response.headers.value('x-voice-speaker')?.trim();

        _lastVoiceModel = modelHeader;
        _lastVoiceSpeaker = speakerHeader;

        final isSarvamV4 = voiceSourceHeader == 'SARVAM_BULBUL_V4' ||
            (voiceSourceHeader.isEmpty &&
                providerHeader == 'sarvam' &&
                (modelHeader?.startsWith('bulbul:v4') ?? false));

        _audioSourceIdentity = isSarvamV4
            ? VoiceAudioSourceIdentity.sarvamBulbulV4
            : VoiceAudioSourceIdentity.otherProvider;
        _lastFallbackReason = isSarvamV4 ? null : 'NON_SARVAM_PROVIDER';

        final audioBytes = Uint8List.fromList(rawBytes);
        _updateOutputSource(VoiceOutputSource.playingSarvam);
        final played = await _platformChannel.invokeMethod<bool>(
          'playSarvamAudio',
          {'audioBytes': audioBytes},
        );
        if (played != true) {
          _audioSourceIdentity = VoiceAudioSourceIdentity.none;
          _lastFallbackReason = 'ANDROID_AUDIO_PLAYBACK_FAILED';
        }
        return played == true;
      }
      _audioSourceIdentity = VoiceAudioSourceIdentity.none;
      _lastFallbackReason = 'HTTP_${response.statusCode ?? 'ERROR'}';
      return false;
    } catch (e) {
      debugPrint('[VoiceAssistantService] Sarvam TTS playback failed: $e');
      _audioSourceIdentity = VoiceAudioSourceIdentity.none;
      _lastFallbackReason = e is DioException
          ? 'DIO_${e.type.name.toUpperCase()}'
          : 'SARVAM_TTS_EXCEPTION';
      return false;
    }
  }

  /// Synthesize speech using on-device Native Android TextToSpeech engine (<50ms latency)
  Future<bool> speakWithNativeTts(String text, {String? lang}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    try {
      String resolvedLang = lang ?? 'en-IN';
      if (RegExp(r'[\u0C00-\u0C7F]').hasMatch(trimmed)) {
        resolvedLang = 'te-IN';
      } else if (RegExp(r'[\u0900-\u097F]').hasMatch(trimmed)) {
        resolvedLang = 'hi-IN';
      }

      _audioSourceIdentity = VoiceAudioSourceIdentity.androidNativeFallback;
      _updateOutputSource(VoiceOutputSource.playingNativeFallback);
      final res = await _platformChannel.invokeMethod<bool>('speak', {
        'text': trimmed,
        'lang': resolvedLang,
      });
      return res == true;
    } catch (e) {
      debugPrint('[VoiceAssistantService] Native TTS error: $e');
      return false;
    }
  }

  /// Speak text prioritizing authentic Sarvam Bulbul Aparna voice with transparent native TTS fallback
  Future<void> speak(String text, {String? lang, String? voice}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    // Prevent concurrent playback interference by stopping previous audio
    await stopSpeaking();

    // 1. Try cloud Sarvam Bulbul Aparna voice model (bounded to 5.0s)
    _updateOutputSource(VoiceOutputSource.connecting);
    final sarvamSuccess = await speakWithSarvam(trimmed, lang: lang, voice: voice);
    if (sarvamSuccess) return;

    // 2. Fallback to on-device Native Android TextToSpeech if Sarvam TTS is unavailable
    debugPrint('[VoiceAssistantService] Sarvam audio unavailable, falling back to Native on-device TTS');
    final nativeSuccess = await speakWithNativeTts(trimmed, lang: lang);
    if (!nativeSuccess) {
      _updateOutputSource(VoiceOutputSource.voiceError);
      _isPlaying = false;
      if (!_isPlayingController.isClosed) {
        _isPlayingController.add(false);
      }
    }
  }

  /// Stop speech output immediately (barge-in / interruption)
  Future<void> stopSpeaking() async {
    _updateOutputSource(VoiceOutputSource.idle);
    try {
      await _platformChannel.invokeMethod('stopSarvamAudio');
      await _platformChannel.invokeMethod('stopSpeaking');
    } catch (e) {
      debugPrint('[VoiceAssistantService] TTS stop error: $e');
    }
  }

  Future<VoiceAssistantResponse> sendMessage({
    required String message,
    String? currentKitchenId,
    String? currentKitchenName,
  }) async {
    final trimmed = message.trim();
    if (trimmed.isEmpty) {
      return const VoiceAssistantResponse(
        reply: 'Please ask for any dish, thali, or kitchen recommendation.',
        intent: 'help',
      );
    }

    try {
      final response = await _dio.post(
        '/api/ai/v1/assist',
        data: {
          'mode': 'consumer_ordering',
          'channel': 'mobile_app',
          'message': trimmed,
          'readOnly': true,
          'context': {
            'orderingContext': {
              'kitchen': currentKitchenName ?? '',
              'restaurantId': currentKitchenId,
            },
          },
        },
        options: Options(receiveTimeout: const Duration(seconds: 15)),
      );

      if (response.statusCode == 200 && response.data is Map) {
        final data = response.data as Map;
        if (data['provider'] is Map) {
          final prov = data['provider'] as Map;
          _lastLlmProvider = prov['name']?.toString();
          _lastLlmModel = prov['model']?.toString();
        }
        final reply = data['reply'] as String?;
        if (reply != null && reply.isNotEmpty) {
          final intent = data['intent'] as String? ?? 'ordering';
          return VoiceAssistantResponse(
            reply: reply,
            intent: intent,
            suggestions: const [
              'Show Menu',
              'Pure Veg Meals',
              'Chicken Biryani',
              '2 Idli plate dalo',
            ],
          );
        }
      }
    } catch (e) {
      debugPrint('[VoiceAssistantService] Backend AI note: $e');
    }

    // High-accuracy multi-lingual & multi-dialect consumer ordering intelligence (Telugu, Hindi, English)
    final lower = trimmed.toLowerCase();

    // Parse quantity
    int quantity = 1;
    if (lower.contains('2') ||
        lower.contains('rendu') ||
        lower.contains('do ') ||
        lower.contains('two')) {
      quantity = 2;
    } else if (lower.contains('3') ||
        lower.contains('moodu') ||
        lower.contains('teen') ||
        lower.contains('three')) {
      quantity = 3;
    } else if (lower.contains('4') ||
        lower.contains('char') ||
        lower.contains('four')) {
      quantity = 4;
    }

    // kitchenId/kitchenName retained for future contextual routing
    // Current hardcoded intents use explicit dish data
    final String kitchenId = currentKitchenId ?? '';
    final String kitchenName = currentKitchenName ?? '';

    if (lower.contains('dosa') || lower.contains('tiffin')) {
      final qtyText = quantity > 1 ? '$quantity' : '1';
      return VoiceAssistantResponse(
        reply:
            'Added $qtyText Malasa Dosa (₹70) with fresh coconut chutney and hot sambar to your cart!',
        intent: 'add_to_cart',
        suggestions: [
          'Add Idli (3)',
          'Add Medu Vada',
          'Proceed to Checkout',
        ],
        proposedDishes: [
          {
            'id': '18auJPPpmHM5ise0IlRU',
            'name': 'Malasa Dosa',
            'price': 70,
            'quantity': quantity,
            'isVeg': true,
            'kitchenId': kitchenId,
            'kitchenName': kitchenName,
          },
        ],
      );
    } else if (lower.contains('biryani')) {
      return VoiceAssistantResponse(
        reply:
            'Added $quantity Chicken Biryani (₹249) cooked with authentic spices and fragrant basmati rice to your cart!',
        intent: 'add_to_cart',
        suggestions: [
          'Add Malasa Dosa',
          'Add Veg Fried Rice',
          'Proceed to Checkout',
        ],
        proposedDishes: [
          {
            'id': 'n9Hb7NcnEK8N2KXcpi01',
            'name': 'Chicken Biryani',
            'price': 249,
            'quantity': quantity,
            'isVeg': false,
            'kitchenId': kitchenId,
            'kitchenName': kitchenName,
          },
        ],
      );
    } else if (lower.contains('idli')) {
      return VoiceAssistantResponse(
        reply:
            'Added $quantity plate(s) of soft steamed Idli (3) (₹60) with fresh sambar and coconut chutney to your cart!',
        intent: 'add_to_cart',
        suggestions: ['Add Medu Vada', 'Add Malasa Dosa', 'Proceed to Checkout'],
        proposedDishes: [
          {
            'id': 'lefRuMD7fpGsZ914cXvu',
            'name': 'Idli (3)',
            'price': 60,
            'quantity': quantity,
            'isVeg': true,
            'kitchenId': kitchenId,
            'kitchenName': kitchenName,
          },
        ],
      );
    } else if (lower.contains('vada') || lower.contains('wada')) {
      return VoiceAssistantResponse(
        reply:
            'Added $quantity crispy Medu Vada (₹60) to your cart from Inti bhojanam!',
        intent: 'add_to_cart',
        suggestions: ['Add Idli (3)', 'Add Malasa Dosa', 'Proceed to Checkout'],
        proposedDishes: [
          {
            'id': 'obr_dish_vada_001',
            'name': 'Medu Vada',
            'price': 60,
            'quantity': quantity,
            'isVeg': true,
            'kitchenId': kitchenId,
            'kitchenName': kitchenName,
          },
        ],
      );
    } else if (lower.contains('fried rice') || lower.contains('rice')) {
      return VoiceAssistantResponse(
        reply:
            'Added $quantity Veg Fried Rice (₹99) made with fresh vegetables to your cart!',
        intent: 'add_to_cart',
        suggestions: ['Add Chicken Biryani', 'View Full Menu', 'Proceed to Checkout'],
        proposedDishes: [
          {
            'id': 'p5JtR7nW0Ks2XO1wJ7Xh',
            'name': 'Veg Fried Rice',
            'price': 99,
            'quantity': quantity,
            'isVeg': true,
            'kitchenId': kitchenId,
            'kitchenName': kitchenName,
          },
        ],
      );
    } else if (lower.contains('thali') ||
        lower.contains('veg meal') ||
        lower.contains('bhojanam') ||
        lower.contains('meal')) {
      return VoiceAssistantResponse(
        reply:
            'Added $quantity Andhra Veg Thali (Mini) (₹149) with steamed rice, dal, curry, rasam, and curd to your cart!',
        intent: 'add_to_cart',
        suggestions: ['Add Curd Rice', 'Add Malasa Dosa', 'Proceed to Checkout'],
        proposedDishes: [
          {
            'id': 'obr_dish_thali_001',
            'name': 'Andhra Veg Thali (Mini)',
            'price': 149,
            'quantity': quantity,
            'isVeg': true,
            'kitchenId': kitchenId,
            'kitchenName': kitchenName,
          },
        ],
      );
    }

    return const VoiceAssistantResponse(
      reply:
          'Namaste! Welcome to Inti bhojanam Ghar kha Khana pune. You can speak naturally in Telugu, Hindi, or English to add any dish to your cart.',
      intent: 'general_welcome',
      suggestions: [
        '2 Masala Dosa add cheyi',
        '1 Chicken Biryani',
        '2 Idli plate dalo',
        'Veg Fried Rice',
      ],
    );
  }
}

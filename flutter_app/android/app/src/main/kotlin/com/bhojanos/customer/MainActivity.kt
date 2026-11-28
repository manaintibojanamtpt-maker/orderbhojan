package com.bhojanos.customer

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.Locale

class MainActivity : FlutterActivity(), TextToSpeech.OnInitListener {
    private val CHANNEL = "com.bhojanos.customer/platform"
    private val AUDIO_STREAM_CHANNEL = "com.bhojanos.customer/pcm_audio_stream"
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var pendingSpeechResult: MethodChannel.Result? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private val SPEECH_REQUEST_CODE = 0xB007
    private val MIC_PERMISSION_REQUEST_CODE = 0x0042

    // AudioRecord PCM streaming (16kHz, 16-bit Mono, Little-Endian)
    private var audioRecord: AudioRecord? = null
    private var isRecording = false
    private var recordingThread: Thread? = null
    private var audioEventSink: EventChannel.EventSink? = null

    // Authentic Sarvam Bulbul Aparna Audio Player
    private var sarvamMediaPlayer: MediaPlayer? = null
    @Volatile
    private var isPlayingSarvamAudio = false
    private var activePlaybackResult: MethodChannel.Result? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var platformMethodChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Initialize Android Text-To-Speech engine
        tts = TextToSpeech(this, this)

        // Setup PCM Audio Stream EventChannel
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_STREAM_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    audioEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    stopAudioRecording()
                    audioEventSink = null
                }
            }
        )

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        platformMethodChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "launchDialer" -> {
                    val phone = call.argument<String>("phone") ?: ""
                    try {
                        val intent = Intent(Intent.ACTION_DIAL, Uri.parse("tel:$phone"))
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("DIALER_ERROR", e.message, null)
                    }
                }
                "openExternalUrl" -> {
                    val rawUrl = call.argument<String>("url")?.trim() ?: ""
                    val parsed = Uri.parse(rawUrl)
                    if (parsed.scheme?.lowercase() != "https" || parsed.host.isNullOrEmpty()) {
                        result.error("INVALID_URL", "Only https:// URLs are allowed", null)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, parsed)
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("URL_LAUNCH_ERROR", e.message, null)
                        }
                    }
                }
                "checkMicrophonePermission" -> {
                    val granted = checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
                    result.success(if (granted) "granted" else "denied")
                }
                "requestMicrophonePermission" -> {
                    if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                        result.success("granted")
                    } else {
                        pendingPermissionResult = result
                        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), MIC_PERMISSION_REQUEST_CODE)
                    }
                }
                "openAppSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.fromParts("package", packageName, null)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_ERROR", e.localizedMessage, null)
                    }
                }
                "startAudioRecording" -> {
                    if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                        result.error("PERMISSION_DENIED", "RECORD_AUDIO permission not granted", null)
                        return@setMethodCallHandler
                    }
                    val started = startAudioRecording()
                    if (started) {
                        result.success(true)
                    } else {
                        result.error("RECORD_INIT_FAILED", "Failed to initialize AudioRecord at 16000Hz", null)
                    }
                }
                "stopAudioRecording" -> {
                    stopAudioRecording()
                    result.success(true)
                }
                "playSarvamAudio" -> {
                    val audioBytes = call.argument<ByteArray>("audioBytes")
                    if (audioBytes != null && audioBytes.isNotEmpty()) {
                        playSarvamAudio(audioBytes, result)
                    } else {
                        result.error("INVALID_AUDIO", "audioBytes were null or empty", null)
                    }
                }
                "stopSarvamAudio" -> {
                    stopSarvamAudio()
                    result.success(true)
                }
                "launchUpiIntent" -> {
                    val upiUrl = call.argument<String>("upiUrl")
                    if (upiUrl != null) {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(upiUrl))
                            val chooser = Intent.createChooser(intent, "Pay using UPI App")
                            startActivity(chooser)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INTENT_ERROR", e.localizedMessage, null)
                        }
                    } else {
                        result.error("INVALID_URL", "UPI URL was null", null)
                    }
                }
                "speak" -> {
                    val text = call.argument<String>("text")
                    val lang = call.argument<String>("lang") ?: "en-IN"
                    if (text != null && ttsReady && tts != null) {
                        try {
                            val loc = when (lang.lowercase()) {
                                "te", "te-in" -> Locale("te", "IN")
                                "hi", "hi-in" -> Locale("hi", "IN")
                                else -> Locale("en", "IN")
                            }
                            tts?.language = loc
                            try {
                                val availableVoices = tts?.voices
                                val isMaleVoice: (String) -> Boolean = { vName ->
                                    val l = vName.lowercase()
                                    l.contains("-ena") || l.contains("-enb") || l.contains("-enc") ||
                                    l.contains("-tem") || l.contains("-tea") || l.contains("-teb") ||
                                    l.contains("-hia") || l.contains("-hib") || l.contains("-hic") ||
                                    l.contains("male") || l.contains("man") || l.contains("boy")
                                }

                                // 1. Prioritize authentic Indic female voices (Google Neural, Wavenet, high-quality)
                                val aparnaVoice = availableVoices?.firstOrNull { v ->
                                    v.locale.language == loc.language && !isMaleVoice(v.name) &&
                                    (v.name.contains("en-in-x-end", ignoreCase = true) ||
                                     v.name.contains("en-in-x-ene", ignoreCase = true) ||
                                     v.name.contains("en-in-x-cfl", ignoreCase = true) ||
                                     v.name.contains("en-in-x-cfh", ignoreCase = true) ||
                                     v.name.contains("en-in-x-dfd", ignoreCase = true) ||
                                     v.name.contains("te-in-x-tfe", ignoreCase = true) ||
                                     v.name.contains("te-in-x-tfg", ignoreCase = true) ||
                                     v.name.contains("te-in-x-teg", ignoreCase = true) ||
                                     v.name.contains("te-in-x-tei", ignoreCase = true) ||
                                     v.name.contains("hi-in-x-hid", ignoreCase = true) ||
                                     v.name.contains("hi-in-x-hie", ignoreCase = true) ||
                                     v.name.contains("hi-in-x-hif", ignoreCase = true) ||
                                     v.name.contains("female", ignoreCase = true) ||
                                     v.name.contains("woman", ignoreCase = true) ||
                                     v.name.contains("aparna", ignoreCase = true) ||
                                     v.name.contains("kavitha", ignoreCase = true))
                                } ?: availableVoices?.firstOrNull { v ->
                                    v.locale.language == loc.language && !isMaleVoice(v.name)
                                } ?: availableVoices?.firstOrNull { v ->
                                    !isMaleVoice(v.name) &&
                                    (v.name.contains("en-in-x-end", ignoreCase = true) ||
                                     v.name.contains("te-in-x-tfe", ignoreCase = true) ||
                                     v.name.contains("female", ignoreCase = true) ||
                                     v.name.contains("woman", ignoreCase = true))
                                }

                                if (aparnaVoice != null) {
                                    tts?.voice = aparnaVoice
                                }
                            } catch (_: Exception) {}
                            // Genuine natural prosody without artificial pitch shifting
                            tts?.setPitch(1.0f)
                            tts?.setSpeechRate(1.0f)
                            stopSarvamAudio()
                            tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "OB_VOICE_AI")
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("TTS_ERROR", e.localizedMessage, null)
                        }
                    } else {
                        result.success(false)
                    }
                }
                "stopSpeaking" -> {
                    stopSarvamAudio()
                    tts?.stop()
                    result.success(true)
                }
                "isSpeechRecognitionAvailable" -> {
                    val available = SpeechRecognizer.isRecognitionAvailable(this)
                    result.success(available)
                }
                "startListening" -> {
                    if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                        result.error("PERMISSION_DENIED", "RECORD_AUDIO permission not granted", null)
                        return@setMethodCallHandler
                    }
                    if (!SpeechRecognizer.isRecognitionAvailable(this)) {
                        result.error("RECOGNIZER_UNAVAILABLE", "Speech recognizer is unavailable on this device", null)
                        return@setMethodCallHandler
                    }
                    // Prevent concurrent microphone and audio playback conflicts
                    stopAudioRecording()
                    stopSarvamAudio()
                    tts?.stop()

                    pendingSpeechResult?.error("CANCELLED", "New speech recognition turn started", null)
                    pendingSpeechResult = result

                    val requestedLang = call.argument<String>("lang")
                    val resolvedLang = when (requestedLang?.lowercase()) {
                        "te", "te-in" -> "te-IN"
                        "hi", "hi-in" -> "hi-IN"
                        else -> "en-IN"
                    }

                    val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                        putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                        putExtra(RecognizerIntent.EXTRA_LANGUAGE, resolvedLang)
                        putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, resolvedLang)
                        putExtra(RecognizerIntent.EXTRA_PROMPT, "Speak what you want to order (e.g. 2 Masala Dosa add cheyi)...")
                        putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                    }
                    try {
                        startActivityForResult(intent, SPEECH_REQUEST_CODE)
                    } catch (e: Exception) {
                        pendingSpeechResult?.error("STT_ERROR", e.localizedMessage, null)
                        pendingSpeechResult = null
                    }
                }
                "getCurrentLocation" -> {
                    try {
                        val finePerm = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
                        val coarsePerm = checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                        if (!finePerm && !coarsePerm) {
                            requestPermissions(arrayOf(
                                Manifest.permission.ACCESS_FINE_LOCATION,
                                Manifest.permission.ACCESS_COARSE_LOCATION
                            ), 0xC001)
                            result.error("PERMISSION_DENIED", "Location permission requested", null)
                            return@setMethodCallHandler
                        }
                        val locationManager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
                        val hasGps = locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER)
                        val hasNetwork = locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
                        if (!hasGps && !hasNetwork) {
                            result.error("GPS_DISABLED", "Location services are turned off", null)
                            return@setMethodCallHandler
                        }
                        val lastGps = if (hasGps && finePerm) locationManager.getLastKnownLocation(LocationManager.GPS_PROVIDER) else null
                        val lastNet = if (hasNetwork) locationManager.getLastKnownLocation(LocationManager.NETWORK_PROVIDER) else null
                        val loc = lastGps ?: lastNet
                        if (loc != null) {
                            result.success(mapOf(
                                "lat" to loc.latitude,
                                "lng" to loc.longitude,
                                "accuracy" to loc.accuracy
                            ))
                        } else {
                            result.error("GPS_UNAVAILABLE", "Could not obtain GPS fix", null)
                        }
                    } catch (e: Exception) {
                        result.error("LOCATION_ERROR", e.localizedMessage, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    @Synchronized
    private fun startAudioRecording(): Boolean {
        // Instant barge-in: cancel and release any active Aparna speech playback immediately
        stopSarvamAudio()
        if (isRecording) return true
        val sampleRate = 16000
        val channelConfig = AudioFormat.CHANNEL_IN_MONO
        val audioFormat = AudioFormat.ENCODING_PCM_16BIT
        val minBufferSize = AudioRecord.getMinBufferSize(sampleRate, channelConfig, audioFormat)
        if (minBufferSize == AudioRecord.ERROR || minBufferSize == AudioRecord.ERROR_BAD_VALUE) {
            return false
        }

        // 100ms chunk = 1600 samples = 3200 bytes
        val chunkSize = 3200
        val bufferSize = Math.max(minBufferSize, chunkSize * 2)

        try {
            audioRecord = AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                sampleRate,
                channelConfig,
                audioFormat,
                bufferSize
            )

            if (audioRecord?.state != AudioRecord.STATE_INITIALIZED) {
                audioRecord?.release()
                audioRecord = null
                return false
            }

            audioRecord?.startRecording()
            isRecording = true

            recordingThread = Thread({
                val buffer = ByteArray(chunkSize)
                while (isRecording && audioRecord != null) {
                    val readBytes = audioRecord?.read(buffer, 0, buffer.size) ?: -1
                    if (readBytes > 0) {
                        val chunk = buffer.copyOf(readBytes)
                        runOnUiThread {
                            if (isRecording) {
                                audioEventSink?.success(chunk)
                            }
                        }
                    }
                }
            }, "OB-PcmAudioRecorder").apply {
                priority = Thread.MAX_PRIORITY
                start()
            }

            return true
        } catch (e: Exception) {
            stopAudioRecording()
            return false
        }
    }

    @Synchronized
    private fun abandonAudioFocus() {
        try {
            val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
                audioFocusRequest = null
            } else {
                @Suppress("DEPRECATION")
                audioManager.abandonAudioFocus(null)
            }
        } catch (_: Exception) {}
    }

    @Synchronized
    private fun playSarvamAudio(audioBytes: ByteArray, result: MethodChannel.Result) {
        try {
            // Halt any microphone recording so voice communication mode does not suppress playback
            stopAudioRecording()
            stopSarvamAudio()
            tts?.stop()

            val tempFile = File.createTempFile("sarvam_aparna_", ".wav", cacheDir)
            FileOutputStream(tempFile).use { fos ->
                fos.write(audioBytes)
                fos.flush()
            }
            tempFile.deleteOnExit()

            activePlaybackResult = result

            val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build()

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val afr = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                    .setAudioAttributes(audioAttributes)
                    .setAcceptsDelayedFocusGain(false)
                    .build()
                audioFocusRequest = afr
                audioManager.requestAudioFocus(afr)
            } else {
                @Suppress("DEPRECATION")
                audioManager.requestAudioFocus(null, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            }

            val player = MediaPlayer()
            sarvamMediaPlayer = player

            player.setAudioAttributes(audioAttributes)
            player.setVolume(1.0f, 1.0f)
            player.setDataSource(tempFile.absolutePath)
            player.setOnPreparedListener { mp ->
                isPlayingSarvamAudio = true
                mp.start()
                runOnUiThread {
                    platformMethodChannel?.invokeMethod("onSarvamAudioStarted", null)
                }
            }
            player.setOnCompletionListener { mp ->
                isPlayingSarvamAudio = false
                abandonAudioFocus()
                try {
                    tempFile.delete()
                } catch (_: Exception) {}
                try {
                    mp.release()
                } catch (_: Exception) {}
                if (sarvamMediaPlayer === mp) {
                    sarvamMediaPlayer = null
                }
                runOnUiThread {
                    platformMethodChannel?.invokeMethod("onSarvamAudioCompleted", null)
                    activePlaybackResult?.success(true)
                    activePlaybackResult = null
                }
            }
            player.setOnErrorListener { mp, what, extra ->
                isPlayingSarvamAudio = false
                abandonAudioFocus()
                try {
                    tempFile.delete()
                } catch (_: Exception) {}
                try {
                    mp.release()
                } catch (_: Exception) {}
                if (sarvamMediaPlayer === mp) {
                    sarvamMediaPlayer = null
                }
                runOnUiThread {
                    platformMethodChannel?.invokeMethod("onSarvamAudioCompleted", null)
                    activePlaybackResult?.error("PLAYBACK_ERROR", "MediaPlayer error: $what, extra: $extra", null)
                    activePlaybackResult = null
                }
                true
            }
            player.prepareAsync()
        } catch (e: Exception) {
            isPlayingSarvamAudio = false
            abandonAudioFocus()
            try {
                activePlaybackResult?.error("PLAYBACK_FAILED", e.localizedMessage, null)
            } catch (_: Exception) {}
            activePlaybackResult = null
        }
    }

    @Synchronized
    private fun stopSarvamAudio() {
        isPlayingSarvamAudio = false
        abandonAudioFocus()
        try {
            sarvamMediaPlayer?.apply {
                if (isPlaying) {
                    stop()
                }
                release()
            }
        } catch (_: Exception) {}
        sarvamMediaPlayer = null
        runOnUiThread {
            platformMethodChannel?.invokeMethod("onSarvamAudioCompleted", null)
            activePlaybackResult?.success(false)
            activePlaybackResult = null
        }
    }

    @Synchronized
    private fun stopAudioRecording() {
        isRecording = false
        try {
            recordingThread?.interrupt()
            recordingThread = null
            audioRecord?.stop()
            audioRecord?.release()
            audioRecord = null
        } catch (_: Exception) {}
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == MIC_PERMISSION_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(if (granted) "granted" else "denied")
            pendingPermissionResult = null
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == SPEECH_REQUEST_CODE) {
            if (resultCode == Activity.RESULT_OK && data != null) {
                val results = data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                val spokenText = results?.firstOrNull() ?: ""
                pendingSpeechResult?.success(spokenText)
            } else {
                pendingSpeechResult?.success("")
            }
            pendingSpeechResult = null
        }
    }

    override fun onInit(status: Int) {
        if (status == TextToSpeech.SUCCESS) {
            tts?.language = Locale("en", "IN")
            ttsReady = true
            tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(utteranceId: String?) {
                    runOnUiThread {
                        platformMethodChannel?.invokeMethod("onSarvamAudioStarted", null)
                    }
                }

                override fun onDone(utteranceId: String?) {
                    runOnUiThread {
                        platformMethodChannel?.invokeMethod("onSarvamAudioCompleted", null)
                    }
                }

                @Deprecated("Deprecated in Java")
                override fun onError(utteranceId: String?) {
                    runOnUiThread {
                        platformMethodChannel?.invokeMethod("onSarvamAudioCompleted", null)
                    }
                }

                override fun onError(utteranceId: String?, errorCode: Int) {
                    runOnUiThread {
                        platformMethodChannel?.invokeMethod("onSarvamAudioCompleted", null)
                    }
                }
            })
        }
    }

    override fun onPause() {
        stopAudioRecording()
        stopSarvamAudio()
        super.onPause()
    }

    override fun onDestroy() {
        stopAudioRecording()
        stopSarvamAudio()
        tts?.stop()
        tts?.shutdown()
        super.onDestroy()
    }
}

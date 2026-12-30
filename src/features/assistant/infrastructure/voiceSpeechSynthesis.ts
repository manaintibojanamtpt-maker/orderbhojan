import { AssistantApiError } from '../types';

export type SpeechSynthesisUtteranceLike = {
  text: string;
  lang: string;
  rate: number;
  onend: ((ev?: unknown) => void) | null;
  onerror: ((ev?: unknown) => void) | null;
  voice?: SpeechSynthesisVoice | unknown;
};

export type SpeechSynthesisLike = {
  speaking: boolean;
  cancel: () => void;
  speak: (utterance: SpeechSynthesisUtteranceLike) => void;
  getVoices?: () => Array<SpeechSynthesisVoice | unknown>;
};

export type SpeechSynthesisFactory = () => SpeechSynthesisLike | null;
export type UtteranceFactory = (text: string) => SpeechSynthesisUtteranceLike;

import { Capacitor } from '@capacitor/core';
import { loadFeatureFlags } from '../../../featureFlags/flags';
import { getAppConfig } from '@/config';
import { getMarketplaceAuthTokenProvider } from '@/marketplace-api';
import { trackEvent } from '@/telemetry';

async function getNativeTTS() {
  try {
    const mod = await import('@capacitor-community/text-to-speech');
    return mod.TextToSpeech;
  } catch {
    return null;
  }
}

function getDefaultSynthesisFactory(): SpeechSynthesisFactory {
  return () => {
    if (Capacitor.isNativePlatform()) {
      return {
        get speaking() {
          return false;
        },
        cancel: () => {
          void getNativeTTS().then((tts) => tts?.stop().catch(console.error));
        },
        speak: async (utterance) => {
          try {
            const tts = await getNativeTTS();
            if (!tts) {
              console.warn('Native TextToSpeech plugin not found');
              return;
            }

            // Find female voice index if available
            let selectedVoiceIndex: number | undefined;
            try {
              const supported = await tts.getSupportedVoices();
              const voices = supported.voices || [];
              const femaleIdx = voices.findIndex((v) =>
                (v.lang.toLowerCase().startsWith(utterance.lang.slice(0, 2).toLowerCase()) || v.lang.toLowerCase().startsWith('en')) &&
                (/female|woman|girl|aparna|ishita|zira|samantha/i.test(v.name) || v.name.includes('-x-cf'))
              );
              if (femaleIdx >= 0) selectedVoiceIndex = femaleIdx;
            } catch {
              /* ignore voice lookup failure */
            }

            // Primary attempt with requested language and pleasant pitch
            try {
              await tts.speak({
                text: utterance.text,
                lang: utterance.lang,
                rate: utterance.rate,
                pitch: 1.05,
                voice: selectedVoiceIndex,
              });
              utterance.onend?.(undefined);
              return;
            } catch (langErr) {
              console.warn('[Native TTS] Target language failed, falling back to en-IN for audible delivery:', langErr);
              // Fallback to en-IN so speech is NEVER silently dropped
              await tts.speak({
                text: utterance.text,
                lang: 'en-IN',
                rate: utterance.rate,
                pitch: 1.05,
              });
              utterance.onend?.(undefined);
              return;
            }
          } catch (err) {
            console.error('Native TTS error:', err);
            utterance.onerror?.(err);
          }
        },
      };
    }

    if (typeof window === 'undefined' || !window.speechSynthesis) return null;
    const synth = window.speechSynthesis;
    return {
      get speaking() {
        return synth.speaking;
      },
      cancel: () => {
        synth.cancel();
      },
      speak: (utterance) => {
        if (typeof SpeechSynthesisUtterance === 'undefined') {
          throw new AssistantApiError({
            code: 'AI_TTS_UNSUPPORTED',
            message: 'Speech synthesis is not available on this device/browser.',
            retryable: false,
          });
        }
        
        const native = new SpeechSynthesisUtterance(utterance.text);
        native.lang = utterance.lang;
        native.rate = utterance.rate;
        native.onend = () => utterance.onend?.(undefined);
        native.onerror = () => utterance.onerror?.(undefined);

        const trySpeak = (voices: SpeechSynthesisVoice[]) => {
          if (voices.length > 0) {
            const langPrefix = utterance.lang.split('-')[0].toLowerCase();
            const matchedVoice =
              voices.find((v) => v.lang.toLowerCase() === utterance.lang.toLowerCase() && /female|woman|girl|aparna|ishita|zira|samantha/i.test(v.name)) ||
              voices.find((v) => v.lang.toLowerCase() === utterance.lang.toLowerCase()) ||
              voices.find((v) => v.lang.toLowerCase().startsWith(langPrefix) && /female|woman|girl|aparna|ishita|zira|samantha/i.test(v.name)) ||
              voices.find((v) => v.lang.toLowerCase().startsWith(langPrefix));
            if (matchedVoice) {
              native.voice = matchedVoice;
            }
          }
          synth.speak(native);
        };
        const voices = synth.getVoices();
        if (voices.length > 0) {
          trySpeak(voices);
        } else {
          // Wait for voiceschanged, with fallback timeout
          let fired = false;
          const onVoicesChanged = () => {
            if (fired) return;
            fired = true;
            trySpeak(synth.getVoices());
          };
          window.speechSynthesis.onvoiceschanged = onVoicesChanged;
          setTimeout(() => {
            if (!fired) {
              fired = true;
              trySpeak(synth.getVoices());
            }
          }, 600);
        }
      },
    };
  };
}

function getDefaultUtteranceFactory(defaultLang: string = 'en-IN'): UtteranceFactory {
  return (text: string) => ({
    text,
    lang: defaultLang,
    rate: 1,
    onend: null,
    onerror: null,
  });
}

export function isSpeechSynthesisAvailable(
  createSynthesis: SpeechSynthesisFactory = getDefaultSynthesisFactory(),
): boolean {
  return createSynthesis() !== null;
}

let sharedAudioContext: AudioContext | null = null;

export function unlockAudioContext(): void {
  if (typeof window === 'undefined') return;
  try {
    if (!sharedAudioContext) {
      const AudioContextClass =
        window.AudioContext ||
        (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
      if (AudioContextClass) {
        sharedAudioContext = new AudioContextClass();
      }
    }
    if (sharedAudioContext) {
      if (sharedAudioContext.state === 'suspended') {
        sharedAudioContext.resume().catch(console.warn);
      }
      // Play 1 silent sample to unlock iOS Safari audio playback session
      const buffer = sharedAudioContext.createBuffer(1, 1, 22050);
      const source = sharedAudioContext.createBufferSource();
      source.buffer = buffer;
      source.connect(sharedAudioContext.destination);
      source.start(0);
    }
  } catch (err) {
    console.warn('[AudioContext unlock warning]', err);
  }
}

async function speakCloudTts(text: string, lang?: string, signal?: AbortSignal, onFirstAudio?: () => void): Promise<void> {
  const t0 = performance.now();
  const apiUrl = getAppConfig().marketplaceApiBaseUrl.replace(/\/$/, '');
  const tokenProvider = getMarketplaceAuthTokenProvider();
  const token = tokenProvider ? await tokenProvider() : null;

  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
  };
  if (token) {
    headers['Authorization'] = `Bearer ${token}`;
  }

  const response = await fetch(`${apiUrl}/api/voice/tts`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      text,
      lang: (lang ?? 'en-IN'),
      voiceId: (lang ?? 'en-IN').toLowerCase().startsWith('te') ? 'kavitha' : 'ishita',
    }),
    signal,
  });

  if (!response.ok) {
    throw new Error(`Cloud TTS failed with status ${response.status}`);
  }

  const arrayBuffer = await response.arrayBuffer();

  // Primary: Web Audio API (with auto-resume)
  try {
    if (!sharedAudioContext) {
      const AudioContextClass =
        typeof window !== 'undefined'
          ? window.AudioContext ||
            (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext
          : null;
      if (AudioContextClass) {
        sharedAudioContext = new AudioContextClass();
      }
    }

    if (sharedAudioContext) {
      if (sharedAudioContext.state === 'suspended') {
        await sharedAudioContext.resume().catch(console.warn);
      }

      const audioBuffer = await sharedAudioContext.decodeAudioData(arrayBuffer.slice(0));
      console.info('[VoiceTTS] Stream ready. Latency=' + Math.round(performance.now() - t0) + 'ms Bytes=' + arrayBuffer.byteLength);
      return await new Promise<void>((resolve, reject) => {
        if (!sharedAudioContext) return resolve();
        const source = sharedAudioContext.createBufferSource();
        source.buffer = audioBuffer;
        source.connect(sharedAudioContext.destination);

        const onAbort = () => {
          try {
            source.stop();
            source.disconnect();
          } catch {}
          reject(new AssistantApiError({ code: 'AI_TTS_ABORTED', message: 'Aborted', retryable: false }));
        };

        if (signal) signal.addEventListener('abort', onAbort, { once: true });
        source.onended = () => {
          if (signal) signal.removeEventListener('abort', onAbort);
          try {
            source.disconnect();
          } catch {}
          resolve();
        };
        source.start(0);
      });
    }
  } catch (webAudioErr) {
    console.warn('[Voice TTS] WebAudio decode/play failed, falling back to HTML5 Audio:', webAudioErr);
  }

  // Fallback: HTML5 Audio element with Blob URL (reliable across mobile browsers)
  return new Promise<void>((resolve, reject) => {
    try {
      const blob = new Blob([arrayBuffer], { type: 'audio/wav' });
      const url = URL.createObjectURL(blob);
      const audio = new Audio(url);
      audio.onplay = () => onFirstAudio?.();

      const onAbort = () => {
        audio.pause();
        audio.src = '';
        URL.revokeObjectURL(url);
        reject(new AssistantApiError({ code: 'AI_TTS_ABORTED', message: 'Aborted', retryable: false }));
      };

      if (signal) signal.addEventListener('abort', onAbort, { once: true });

      audio.onended = () => {
        if (signal) signal.removeEventListener('abort', onAbort);
        URL.revokeObjectURL(url);
        resolve();
      };
      audio.onerror = () => {
        if (signal) signal.removeEventListener('abort', onAbort);
        URL.revokeObjectURL(url);
        reject(new Error(`HTML5 Audio playback failed: ${audio.error?.message || 'unknown'}`));
      };

      void audio.play().catch(reject);
    } catch (fallbackErr) {
      reject(fallbackErr);
    }
  });
}

/**
 * Optional TTS confirmation — speaks reply text only.
 * Injectable for tests. Never triggers cart/checkout actions.
 */
export async function speakVoiceConfirmation(params: {
  readonly text: string;
  readonly lang?: string;
  readonly createSynthesis?: SpeechSynthesisFactory;
  readonly createUtterance?: UtteranceFactory;
  readonly signal?: AbortSignal;
  readonly onTiming?: (timings: { readonly ttsStartMs: number; readonly ttsTotalMs: number }) => void;
  readonly onFirstAudio?: () => void;
}): Promise<void> {
  if (params.signal?.aborted) {
    throw new AssistantApiError({
      code: 'AI_TTS_ABORTED',
      message: 'Speech confirmation was aborted.',
      retryable: false,
    });
  }

  const text = params.text.trim();
  if (!text) {
    throw new AssistantApiError({
      code: 'AI_TTS_EMPTY',
      message: 'Nothing to speak.',
      retryable: false,
    });
  }

  const ttsStartMs = Date.now();

  const flags = loadFeatureFlags();
  // Language auto-detection for natural Indian prosody & phonetics
  let targetLang = params.lang ?? 'en-IN';
  if (/[\u0C00-\u0C7F]/.test(text) || /\b(telugu|matladu|cheyi|rendu|kavali|dosa|bhojanam|namaskaram)\b/i.test(text)) {
    targetLang = 'te-IN';
  } else if (
    (/\b(marathi|nako|pahije|dya|krupaya)\b/i.test(text) || (/[\u0900-\u097F]/.test(text) && targetLang.toLowerCase().startsWith('mr')))
  ) {
    targetLang = 'mr-IN';
  } else if (/[\u0900-\u097F]/.test(text) || /\b(hindi|namaste|chahiye|karo|batao)\b/i.test(text)) {
    targetLang = 'hi-IN';
  } else if (/[\u0B80-\u0BFF]/.test(text)) {
    targetLang = 'ta-IN';
  } else if (/[\u0C80-\u0CFF]/.test(text)) {
    targetLang = 'kn-IN';
  }

  // High-fidelity Cloud TTS (Sarvam Bulbul v3) provides natural voice modulation and clarity.
  // We prioritize Cloud TTS whenever running in the browser, falling back to local synthesis only on error or test mocks.
  const isTestMock = Boolean(params.createSynthesis);
  const cloudTtsEnabled =
    !isTestMock &&
    typeof window !== 'undefined' &&
    flags.FF_OB_AI_CLOUD_TTS !== false;

  if (params.signal?.aborted) {
    throw new AssistantApiError({
      code: 'AI_TTS_ABORTED',
      message: 'Speech confirmation was aborted.',
      retryable: false,
    });
  }

  // On native Android/Capacitor, local on-device TTS (@capacitor-community/text-to-speech)
  // executes in < 80ms without cloud network latency or data transfer overhead.
  const isNative = Capacitor.isNativePlatform();
  if (isNative && !isTestMock) {
    try {
      const nativeSynth = (params.createSynthesis ?? getDefaultSynthesisFactory())();
      if (nativeSynth) {
        await new Promise<void>((resolve, reject) => {
          let settled = false;
          const finish = (fn: () => void) => {
            if (settled) return;
            settled = true;
            params.signal?.removeEventListener('abort', onAbort);
            fn();
          };

          const onAbort = () => {
            try {
              nativeSynth.cancel();
            } catch {
              // ignore
            }
            finish(() =>
              reject(
                new AssistantApiError({
                  code: 'AI_TTS_ABORTED',
                  message: 'Speech confirmation was aborted.',
                  retryable: false,
                }),
              ),
            );
          };

          if (params.signal?.aborted) {
            onAbort();
            return;
          }

          params.signal?.addEventListener('abort', onAbort, { once: true });

          const createUtt = params.createUtterance ?? getDefaultUtteranceFactory(targetLang);
          const utt = createUtt(text.slice(0, 500));
          utt.lang = targetLang;
          utt.onend = () => {
            params.onTiming?.({ ttsStartMs, ttsTotalMs: Date.now() - ttsStartMs });
            finish(() => resolve());
          };
          utt.onerror = (e) =>
            finish(() =>
              reject(
                e instanceof Error
                  ? e
                  : new AssistantApiError({
                      code: 'AI_TTS_ERROR',
                      message: 'Native speech synthesis failed.',
                      retryable: true,
                    }),
              ),
            );
          params.onFirstAudio?.();
          try {
            if (nativeSynth.speaking) nativeSynth.cancel();
          } catch {
            // ignore
          }
          nativeSynth.speak(utt);
        });
        return;
      }
    } catch (nativeErr) {
      if (
        params.signal?.aborted ||
        (nativeErr instanceof AssistantApiError && nativeErr.code === 'AI_TTS_ABORTED')
      ) {
        throw nativeErr;
      }
      console.warn('[Voice TTS] Native device TTS failed, falling back to cloud:', nativeErr);
    }
  }

  if (cloudTtsEnabled) {
    try {
      await speakCloudTts(text, targetLang, params.signal, params.onFirstAudio);
      params.onTiming?.({ ttsStartMs, ttsTotalMs: Date.now() - ttsStartMs });
      return;
    } catch (err) {
      console.warn('[Voice TTS] Cloud fallback to native:', err);
      trackEvent({
        name: 'cloud_tts_fallback',
        properties: {
          error_message: err instanceof Error ? err.message : String(err),
        },
      });
    }
  }

  const createSynthesis = params.createSynthesis ?? getDefaultSynthesisFactory();
  const createUtterance = params.createUtterance ?? getDefaultUtteranceFactory(params.lang ?? 'en-IN');
  const synth = createSynthesis();
  if (!synth) {
    // If no native TTS, try cloud as a last resort before failing
    if (!cloudTtsEnabled && typeof window !== 'undefined') {
       try {
         await speakCloudTts(text, params.lang, params.signal);
         return;
       } catch {
         // ignore
       }
    }
    throw new AssistantApiError({
      code: 'AI_TTS_UNSUPPORTED',
      message: 'Speech synthesis is not available on this device/browser.',
      retryable: false,
    });
  }

  const utterance = createUtterance(text.slice(0, 500));
  utterance.lang = targetLang;
  utterance.rate = 1;

  let voices = synth.getVoices ? synth.getVoices() : [];
  if (voices.length === 0 && typeof window !== 'undefined' && 'speechSynthesis' in window) {
    await new Promise<void>((resolve) => {
      let resolved = false;
      const timeout = setTimeout(() => {
        if (!resolved) {
          resolved = true;
          resolve();
        }
      }, 500); // give it up to 500ms to load voices
      window.speechSynthesis.onvoiceschanged = () => {
        if (!resolved) {
          resolved = true;
          clearTimeout(timeout);
          resolve();
        }
      };
    });
    voices = synth.getVoices ? synth.getVoices() : [];
  }

  if (voices.length > 0) {
    const primaryLang = targetLang.split('-')[0].toLowerCase();
    // 1. Try exact match (e.g. te-IN)
    // 2. Try primary language match (e.g. te)
    // 3. Try to find any "Google" voice for that language if available
    const voice = 
      voices.find(v => (v as SpeechSynthesisVoice).lang?.toLowerCase() === targetLang.toLowerCase()) || 
      voices.find(v => (v as SpeechSynthesisVoice).lang?.toLowerCase().startsWith(primaryLang)) ||
      voices.find(v => (v as SpeechSynthesisVoice).name?.toLowerCase().includes('google') && (v as SpeechSynthesisVoice).lang?.toLowerCase().startsWith(primaryLang));
    if (voice) {
      utterance.voice = voice;
    } else {
      // No native voice installed for this language!
      // Native TTS will likely stay silent or speak garbage.
      // Force fallback to Cloud TTS.
      if (!cloudTtsEnabled && typeof window !== 'undefined') {
        try {
          await speakCloudTts(text, params.lang, params.signal);
          return;
        } catch {
          // ignore, will try native as absolute last resort
        }
      }
    }
  }

  return new Promise<void>((resolve, reject) => {
    let settled = false;
  const finish = (fn: () => void) => {
    if (settled) return;
    settled = true;
    params.signal?.removeEventListener('abort', onAbort);
    const ttsTotalMs = Date.now() - ttsStartMs;
    params.onTiming?.({ ttsStartMs, ttsTotalMs });
    fn();
  };

    const onAbort = () => {
      try {
        synth.cancel();
      } catch {
        // ignore
      }
      finish(() =>
        reject(
          new AssistantApiError({
            code: 'AI_TTS_ABORTED',
            message: 'Speech confirmation was aborted.',
            retryable: false,
          }),
        ),
      );
    };

    params.signal?.addEventListener('abort', onAbort, { once: true });

    utterance.onend = () => finish(() => resolve());
    utterance.onerror = () =>
      finish(() =>
        reject(
          new AssistantApiError({
            code: 'AI_TTS_ERROR',
            message: 'Speech synthesis failed.',
            retryable: true,
          }),
        ),
      );

    try {
      if (synth.speaking) synth.cancel();
      synth.speak(utterance);
    } catch (error) {
      finish(() =>
        reject(
          error instanceof AssistantApiError
            ? error
            : new AssistantApiError({
                code: 'AI_TTS_ERROR',
                message: error instanceof Error ? error.message : 'Failed to speak confirmation',
                retryable: false,
              }),
        ),
      );
    }
  });
}

export function cancelAllVoiceSpeech(): void {
  try {
    if (typeof window !== 'undefined' && 'speechSynthesis' in window && window.speechSynthesis) {
      window.speechSynthesis.cancel();
    }
  } catch {
    /* ignore */
  }
  if (Capacitor.isNativePlatform()) {
    try {
      void getNativeTTS().then((tts) => tts?.stop().catch(() => {}));
    } catch {
      /* ignore */
    }
  }
}

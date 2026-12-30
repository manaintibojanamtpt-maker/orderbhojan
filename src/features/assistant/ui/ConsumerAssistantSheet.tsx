import { useEffect, useMemo, useRef, useState, type FormEvent } from 'react';
import { Mic, Send, Square, X, AlertCircle, Sparkles } from 'lucide-react';
import type { CartPlanValidationResult } from '../domain/cartPlanContract';
import type { AssistantThreadMessage } from './useAssistantConversation';
import type { ConsumerAssistHint } from '../types';

function triggerHaptic(type: 'light' | 'medium' | 'success' | 'error' = 'light') {
  if (typeof window !== 'undefined' && 'vibrate' in navigator) {
    try {
      if (type === 'light') navigator.vibrate(15);
      else if (type === 'medium') navigator.vibrate(35);
      else if (type === 'success') navigator.vibrate([20, 40, 20]);
      else if (type === 'error') navigator.vibrate([40, 60, 40]);
    } catch {
      /* ignore */
    }
  }
}

export const ORDERING_STARTERS = [
  'What vegetarian options look good?',
  'Help me pick something mild',
  'Explain delivery fees',
] as const;

export const PERSONALIZATION_STARTERS = [
  'Reorder my last order',
  'Order my usual',
  'Show my favorite kitchens',
] as const;

export const POST_ORDER_STARTERS = [
  'Where is my order?',
  'Why is delivery taking long?',
  'How do I reorder the same items?',
  'Something looks wrong with my order',
  'My payment didn’t go through',
  'I need a refund for this order',
  'How do I cancel this order?',
] as const;

export function VoiceSparkleDots({ className = '' }: { className?: string }) {
  return (
    <span
      className={`inline-flex items-center gap-[3px] align-middle mr-2 shrink-0 ${className}`}
      aria-hidden="true"
    >
      <span className="h-1.5 w-1.5 rounded-full bg-[#E8720C] animate-pulse" />
      <span className="h-2 w-2 rounded-full bg-[#f4a261] animate-pulse [animation-delay:120ms]" />
      <span className="h-1.5 w-1.5 rounded-full bg-[#E8720C] animate-pulse [animation-delay:240ms]" />
      <span className="h-1 w-1 rounded-full bg-[#F5EBE1] animate-pulse [animation-delay:360ms]" />
    </span>
  );
}

interface ConsumerAssistantSheetProps {
  readonly messages: readonly AssistantThreadMessage[];
  readonly loading: boolean;
  readonly validating: boolean;
  readonly applying: boolean;
  readonly listening?: boolean;
  readonly speaking?: boolean;
  readonly voiceTurnPhase?: 'idle' | 'listening' | 'thinking' | 'speaking';
  readonly voiceAgentActive?: boolean;
  readonly interimTranscript?: string | null;
  readonly error: string | null;
  readonly pendingValidation: CartPlanValidationResult | null;
  readonly voiceEnabled?: boolean;
  readonly voiceAvailable?: boolean;
  readonly personalizationEnabled?: boolean;
  readonly assistMode?: 'ordering' | 'post_order';
  readonly voiceLanguage?: string;
  readonly onVoiceLanguageChange?: (lang: string) => void;
  readonly onClose: () => void;
  readonly onSend: (text: string) => void;
  readonly onVoiceStart?: () => void;
  readonly onVoiceCancel?: () => void;
  readonly onStartVoiceAgent?: () => void;
  readonly onStopVoiceAgent?: () => void;
  readonly onFollowHint: (hint: ConsumerAssistHint) => void;
  readonly onConfirmPlan: () => void;
  readonly onDismissPlan: () => void;
  readonly onClearError: () => void;
  readonly cartItemCount?: number;
  readonly cartSubtotal?: number;
  readonly onGoToCheckout?: () => void;
}

const VOICE_LANGUAGES = [
  { id: 'auto', label: 'Auto' },
  { id: 'te-IN', label: 'తెలుగు' },
  { id: 'hi-IN', label: 'हिंदी' },
  { id: 'en-IN', label: 'English' },
  { id: 'mr-IN', label: 'मराठी' },
] as const;

export function ConsumerAssistantSheet({
  messages,
  loading,
  validating,
  applying,
  listening = false,
  speaking = false,
  voiceTurnPhase = 'idle',
  voiceAgentActive = false,
  interimTranscript = null,
  error,
  pendingValidation,
  voiceEnabled = false,
  voiceAvailable = false,
  assistMode = 'ordering',
  voiceLanguage = 'auto',
  onVoiceLanguageChange,
  onClose,
  onSend,
  onVoiceStart,
  onVoiceCancel,
  onStartVoiceAgent,
  onStopVoiceAgent,
  onConfirmPlan,
  onDismissPlan,
  onClearError,
  cartItemCount = 0,
  cartSubtotal = 0,
  onGoToCheckout,
}: ConsumerAssistantSheetProps) {
  const [textDraft, setTextDraft] = useState('');
  const scrollEndRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    scrollEndRef.current?.scrollIntoView({ behavior: 'smooth', block: 'end' });
  }, [messages.length, interimTranscript]);

  const isThinking =
    voiceTurnPhase === 'thinking' || loading || validating || applying;
  const isSpeaking = voiceTurnPhase === 'speaking' || speaking;
  const isListening = voiceTurnPhase === 'listening' || listening;

  const canConfirm =
    pendingValidation?.status === 'validated' &&
    pendingValidation.valid &&
    !applying &&
    !loading &&
    !listening;

  const statusLabel = isThinking
    ? 'Processing...'
    : isSpeaking
      ? 'Speaking'
      : isListening
        ? 'Listening...'
        : 'Voice Ready';

  const lastAssistantMessage = useMemo(
    () => [...messages].reverse().find((m) => m.role === 'assistant')?.text,
    [messages],
  );

  const liveTranscriptText = interimTranscript || lastAssistantMessage || 'Speak or type in Telugu, Hindi, or English';
  const showStopPill = isListening || isThinking || isSpeaking || voiceAgentActive;

  const handleStop = () => {
    triggerHaptic('medium');
    if (onVoiceCancel) onVoiceCancel();
    if (onStopVoiceAgent) onStopVoiceAgent();
  };

  const handleMicToggle = () => {
    triggerHaptic('light');
    if (isListening || voiceAgentActive) {
      if (onStopVoiceAgent) onStopVoiceAgent();
      else if (onVoiceCancel) onVoiceCancel();
    } else {
      if (onStartVoiceAgent) onStartVoiceAgent();
      else if (onVoiceStart) onVoiceStart();
    }
  };

  const handleTextSubmit = (e: FormEvent) => {
    e.preventDefault();
    const trimmed = textDraft.trim();
    if (!trimmed || loading || applying) return;
    onSend(trimmed);
    setTextDraft('');
  };

  return (
    <section
      className="fixed inset-x-3 z-[88] flex flex-col overflow-hidden rounded-2xl border border-[#E8720C]/30 bg-[#120E0B]/98 text-[#FFF5E9] shadow-[0_18px_48px_rgba(0,0,0,0.65)] backdrop-blur-xl sm:inset-x-auto sm:right-5 sm:w-[420px]"
      style={{
        bottom: 'calc(5.5rem + var(--ob-active-order-strip-offset, 0px) + max(env(safe-area-inset-bottom, 0px), var(--ob-safe-bottom, 0px)))',
        maxHeight: 'min(56dvh, 480px)',
      }}
      role="dialog"
      aria-modal="false"
      aria-label="OrderBhojan Voice Agent"
      data-testid="consumer-assistant-sheet"
    >
      {/* Top Glow */}
      <div
        className="pointer-events-none h-0.5 w-full bg-gradient-to-r from-transparent via-[#E8720C] to-transparent"
        aria-hidden="true"
      />

      {/* Header: OrderBhojan Voice Agent + Aparna Identity + Status + Close */}
      <header className="flex items-center justify-between gap-2 border-b border-white/10 px-4 py-3">
        <div className="flex min-w-0 items-center gap-2.5">
          <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-gradient-to-br from-[#FA7A1E] to-[#E8720C] text-white shadow-[0_0_16px_rgba(232,114,12,0.45)]">
            <Sparkles className="h-4 w-4" aria-hidden />
          </div>
          <div className="min-w-0">
            <h2 className="truncate text-sm font-bold text-[#FFF5E9]">
              OrderBhojan Voice Agent
            </h2>
            <div className="flex items-center gap-2 text-[11px]">
              <span className="font-medium text-[#f4a261]">Aparna</span>
              <span className="text-white/30">•</span>
              <span
                className={`inline-flex items-center gap-1 font-semibold ${
                  isListening
                    ? 'text-[#f4a261]'
                    : isSpeaking
                      ? 'text-emerald-400'
                      : isThinking
                        ? 'text-amber-300'
                        : 'text-[#B8ACA0]'
                }`}
                data-testid="voice-dock-status"
              >
                {isListening && (
                  <span className="h-1.5 w-1.5 rounded-full bg-[#E8720C] animate-ping" />
                )}
                {statusLabel}
              </span>
            </div>
          </div>
        </div>

        <div className="flex items-center gap-1.5">
          {cartItemCount > 0 && (
            <button
              type="button"
              onClick={onGoToCheckout}
              className="flex items-center gap-1 rounded-full border border-emerald-500/40 bg-emerald-500/15 px-2.5 py-1 text-[11px] font-semibold text-emerald-300 hover:bg-emerald-500/25"
              data-testid="voice-dock-cart-pill"
            >
              <span>🛒 {cartItemCount}</span>
              <span>₹{cartSubtotal}</span>
            </button>
          )}
          <button
            type="button"
            onClick={() => {
              handleStop();
              onClose();
            }}
            className="flex h-8 w-8 items-center justify-center rounded-full bg-white/5 text-[#B8ACA0] hover:bg-white/15 hover:text-white"
            aria-label="Close voice assistant"
            data-testid="voice-dock-close"
          >
            <X className="h-4 w-4" aria-hidden />
          </button>
        </div>
      </header>

      {/* Language Selector + Auto-Detection Indicator */}
      <div className="flex flex-wrap items-center justify-between gap-1.5 border-b border-white/5 bg-white/[0.02] px-3.5 py-2">
        <div
          className="flex flex-wrap items-center gap-1"
          role="radiogroup"
          aria-label="Voice Language"
        >
          {VOICE_LANGUAGES.map((l) => {
            const active = voiceLanguage === l.id;
            return (
              <button
                key={l.id}
                type="button"
                role="radio"
                aria-checked={active}
                onClick={() => onVoiceLanguageChange?.(l.id)}
                className={`rounded-full px-2.5 py-1 text-[11px] font-semibold transition touch-manipulation ${
                  active
                    ? 'bg-[#E8720C] text-white'
                    : 'bg-white/5 text-[#B8ACA0] hover:bg-white/10 hover:text-white'
                }`}
              >
                {l.label}
              </button>
            );
          })}
        </div>
        {voiceLanguage === 'auto' && (
          <span className="text-[10px] font-medium text-emerald-400">
            Auto-detect
          </span>
        )}
      </div>

      {/* Scrollable Conversational Transcript */}
      <div
        className="flex-1 space-y-2.5 overflow-y-auto px-3.5 py-3 text-sm"
        data-testid="voice-conversation-transcript"
      >
        {messages.length === 0 && !interimTranscript && (
          <div className="rounded-xl border border-white/10 bg-white/[0.03] p-3 text-xs text-[#B8ACA0]">
            {assistMode === 'post_order'
              ? 'Ask Aparna about your order status or delivery. This chat is for triage only — it never cancels, refunds, or promises outcomes.'
              : 'Tap the orange microphone and speak in Telugu, Hindi, Marathi, or English.'}
          </div>
        )}
        <span className="sr-only">
          {'Listening continuously in Telugu, Hindi, or English. Listening for "Confirm" or next item.'}
        </span>

        {messages.map((msg) => {
          const isUser = msg.role === 'user';
          const isSystem = msg.role === 'system';
          return (
            <div
              key={msg.id}
              className={`flex ${isUser ? 'justify-end' : 'justify-start'}`}
            >
              <div
                className={`max-w-[85%] rounded-2xl px-3.5 py-2 text-xs leading-relaxed sm:text-sm ${
                  isUser
                    ? 'rounded-br-sm bg-[#E8720C] text-white font-medium'
                    : isSystem
                      ? 'border border-white/10 bg-white/[0.04] text-[#B8ACA0] italic'
                      : 'rounded-bl-sm border border-white/10 bg-[#1B1511] text-[#FFF5E9]'
                }`}
              >
                {!isUser && !isSystem && (
                  <span className="mb-0.5 block text-[10px] font-bold uppercase tracking-wider text-[#f4a261]">
                    Aparna
                  </span>
                )}
                <span>{msg.text}</span>
              </div>
            </div>
          );
        })}

        {interimTranscript && (
          <div className="flex justify-end">
            <div
              className="max-w-[85%] rounded-2xl rounded-br-sm border border-[#E8720C]/50 bg-[#E8720C]/20 px-3.5 py-2 text-xs text-[#FFF5E9]"
              data-testid="voice-dock-transcript"
            >
              <VoiceSparkleDots />
              <span>{interimTranscript}</span>
            </div>
          </div>
        )}

        {!interimTranscript && (
          <span className="sr-only" data-testid="voice-dock-transcript">
            {liveTranscriptText}
          </span>
        )}

        {error && (
          <div className="flex items-center gap-1.5 rounded-xl border border-rose-500/30 bg-rose-500/10 px-3 py-2 text-xs text-rose-300">
            <AlertCircle className="h-3.5 w-3.5 shrink-0" />
            <span className="flex-1">{error}</span>
            <button
              type="button"
              onClick={onClearError}
              className="underline opacity-80 hover:opacity-100"
            >
              dismiss
            </button>
          </div>
        )}

        {pendingValidation && pendingValidation.clarificationQuestions?.length > 0 && (
          <ul
            className="space-y-1 rounded-xl border border-[#E8720C]/30 bg-[#E8720C]/10 px-3 py-2 text-xs text-[#f4a261]"
            data-testid="consumer-assistant-clarifications"
          >
            {pendingValidation.clarificationQuestions.map((q, i) => (
              <li key={i}>{q}</li>
            ))}
          </ul>
        )}

        {pendingValidation && pendingValidation.proposedActions?.length > 0 && (
          <div className="flex items-center justify-between gap-2 rounded-xl border border-[#E8720C]/40 bg-[#E8720C]/15 px-3 py-2">
            <span className="text-xs font-medium text-[#FFF5E9]">
              Ready to add {pendingValidation.proposedActions.length} item(s)
            </span>
            <div className="flex items-center gap-1.5">
              <button
                type="button"
                disabled={!canConfirm}
                onClick={() => void onConfirmPlan()}
                title={
                  canConfirm
                    ? 'Confirm & add to cart'
                    : 'Confirm stays disabled until the plan is validated'
                }
                className="rounded-full bg-[#E8720C] px-3 py-1 text-xs font-bold text-white disabled:opacity-40"
              >
                {applying ? 'Adding...' : 'Confirm & add to cart'}
              </button>
              <button
                type="button"
                onClick={() => void onDismissPlan()}
                className="rounded-full bg-white/10 px-2.5 py-1 text-xs text-[#B8ACA0] hover:text-white"
              >
                Dismiss
              </button>
            </div>
          </div>
        )}

        <div ref={scrollEndRef} />
      </div>

      {/* Controls Footer: Text Input + Send + Stop + Circular Orange Mic */}
      <footer className="border-t border-white/10 bg-[#0D0A08] px-3 py-2.5">
        <form onSubmit={handleTextSubmit} className="flex items-center gap-2">
          <input
            type="text"
            value={textDraft}
            onChange={(e) => setTextDraft(e.target.value)}
            placeholder="Type in Telugu, Hindi, or English..."
            aria-label="Message Aparna"
            className="h-10 min-w-0 flex-1 rounded-full border border-white/15 bg-white/5 px-3.5 text-xs text-[#FFF5E9] placeholder:text-[#B8ACA0]/60 focus:border-[#E8720C] focus:outline-none sm:text-sm"
          />

          <button
            type="submit"
            disabled={!textDraft.trim() || loading || applying}
            className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full bg-white/10 text-[#FFF5E9] transition hover:bg-white/20 disabled:opacity-40"
            aria-label="Send message"
          >
            <Send className="h-4 w-4" aria-hidden />
          </button>

          {showStopPill && (
            <button
              type="button"
              onClick={handleStop}
              className="flex h-10 shrink-0 items-center gap-1 rounded-full border border-[#E8720C]/50 bg-[#E8720C]/15 px-3 text-xs font-semibold text-[#f4a261] hover:bg-[#E8720C]/25"
              aria-label="Stop recording or speech"
              data-testid="voice-dock-stop-pill"
            >
              <Square className="h-3 w-3 fill-current" aria-hidden />
              <span>Stop</span>
            </button>
          )}

          {voiceEnabled && voiceAvailable && (
            <button
              type="button"
              onClick={handleMicToggle}
              aria-label={isListening || voiceAgentActive ? 'Stop live voice' : 'Start live voice'}
              title="Speak your question"
              data-testid="consumer-assistant-mic"
              className={`flex h-11 w-11 shrink-0 items-center justify-center rounded-full transition active:scale-95 touch-manipulation ${
                isListening || voiceAgentActive
                  ? 'bg-[#FA7A1E] text-white shadow-[0_0_20px_rgba(250,122,30,0.65)] ring-4 ring-[#FA7A1E]/25'
                  : 'bg-[#E8720C] text-white shadow-[0_4px_14px_rgba(232,114,12,0.45)] hover:brightness-110'
              }`}
            >
              <Mic className="h-5 w-5" aria-hidden />
            </button>
          )}
        </form>
      </footer>
    </section>
  );
}

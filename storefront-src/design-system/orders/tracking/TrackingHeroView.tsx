import { GlassCard } from '../../primitives/GlassCard';
import { DeliveryRiderIllustration, resolveIllustrationStage } from './DeliveryRiderIllustration';
import type { TrackingHeroViewModel } from './types';

export interface TrackingHeroViewProps {
  readonly hero: TrackingHeroViewModel;
}

export function TrackingHeroView({ hero }: TrackingHeroViewProps) {
  const stage = hero.illustrationStage ?? resolveIllustrationStage(hero.statusLabel);
  const progress = typeof hero.progressPercent === 'number'
    ? Math.max(0, Math.min(100, Math.round(hero.progressPercent)))
    : undefined;

  return (
    <GlassCard
      hoverEffect={false}
      className="!rounded-[2rem] !border-[#EA580C]/20 !bg-[#120D0A]/95 !p-5 sm:!p-6 text-center"
      aria-label="Order status"
    >
      <DeliveryRiderIllustration stage={stage} className="mb-3" />

      <p aria-live="polite" className="text-2xl font-extrabold tracking-tight text-[#FFFAF3]">
        {hero.statusLabel}
      </p>
      {hero.supportingText ? (
        <p className="mx-auto mt-1 max-w-sm text-sm text-[#B9ADA1]">{hero.supportingText}</p>
      ) : null}

      {hero.kitchenName ? <p className="mt-2 text-base font-bold text-white/85">{hero.kitchenName}</p> : null}
      <p className="mt-0.5 break-all text-xs text-white/60">
        {hero.orderNumberLabel}
        {hero.orderTypeLabel && ` · ${hero.orderTypeLabel}`}
        {hero.placedAtLabel && ` · Placed ${hero.placedAtLabel}`}
      </p>

      {progress !== undefined ? (
        <div className="mx-auto mt-3.5 max-w-xs" aria-label={`Order progress ${progress}%`}>
          <div className="h-1.5 w-full overflow-hidden rounded-full bg-white/10">
            <div
              className="h-full rounded-full bg-gradient-to-r from-[#EA580C] via-[#FF7A00] to-[#FBBF24] transition-all duration-500"
              style={{ width: `${progress}%` }}
            />
          </div>
        </div>
      ) : null}

      {(hero.etaLabel || hero.scheduledForLabel || hero.prepBadgeLabel || hero.deliveryPartnerLabel || hero.riderSummary) ? (
        <div className="mt-3.5 flex flex-wrap items-center justify-center gap-2">
          {hero.scheduledForLabel ? (
            <p className="inline-flex rounded-full border border-emerald-500/30 bg-emerald-500/15 px-3.5 py-1.5 text-xs font-bold text-emerald-300">
              Scheduled · {hero.scheduledForLabel}
            </p>
          ) : null}
          {hero.etaLabel ? (
            <p className="inline-flex rounded-full border border-[#FF7A00]/30 bg-[#EA580C]/20 px-3.5 py-1.5 text-xs font-bold text-[#FDBA74]">
              ETA {hero.etaLabel}
            </p>
          ) : null}
          {hero.prepBadgeLabel ? (
            <p className="inline-flex items-center gap-1.5 rounded-full border border-amber-500/30 bg-amber-500/15 px-3.5 py-1.5 text-xs font-bold text-amber-300">
              {hero.prepBadgeLabel}
            </p>
          ) : null}
          {hero.deliveryPartnerLabel ? (
            <p className="inline-flex items-center gap-1.5 rounded-full border border-white/15 bg-white/5 px-3.5 py-1.5 text-xs font-semibold text-white/85">
              {hero.deliveryPartnerLabel}
              {hero.riderSummary ? ` · ${hero.riderSummary}` : ''}
            </p>
          ) : null}
        </div>
      ) : null}

      {hero.showLive && hero.liveLabel ? (
        <div
          className={`mt-3 inline-flex items-center gap-2 text-xs font-semibold text-white/60 ${
            hero.liveActive ? 'motion-safe:animate-pulse' : ''
          }`}
        >
          <span
            className={`h-2 w-2 rounded-full bg-[#FF7A00] ${hero.liveActive ? 'motion-safe:animate-pulse' : ''}`}
            aria-hidden
          />
          {hero.liveLabel}
        </div>
      ) : null}
    </GlassCard>
  );
}

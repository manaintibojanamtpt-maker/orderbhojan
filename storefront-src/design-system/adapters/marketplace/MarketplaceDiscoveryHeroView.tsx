import React from 'react';
import { Search, User } from 'lucide-react';

export type MarketplaceDiscoveryHeroSlideKind = 'food' | 'offer';

export interface MarketplaceDiscoveryHeroSlide {
  readonly id: string;
  readonly src: string;
  readonly webpSrcSet?: string;
  readonly avifSrcSet?: string;
  readonly alt: string;
  readonly kind?: MarketplaceDiscoveryHeroSlideKind;
  readonly subline?: string;
  readonly headline?: string;
  readonly cta?: string;
  readonly ctaPath?: string;
  readonly offerBadge?: string;
  readonly restaurantName?: string;
  readonly restaurantSlug?: string;
}

export interface MarketplaceDiscoveryHeroViewProps {
  readonly eyebrow: string;
  readonly headline: string;
  readonly subline: string;
  readonly slides: readonly MarketplaceDiscoveryHeroSlide[];
  readonly activeIndex: number;
  readonly animated: boolean;
  readonly searchSlot: React.ReactNode;
  readonly locationSlot?: React.ReactNode;
  readonly ctaLabel?: string;
  readonly onCtaClick?: () => void;
  readonly onSlideSelect?: (index: number) => void;
  /** Sync Ken Burns + crossfade timing with carousel interval (default 12s) */
  readonly slideDurationMs?: number;
  /** Compact discovery home (default) vs legacy full-bleed cinematic */
  readonly layout?: 'compact' | 'cinematic';
  readonly brandName?: string;
  readonly brandAccent?: string;
  readonly onSearchIconClick?: () => void;
  readonly onProfileIconClick?: () => void;
  readonly hideTopBar?: boolean;
}

function slideIsOffer(slide: MarketplaceDiscoveryHeroSlide | undefined): boolean {
  return slide?.kind === 'offer' || Boolean(slide?.offerBadge);
}

function CompactDiscoveryHero({
  eyebrow,
  headline,
  subline,
  slides,
  activeIndex,
  searchSlot,
  locationSlot,
  ctaLabel,
  onCtaClick,
  onSlideSelect,
  brandName = 'Order',
  brandAccent = 'Bhojan',
  onSearchIconClick,
  onProfileIconClick,
  hideTopBar = false,
}: MarketplaceDiscoveryHeroViewProps) {
  const activeSlide = slides[activeIndex] ?? slides[0];
  const isOfferSlide = slideIsOffer(activeSlide);
  const displayHeadline = activeSlide?.headline ?? headline;
  const displaySubline = activeSlide?.subline ?? subline;
  const displayCta = activeSlide?.cta ?? ctaLabel;
  const displayEyebrow = isOfferSlide ? 'Limited-time deal' : eyebrow;

  return (
    <section className="ds-discovery-hero ds-discovery-hero--compact bg-[var(--ob-bg)]" aria-label="Home">
      <div
        className="mx-auto max-w-5xl px-4 sm:px-6"
        style={{
          paddingTop: hideTopBar
            ? '0.75rem'
            : 'calc(0.75rem + max(env(safe-area-inset-top, 0px), var(--ob-safe-top, 0px)))',
        }}
      >
        {!hideTopBar ? (
          <>
            <div className="flex items-center justify-between gap-3">
              <h1 className="ds-discovery-hero__brand text-[1.35rem] font-extrabold tracking-tight text-[var(--ob-text-primary)]">
                {brandName}
                <span className="text-[#f4a261]">{brandAccent}</span>
              </h1>
              <div className="flex items-center gap-2">
                {onSearchIconClick ? (
                  <button
                    type="button"
                    onClick={onSearchIconClick}
                    className="flex h-9 w-9 items-center justify-center rounded-full border border-[var(--ob-border)] text-[var(--ob-text-secondary)] transition hover:border-[var(--ob-brand)] hover:text-[var(--ob-text-primary)] touch-manipulation"
                    aria-label="Search"
                  >
                    <Search className="h-4 w-4" aria-hidden />
                  </button>
                ) : null}
                {onProfileIconClick ? (
                  <button
                    type="button"
                    onClick={onProfileIconClick}
                    className="flex h-9 w-9 items-center justify-center rounded-full border border-[var(--ob-border)] text-[var(--ob-text-secondary)] transition hover:border-[var(--ob-brand)] hover:text-[var(--ob-text-primary)] touch-manipulation"
                    aria-label="Profile"
                  >
                    <User className="h-4 w-4" aria-hidden />
                  </button>
                ) : null}
              </div>
            </div>

            {locationSlot ? <div className="mt-2.5">{locationSlot}</div> : null}

            <div className="mt-3">{searchSlot}</div>
          </>
        ) : null}

        <div className="ds-discovery-hero__promo relative mt-3.5 overflow-hidden rounded-[1.25rem] border border-[var(--ob-border)] bg-[var(--ob-surface)]">
          <div className="grid min-h-[8.75rem] grid-cols-[1.1fr_0.9fr]">
            <div
              key={activeSlide?.id ?? 'hero-copy'}
              className="ds-discovery-hero__copy relative z-[1] flex flex-col justify-center px-3.5 py-3.5 sm:px-5 sm:py-4"
              aria-live="polite"
            >
              <p className="ds-discovery-hero__eyebrow text-[9px] font-bold uppercase tracking-[0.22em] text-[var(--ob-text-secondary)]">
                {displayEyebrow}
              </p>
              <h2 className="ds-discovery-hero__headline mt-1.5 line-clamp-2 text-balance text-[1.1rem] font-extrabold leading-[1.15] tracking-[-0.02em] text-[var(--ob-text-primary)] sm:text-[1.35rem]">
                {displayHeadline}
              </h2>
              {displaySubline ? (
                <p className="ds-discovery-hero__subline mt-1 line-clamp-2 text-[12px] leading-snug text-[var(--ob-text-secondary)]">
                  {displaySubline}
                </p>
              ) : null}
              {displayCta && onCtaClick ? (
                <button
                  type="button"
                  onClick={onCtaClick}
                  className="ds-discovery-hero__cta mt-2 inline-flex w-fit max-w-full items-center gap-1 truncate text-xs font-bold text-[#f4a261] touch-manipulation"
                >
                  <span className="truncate">{displayCta}</span>
                  <span aria-hidden>→</span>
                </button>
              ) : null}
              {isOfferSlide && activeSlide?.offerBadge ? (
                <span className="mt-2 inline-flex w-fit rounded-md bg-[#E8720C] px-2 py-0.5 text-[10px] font-bold uppercase tracking-wide text-white">
                  {activeSlide.offerBadge}
                </span>
              ) : null}
            </div>

            <div className="ds-discovery-hero__media relative min-h-[8.75rem] overflow-hidden">
              {slides.map((slide, index) => {
                const isActive = index === activeIndex;
                return (
                  <picture
                    key={slide.id}
                    className={`ds-hero-slide absolute inset-0 ${isActive ? 'ds-hero-slide--active' : ''}`}
                    aria-hidden={!isActive}
                  >
                    {slide.avifSrcSet ? (
                      <source type="image/avif" srcSet={slide.avifSrcSet} sizes="45vw" />
                    ) : null}
                    {slide.webpSrcSet ? (
                      <source type="image/webp" srcSet={slide.webpSrcSet} sizes="45vw" />
                    ) : null}
                    <img
                      src={slide.src}
                      alt=""
                      className="ds-hero-photo h-full w-full object-cover object-center"
                      loading={index === 0 ? 'eager' : 'lazy'}
                      fetchPriority={index === 0 ? 'high' : 'auto'}
                      decoding="async"
                    />
                  </picture>
                );
              })}
              <div
                className="pointer-events-none absolute inset-y-0 left-0 w-8 bg-gradient-to-r from-[#13100D] to-transparent z-[1]"
                aria-hidden
              />
              {slides.length > 1 ? (
                <div
                  className="absolute bottom-2.5 right-2.5 z-[2] flex items-center gap-1.5 rounded-full bg-black/35 px-2 py-1 backdrop-blur-sm"
                  role="tablist"
                  aria-label="Promo scenes"
                >
                  {slides.map((slide, index) => {
                    const isActive = index === activeIndex;
                    return (
                      <button
                        key={slide.id}
                        type="button"
                        role="tab"
                        aria-selected={isActive}
                        aria-label={
                          slideIsOffer(slide)
                            ? `Offer: ${slide.restaurantName ?? slide.headline ?? `Slide ${index + 1}`}`
                            : `Food scene ${index + 1}`
                        }
                        onClick={() => onSlideSelect?.(index)}
                        className={`h-1.5 min-w-1.5 rounded-full transition-all duration-300 touch-manipulation ${
                          isActive ? 'w-5 bg-white' : 'w-1.5 bg-white/45'
                        }`}
                      />
                    );
                  })}
                </div>
              ) : null}
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}

function CinematicDiscoveryHero({
  eyebrow,
  headline,
  subline,
  slides,
  activeIndex,
  animated,
  searchSlot,
  locationSlot = null,
  ctaLabel,
  onCtaClick,
  onSlideSelect,
  slideDurationMs = 12_000,
}: MarketplaceDiscoveryHeroViewProps) {
  const activeSlide = slides[activeIndex] ?? slides[0];
  const isOfferSlide = slideIsOffer(activeSlide);
  const displayHeadline = activeSlide?.headline ?? headline;
  const displaySubline = activeSlide?.subline ?? subline;
  const displayCta = activeSlide?.cta ?? ctaLabel;
  const displayEyebrow = isOfferSlide ? 'Limited-time deal' : eyebrow;
  const kenBurnsSeconds = Math.max(10, Math.round(slideDurationMs / 1000));

  return (
    <section
      className="ds-discovery-hero relative min-h-[min(78vh,720px)] overflow-hidden border-b border-white/[0.04] bg-[#080706]"
      aria-label="Home kitchens"
      style={
        {
          '--ds-hero-ken-burns-duration': `${kenBurnsSeconds}s`,
          '--ds-hero-crossfade-duration': '2s',
        } as React.CSSProperties
      }
    >
      <div className="ds-discovery-hero__media absolute inset-0 z-0">
        {slides.map((slide, index) => {
          const offerSlide = slideIsOffer(slide);
          const isActive = index === activeIndex;
          const kenBurnsVariant = index % 2 === 0 ? 'ds-hero-photo--ken-burns' : 'ds-hero-photo--ken-burns-alt';

          return (
            <picture
              key={slide.id}
              className={`ds-hero-slide absolute inset-0 ${isActive ? 'ds-hero-slide--active' : ''}`}
              aria-hidden={!isActive}
            >
              {slide.avifSrcSet ? (
                <source type="image/avif" srcSet={slide.avifSrcSet} sizes="100vw" />
              ) : null}
              {slide.webpSrcSet ? (
                <source type="image/webp" srcSet={slide.webpSrcSet} sizes="100vw" />
              ) : null}
              <img
                src={slide.src}
                alt=""
                className={`ds-hero-photo h-full w-full object-cover object-center ${
                  animated && isActive ? kenBurnsVariant : ''
                } ${
                  offerSlide
                    ? 'brightness-[0.92] contrast-[1.04] saturate-[1.06]'
                    : 'saturate-[1.08] contrast-[1.02]'
                }`}
                loading={index === 0 ? 'eager' : 'lazy'}
                fetchPriority={index === 0 ? 'high' : 'auto'}
                decoding="async"
              />
            </picture>
          );
        })}

        <div className="ds-discovery-hero__spotlight pointer-events-none absolute inset-0" aria-hidden />
        <div className="ds-discovery-hero__scrim pointer-events-none absolute inset-x-0 bottom-0 h-[42%]" aria-hidden />
        <div className="ds-discovery-hero__glow pointer-events-none absolute inset-0" aria-hidden />
        {animated ? (
          <div className="ds-discovery-hero__steam pointer-events-none absolute inset-0" aria-hidden />
        ) : null}
      </div>

      {activeSlide && slideIsOffer(activeSlide) && activeSlide.offerBadge ? (
        <div
          className="pointer-events-none absolute inset-x-4 top-[5.5rem] z-[2] flex justify-end sm:inset-x-6 lg:top-[6rem]"
          aria-hidden
        >
          <div className="ds-discovery-hero__offer-card max-w-[min(19rem,calc(100vw-2rem))] rounded-[1.25rem] px-4 py-3.5 sm:px-5 sm:py-4">
            <p className="text-[10px] font-bold uppercase tracking-[0.24em] text-[#f4a261]">
              Deal live now
            </p>
            <p className="mt-1 text-lg font-extrabold leading-tight tracking-[-0.02em] text-[#FFF8F0] sm:text-xl">
              {activeSlide.offerBadge}
            </p>
            {activeSlide.restaurantName ? (
              <p className="mt-1 text-xs font-medium text-[#FFF8F0]/90">{activeSlide.restaurantName}</p>
            ) : null}
          </div>
        </div>
      ) : null}

      <div className="relative z-10 mx-auto flex min-h-[min(78vh,720px)] max-w-5xl flex-col justify-end px-4 pb-8 pt-14 sm:px-6 sm:pb-10 sm:pt-16 lg:px-8">
        <div
          key={activeSlide?.id ?? 'hero-copy'}
          className={`ds-discovery-hero__copy max-w-xl motion-reduce:transition-none ${animated ? 'ds-hero-copy-in' : ''}`}
          aria-live="polite"
        >
          <p className="ds-discovery-hero__eyebrow text-[10px] font-bold uppercase tracking-[0.28em] text-white sm:text-[11px]">
            {displayEyebrow}
          </p>
          <h1
            className={`ds-discovery-hero__headline mt-2.5 text-balance text-[2rem] font-extrabold leading-[1.02] tracking-[-0.035em] text-white sm:mt-3 sm:text-[2.65rem] lg:text-[3rem] ${
              isOfferSlide ? 'ds-discovery-hero__headline--offer' : ''
            }`}
          >
            {displayHeadline}
          </h1>
          <p className="ds-discovery-hero__subline mt-2.5 max-w-md text-[15px] leading-relaxed text-white sm:mt-3 sm:text-base">
            {displaySubline}
          </p>

          {displayCta && onCtaClick ? (
            <button
              type="button"
              onClick={onCtaClick}
              className="ds-discovery-hero__cta mt-5 inline-flex min-h-11 items-center gap-2 rounded-full px-6 text-sm font-bold tracking-wide text-white transition focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[#E8720C] active:scale-[0.98]"
            >
              {displayCta}
              <span aria-hidden className="text-base leading-none">
                →
              </span>
            </button>
          ) : null}
        </div>

        {locationSlot ? <div className="mt-5">{locationSlot}</div> : null}

        <div className="mt-5 max-w-2xl">{searchSlot}</div>

        {slides.length > 1 ? (
          <div className="mt-6 flex items-center gap-2.5" role="tablist" aria-label="Hero scenes">
            {slides.map((slide, index) => {
              const offerSlide = slideIsOffer(slide);
              const isActive = index === activeIndex;
              return (
                <button
                  key={slide.id}
                  type="button"
                  role="tab"
                  aria-selected={isActive}
                  aria-label={
                    offerSlide
                      ? `Offer: ${slide.restaurantName ?? slide.headline ?? `Slide ${index + 1}`}`
                      : `Food scene ${index + 1}`
                  }
                  onClick={() => onSlideSelect?.(index)}
                  className={`h-1.5 min-w-1.5 rounded-full transition-all duration-300 touch-manipulation ${
                    isActive
                      ? offerSlide
                        ? 'w-8 bg-[#E8720C] shadow-[0_0_12px_rgba(232,93,4,0.55)]'
                        : 'w-8 bg-white shadow-[0_0_10px_rgba(255,255,255,0.35)]'
                      : offerSlide
                        ? 'w-1.5 bg-[#E8720C]/40'
                        : 'w-1.5 bg-white/30'
                  }`}
                />
              );
            })}
          </div>
        ) : null}
      </div>
    </section>
  );
}

export const MarketplaceDiscoveryHeroView: React.FC<MarketplaceDiscoveryHeroViewProps> = (props) => {
  if ((props.layout ?? 'compact') === 'cinematic') {
    return <CinematicDiscoveryHero {...props} />;
  }
  return <CompactDiscoveryHero {...props} />;
};

export default MarketplaceDiscoveryHeroView;

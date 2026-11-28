import { lazy, Suspense, useEffect, useState } from 'react';
import { MapPin, X } from 'lucide-react';
import { useSearchParams } from 'react-router-dom';
import { useDiscoveryFeatureEnabled, DiscoveryHomeFeed, useDiscoveryHome } from '@/features/discovery';
import { useLocationActions, useLocationFeatureEnabled, useActiveLocation, hasActiveDeliveryLocation } from '@/features/location';
import { useCategoryStore } from '../../store/categoryStore';
import type { FoodCategoryId } from '../../domain/experience.types';
import { HomeSpotlightMockFeed } from './HomeSpotlightMockFeed';
import { OrderBhojanHomeHero, OrderBhojanHomeCategories } from '@/presentation/discovery';
import { HomeVoiceHeroCard } from '@/features/assistant';
import { preloadMarketplaceRouteChunks } from '@/lib/preloadRouteChunks';
import { DEFAULT_LOCATION_DISCOVERY_CTA } from '@/lib/marketplaceDefaults';
import { Skeleton } from '@bhojan/storefront-design-system/primitives/Skeleton';
import { triggerHaptic } from '@/lib/haptics';

export type ProviderFilter = 'all' | 'kitchens';

export interface HomeExperiencePageProps {
  defaultProvider?: ProviderFilter;
}

const LOCATION_NUDGE_DISMISSED_KEY = 'ob-location-nudge-dismissed-v1';

const OrderBhojanHomeTrustStrip = lazy(() =>
  import('@/presentation/discovery/OrderBhojanHomeTrustStrip').then((module) => ({
    default: module.OrderBhojanHomeTrustStrip,
  })),
);

function MockRestaurantFeed({ categoryId }: { categoryId: FoodCategoryId | null }) {
  return <HomeSpotlightMockFeed categoryId={categoryId} />;
}

function HomeLocationNudgeBanner({
  onSetLocation,
  onDismiss,
}: {
  readonly onSetLocation: () => void;
  readonly onDismiss: () => void;
}) {
  return (
    <div
      className="mx-4 mt-3 rounded-xl border border-[#E8720C]/25 bg-[#E8720C]/10 px-3.5 py-2.5 sm:mx-6"
      role="region"
      aria-label="Set delivery location"
    >
      <div className="flex items-start gap-3">
        <MapPin className="mt-0.5 h-4 w-4 shrink-0 text-[#E8720C]" aria-hidden />
        <div className="min-w-0 flex-1 space-y-1.5">
          <p className="text-sm font-semibold text-[var(--ob-text-primary)]">{DEFAULT_LOCATION_DISCOVERY_CTA}</p>
          <p className="text-xs text-[var(--ob-text-secondary)]">Choose your area to see kitchens that deliver to you.</p>
          <button
            type="button"
            className="ob-press inline-flex min-h-9 items-center rounded-full bg-[#E8720C] px-3.5 text-xs font-bold uppercase tracking-wide text-white touch-manipulation"
            onClick={onSetLocation}
          >
            Set location
          </button>
        </div>
        <button
          type="button"
          className="ob-press ob-touch-target flex h-9 w-9 shrink-0 items-center justify-center rounded-full text-[var(--ob-text-secondary)] touch-manipulation"
          aria-label="Dismiss location reminder"
          onClick={onDismiss}
        >
          <X className="h-4 w-4" aria-hidden />
        </button>
      </div>
    </div>
  );
}

function readLocationNudgeDismissed(): boolean {
  try {
    return sessionStorage.getItem(LOCATION_NUDGE_DISMISSED_KEY) === '1';
  } catch {
    return false;
  }
}

export function HomeExperiencePage({ defaultProvider }: HomeExperiencePageProps = {}) {
  const discoveryEnabled = useDiscoveryFeatureEnabled();
  const locationEnabled = useLocationFeatureEnabled();
  const activeLocation = useActiveLocation();
  const discoveryQuery = useDiscoveryHome();
  const { openSelector } = useLocationActions();
  const [searchParams, setSearchParams] = useSearchParams();
  const { selectedId } = useCategoryStore();
  const [locationNudgeDismissed, setLocationNudgeDismissed] = useState(readLocationNudgeDismissed);
  const [providerFilter, setProviderFilter] = useState<ProviderFilter>(defaultProvider ?? 'all');

  useEffect(() => {
    if (defaultProvider) {
      setProviderFilter(defaultProvider);
    }
  }, [defaultProvider]);

  useEffect(() => {
    preloadMarketplaceRouteChunks();
  }, []);

  useEffect(() => {
    if (!locationEnabled || searchParams.get('openLocation') !== '1') return;
    openSelector();
    const next = new URLSearchParams(searchParams);
    next.delete('openLocation');
    setSearchParams(next, { replace: true });
  }, [locationEnabled, openSelector, searchParams, setSearchParams]);

  const discoverySettled = !discoveryQuery.isPending && !discoveryQuery.isFetching;
  const showLocationNudge =
    locationEnabled &&
    !hasActiveDeliveryLocation(activeLocation) &&
    !locationNudgeDismissed &&
    (!discoveryEnabled || discoverySettled);

  const dismissLocationNudge = () => {
    try {
      sessionStorage.setItem(LOCATION_NUDGE_DISMISSED_KEY, '1');
    } catch {
      // Ignore storage failures; still hide for this session.
    }
    setLocationNudgeDismissed(true);
  };

  return (
    <div className="bg-[var(--ob-bg)] pb-32 min-h-[100dvh] text-[var(--ob-text-primary)]">
      <div className="mx-auto max-w-4xl">
        <OrderBhojanHomeHero />

        {locationEnabled && showLocationNudge ? (
          <HomeLocationNudgeBanner
            onSetLocation={() => openSelector()}
            onDismiss={dismissLocationNudge}
          />
        ) : null}

        {/* AI Voice Assistant Ordering Card */}
        <div className="px-4 pt-3 sm:px-6">
          <HomeVoiceHeroCard />
        </div>

        {/* Provider Filter Chips */}
        <div className="px-4 pt-3.5 sm:px-6">
          <div
            className="flex items-center gap-2 overflow-x-auto no-scrollbar py-1"
            role="tablist"
            aria-label="Provider filters"
          >
            <button
              type="button"
              role="tab"
              aria-selected={providerFilter === 'all'}
              data-testid="filter-provider-all"
              onClick={() => {
                triggerHaptic('light');
                setProviderFilter('all');
              }}
              className={`ob-press flex items-center gap-1.5 rounded-full px-4 py-2 text-xs font-bold transition-all shrink-0 touch-manipulation ${
                providerFilter === 'all'
                  ? 'bg-[#E8720C] text-white shadow-sm'
                  : 'bg-[var(--ob-surface)] border border-[var(--ob-border)] text-[var(--ob-text-secondary)] hover:text-[var(--ob-text-primary)]'
              }`}
            >
              All Food
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={providerFilter === 'kitchens'}
              data-testid="filter-provider-kitchens"
              onClick={() => {
                triggerHaptic('light');
                setProviderFilter('kitchens');
              }}
              className={`ob-press flex items-center gap-1.5 rounded-full px-4 py-2 text-xs font-bold transition-all shrink-0 touch-manipulation ${
                providerFilter === 'kitchens'
                  ? 'bg-[#E8720C] text-white shadow-sm'
                  : 'bg-[var(--ob-surface)] border border-[var(--ob-border)] text-[var(--ob-text-secondary)] hover:text-[var(--ob-text-primary)]'
              }`}
            >
              <span>Home Kitchens</span>
              <span
                className={`rounded-full px-1.5 py-0.5 text-[10px] font-semibold ${
                  providerFilter === 'kitchens'
                    ? 'bg-white/20 text-white'
                    : 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                }`}
              >
                Direct
              </span>
            </button>
          </div>
        </div>

        {/* Direct BhojanOS Kitchens Section (visible on 'all' or 'kitchens') */}
        {providerFilter === 'all' || providerFilter === 'kitchens' ? (
          <div data-testid="home-direct-kitchens-container">
            {discoveryEnabled ? (
              <div className="px-4 pt-3.5 sm:px-6">
                <OrderBhojanHomeCategories compact />
              </div>
            ) : null}

            <p
              className="px-4 pt-2.5 text-xs font-medium leading-snug text-[var(--ob-text-secondary)] sm:px-6"
              data-testid="home-pricing-trust-banner"
            >
              ₹0 platform fee · Kitchen prices · No hidden charges
            </p>

            <div className="px-4 pt-2.5 sm:px-6">
              {discoveryEnabled ? (
                <DiscoveryHomeFeed />
              ) : (
                <MockRestaurantFeed categoryId={selectedId} />
              )}
            </div>
          </div>
        ) : null}

        <section className="mt-5 px-4 sm:px-6" aria-label="Why OrderBhojan">
          <Suspense fallback={<TrustStripFallback />}>
            <OrderBhojanHomeTrustStrip />
          </Suspense>
        </section>
      </div>
    </div>
  );
}

function TrustStripFallback() {
  return <Skeleton className="h-[3.75rem] rounded-2xl ob-shimmer" aria-hidden="true" />;
}

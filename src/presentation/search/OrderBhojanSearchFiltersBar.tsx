import type { SearchFilters, SearchSort } from '@/types/marketplace-search';
import { SEARCH_SORT_OPTIONS } from '@/features/search/domain/filters';
import { useSearchFilterStore } from '@/features/search/store/searchStore';
import { trackSearchEvent } from '@/features/search/analytics/searchAnalytics';
import { SoftButton } from '@bhojan/storefront-design-system/primitives/SoftButton';
import { Leaf } from 'lucide-react';
import { triggerHaptic } from '@/lib/haptics';

const chipClass = (active: boolean) =>
  active
    ? 'border-[#E8720C]/50 bg-[#E8720C]/15 text-[#E8720C]'
    : 'border-white/10 bg-white/5 text-white/70 hover:border-white/20';

export function OrderBhojanSearchFiltersBar() {
  const filters = useSearchFilterStore((s) => s.filters);
  const setFilters = useSearchFilterStore((s) => s.setFilters);
  const resetFilters = useSearchFilterStore((s) => s.resetFilters);

  const apply = (patch: Partial<SearchFilters>, keys: string[]) => {
    triggerHaptic('light');
    setFilters(patch);
    trackSearchEvent('search_filter_apply', { filterKeys: keys });
  };

  const currentProvider = filters.provider ?? 'all';

  const activeCount = [
    filters.provider && filters.provider !== 'all',
    filters.vegOnly,
    filters.nonVegOnly,
    filters.cloudKitchenOnly,
    filters.openNowOnly,
    filters.offersOnly,
    filters.minRating != null,
    filters.maxDistanceKm != null,
    filters.priceRange != null,
    filters.maxDeliveryFee != null,
  ].filter(Boolean).length;

  const quickChips: Array<{ id: string; label: string; active: boolean; onClick: () => void }> = [
    {
      id: 'openNow',
      label: 'Open now',
      active: Boolean(filters.openNowOnly),
      onClick: () => apply({ openNowOnly: !filters.openNowOnly }, ['openNowOnly']),
    },
    {
      id: 'cloud',
      label: 'Cloud kitchen',
      active: Boolean(filters.cloudKitchenOnly),
      onClick: () => apply({ cloudKitchenOnly: !filters.cloudKitchenOnly }, ['cloudKitchenOnly']),
    },
    {
      id: 'offers',
      label: 'Offers',
      active: Boolean(filters.offersOnly),
      onClick: () => apply({ offersOnly: !filters.offersOnly }, ['offersOnly']),
    },
    {
      id: 'rating',
      label: '4.5+',
      active: filters.minRating === 4.5,
      onClick: () =>
        apply({ minRating: filters.minRating === 4.5 ? undefined : 4.5 }, ['minRating']),
    },
    {
      id: 'distance',
      label: 'Within 3 km',
      active: filters.maxDistanceKm === 3,
      onClick: () =>
        apply({ maxDistanceKm: filters.maxDistanceKm === 3 ? undefined : 3 }, ['maxDistanceKm']),
    },
    {
      id: 'budget',
      label: 'Budget',
      active: filters.priceRange === 'budget',
      onClick: () =>
        apply(
          { priceRange: filters.priceRange === 'budget' ? undefined : 'budget' },
          ['priceRange'],
        ),
    },
  ];

  return (
    <section className="space-y-3.5" aria-label="Search filters">
      {/* 1. Provider Segment Chips Bar */}
      <div className="flex items-center gap-2 overflow-x-auto no-scrollbar py-0.5" role="tablist" aria-label="Provider filter">
        <button
          type="button"
          role="tab"
          aria-selected={currentProvider === 'all'}
          data-testid="search-provider-all"
          onClick={() => apply({ provider: 'all' }, ['provider'])}
          className={`ob-press flex items-center gap-1.5 rounded-full px-3.5 py-1.5 text-xs font-bold transition-all shrink-0 touch-manipulation ${
            currentProvider === 'all'
              ? 'bg-[#E8720C] text-white shadow-sm'
              : 'bg-white/5 border border-white/10 text-white/70 hover:text-white'
          }`}
        >
          All Food
        </button>

        <button
          type="button"
          role="tab"
          aria-selected={currentProvider === 'direct'}
          data-testid="search-provider-direct"
          onClick={() => apply({ provider: 'direct' }, ['provider'])}
          className={`ob-press flex items-center gap-1.5 rounded-full px-3.5 py-1.5 text-xs font-bold transition-all shrink-0 touch-manipulation ${
            currentProvider === 'direct'
              ? 'bg-[#E8720C] text-white shadow-sm'
              : 'bg-white/5 border border-white/10 text-white/70 hover:text-white'
          }`}
        >
          <span>Direct Kitchens</span>
          <span
            className={`rounded-full px-1.5 py-0.2 text-[9px] font-semibold ${
              currentProvider === 'direct'
                ? 'bg-white/20 text-white'
                : 'bg-emerald-500/15 text-emerald-400'
            }`}
          >
            Direct
          </span>
        </button>

        {/* Divider */}
        <div className="h-5 w-px bg-white/15 mx-1 shrink-0" aria-hidden="true" />

        {/* Pure Veg Toggle */}
        <button
          type="button"
          aria-pressed={Boolean(filters.vegOnly)}
          data-testid="search-filter-pure-veg"
          onClick={() => apply({ vegOnly: !filters.vegOnly, nonVegOnly: false }, ['vegOnly'])}
          className={`ob-press flex items-center gap-1.5 rounded-full px-3.5 py-1.5 text-xs font-bold transition-all shrink-0 touch-manipulation ${
            filters.vegOnly
              ? 'bg-emerald-600 text-white shadow-sm'
              : 'bg-white/5 border border-white/10 text-emerald-400 hover:border-emerald-500/30'
          }`}
        >
          <Leaf className="h-3.5 w-3.5 fill-current" aria-hidden />
          <span>Pure Veg</span>
        </button>
      </div>

      {/* 2. Secondary Quick Filters */}
      <div className="flex items-center justify-between gap-3 pt-1">
        <p className="text-[11px] font-semibold uppercase tracking-wider text-white/50">
          Refine Results{activeCount > 0 ? ` (${activeCount})` : ''}
        </p>
        {activeCount > 0 ? (
          <SoftButton type="button" tone="ghost" size="compact" onClick={resetFilters}>
            Clear all
          </SoftButton>
        ) : null}
      </div>

      <div className="flex flex-wrap gap-2" role="group" aria-label="Quick filters">
        {quickChips.map((chip) => (
          <button
            key={chip.id}
            type="button"
            data-testid={`filter-chip-${chip.id}`}
            onClick={chip.onClick}
            className={`rounded-full border px-3 py-1.5 text-xs font-medium transition touch-manipulation min-h-9 ${chipClass(chip.active)}`}
            aria-pressed={chip.active}
          >
            {chip.label}
          </button>
        ))}
      </div>

      {/* 3. Sorting */}
      <div className="flex flex-wrap items-center gap-2 pt-0.5" role="group" aria-label="Sort by">
        <span className="text-[11px] font-semibold uppercase tracking-wider text-white/40">Sort:</span>
        {SEARCH_SORT_OPTIONS.map((option) => (
          <button
            key={option.id}
            type="button"
            onClick={() => apply({ sort: option.id as SearchSort }, ['sort'])}
            className={`rounded-full border px-2.5 py-1 text-xs font-medium transition touch-manipulation ${chipClass(filters.sort === option.id)}`}
            aria-pressed={filters.sort === option.id}
          >
            {option.label}
          </button>
        ))}
      </div>
    </section>
  );
}

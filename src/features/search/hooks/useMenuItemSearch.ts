import { useEffect, useMemo } from 'react';
import { useQuery } from '@tanstack/react-query';
import { getSearchQueryBehavior } from '@/config/marketplaceQueryPolicy';
import { useActiveLocation } from '@/features/location';
import type { MenuItemSearchResponse, SearchResultItem } from '@/types/marketplace-search';
import { filterLocalMenuItems } from '../domain/localMenuItemSearch';
import { withSearchClientTimeout } from '../engine/searchClientTimeout';
import { executeMenuItemSearch, resolveSearchCoords } from '../engine/searchPlatform';
import {
  getCachedMenuItemsForSearch,
  mergeMenuItemsIntoSearchCache,
} from '../store/searchMenuCacheStore';
import { useSearchFilterStore } from '../store/searchStore';
import { searchKeys, SEARCH_DEBOUNCE_MS } from './searchQueryKeys';
import { useDebouncedValue } from './useDebouncedValue';
import { useSearchFeatureEnabled } from './useSearchFeature';

export function useMenuItemSearch(rawQuery: string, limit = 16) {
  const enabled = useSearchFeatureEnabled();
  const activeLocation = useActiveLocation();
  const filters = useSearchFilterStore((s) => s.filters);
  const coords = resolveSearchCoords(activeLocation);
  const query = useDebouncedValue(rawQuery.trim(), SEARCH_DEBOUNCE_MS);
  const hasQuery = query.length > 0;
  const searchQuery = getSearchQueryBehavior();

  const optimisticItems = useMemo(() => {
    if (!hasQuery) return [];
    return filterLocalMenuItems(rawQuery.trim(), getCachedMenuItemsForSearch(), limit);
  }, [hasQuery, limit, rawQuery]);

  const result = useQuery({
    queryKey: coords
      ? ([...searchKeys.all, 'menu-items', query, coords.lat, coords.lng, filters, limit] as const)
      : ([...searchKeys.all, 'menu-items', query, 'unconfirmed', filters, limit] as const),
    queryFn: async (): Promise<MenuItemSearchResponse> => {
      if (!coords) throw new Error('Delivery location is required for search');
      const startMs = Date.now();
      const localItems = filterLocalMenuItems(query, getCachedMenuItemsForSearch(), limit);

      let directItems: SearchResultItem[] = [];
      let isDirectFailed = false;
      let directErrorMessage: string | undefined;

      // Direct Search
      try {
        const directRes = await withSearchClientTimeout(
          executeMenuItemSearch({
            q: query,
            lat: coords.lat,
            lng: coords.lng,
            limit,
            filters,
          }),
        );
        directItems = directRes.items.map((item) => ({
          ...item,
          badge: item.badge ?? '[BHOJANOS DIRECT]',
          meta: {
            ...(item.meta ?? {}),
            provider: 'direct',
          },
        }));
      } catch {
        isDirectFailed = true;
        directErrorMessage = 'BhojanOS Direct search temporarily unavailable';
        if (localItems.length > 0) {
          directItems = localItems;
        }
      }

      if (isDirectFailed && localItems.length === 0) {
        throw new Error('Search services are temporarily unavailable');
      }

      // Filter by vegOnly if selected
      if (filters.vegOnly) {
        directItems = directItems.filter((item) => item.meta?.isVeg === true);
      }

      const combinedItems = directItems;

      return {
        query,
        items: combinedItems,
        meta: {
          provider: 'direct',
          totalResults: combinedItems.length,
          tookMs: Date.now() - startMs,
          isDirectFailed,
          directErrorMessage,
          hasPartialFailure: isDirectFailed && combinedItems.length > 0,
        },
      };
    },
    enabled: enabled && hasQuery && coords != null,
    ...searchQuery,
    retry: 0,
    placeholderData: (previous) => {
      if (previous) return previous;
      if (optimisticItems.length === 0) return undefined;
      return {
        query,
        items: optimisticItems,
        meta: {
          provider: 'local-cache',
          totalResults: optimisticItems.length,
          tookMs: 0,
        },
      };
    },
  });

  useEffect(() => {
    if (!result.data?.items.length) return;
    mergeMenuItemsIntoSearchCache(result.data.items);
  }, [result.data?.items]);

  return result;
}

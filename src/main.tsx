import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { BrowserRouter } from 'react-router-dom';
import { App } from '@/app/App';
import { ensureAppConfig } from '@/config';
import { seedDiscoveryQueryCacheFromSession, resolveBootstrapDiscoveryCoords, warmDefaultDiscoveryHome } from '@/features/discovery/engine/discoveryBootstrap';
import { hydrateDiscoverySessionCacheFromIdb } from '@/features/discovery/engine/discoverySessionCache';
import { seedHomeHeroQueryCacheFromSession } from '@/features/experience/data/homeHeroSessionCache';
import { warmHomeHeroBeforePaint } from '@/features/experience/data/warmHomeHeroBeforePaint';
import { homeHeroQueryKey } from '@/features/experience/hooks/useHomeHeroConfig';
import { queryClient } from '@/shared/queryClient';
import { isFirestorePermissionDenied } from '@/lib/firestoreErrors';
import { bootstrapCapacitorNative } from '@/lib/capacitorBootstrap';
import { bootstrapObDebugFromUrl } from '@/lib/obDebug';
import { isNativePlatform } from '@/lib/nativePlatform';
import { warmMarketplaceApi } from '@/lib/warmMarketplaceApi';
import { markPerf, markPerfOnce } from '@/lib/perfMarks';
import { trackEvent } from '@/telemetry';
import '@/styles/globals.css';
import { initTheme } from '@/features/theme/themeService';

if (isNativePlatform()) {
  (window as Window & { __SKIP_SPLASH__?: boolean }).__SKIP_SPLASH__ = true;
}

function suppressFirestorePermissionRejections(): void {
  if (typeof window === 'undefined') return;
  window.addEventListener('unhandledrejection', (event) => {
    if (!isFirestorePermissionDenied(event.reason)) return;
    event.preventDefault();
    if (import.meta.env.DEV) {
      console.warn('[OrderBhojan] Suppressed Firestore permission rejection at bootstrap', event.reason);
    }
  });
}

function renderApp(): void {
  const rootElement = document.getElementById('root');
  if (!rootElement) {
    throw new Error('Root element #root not found');
  }

  createRoot(rootElement).render(
    <StrictMode>
      <BrowserRouter>
        <App />
      </BrowserRouter>
    </StrictMode>,
  );

  document.getElementById('ob-boot-shell')?.remove();

  requestAnimationFrame(() => {
    markPerfOnce('first_paint');
    if (isNativePlatform()) {
      import('@capacitor/splash-screen').then(({ SplashScreen }) => {
        SplashScreen.hide({ fadeOutDuration: 200 }).catch(() => {});
      }).catch(() => {});
    }
  });
}

function checkAndApplyDevCacheReset(): void {
  if (typeof window === 'undefined') return;
  try {
    const params = new URLSearchParams(window.location.search);
    const shouldReset = params.has('resetCache') || params.has('reset_cache') || params.get('reset') === '1';
    if (!shouldReset) return;

    localStorage.removeItem('ob-discovery-feed-v2');
    localStorage.removeItem('ob-home-hero');
    localStorage.removeItem('ob-cart-storage');
    localStorage.removeItem('ob-theme-preference');
    localStorage.removeItem('theme');
    localStorage.removeItem('bds-theme-mode');
    sessionStorage.clear();

    if ('caches' in window) {
      caches.keys().then((names) => {
        names.forEach((name) => caches.delete(name));
      });
    }

    console.info('[OrderBhojan] Development cache cleared via URL reset parameter.');

    params.delete('resetCache');
    params.delete('reset_cache');
    params.delete('reset');
    const newSearch = params.toString();
    const newUrl = window.location.pathname + (newSearch ? `?${newSearch}` : '') + window.location.hash;
    window.history.replaceState(null, '', newUrl);
  } catch (err) {
    console.warn('[OrderBhojan] Failed to apply dev cache reset', err);
  }
}

async function bootstrap() {
  if (import.meta.env.DEV) {
    checkAndApplyDevCacheReset();
  }
  initTheme();
  markPerf('app_start');
  bootstrapObDebugFromUrl();
  suppressFirestorePermissionRejections();

  // Native chrome only — keep short; do not queue discovery IDB behind this.
  await bootstrapCapacitorNative();

  // Sync seed from localStorage so React Query can paint cached kitchens + hero immediately.
  seedDiscoveryQueryCacheFromSession();
  seedHomeHeroQueryCacheFromSession(
    (key, data, options) => {
      queryClient.setQueryData(key, data, options);
    },
    homeHeroQueryKey(),
  );

  // Wake Render + start kitchen fetch before React mounts (first paint stays sync-seeded).
  warmDefaultDiscoveryHome();

  const bootstrapCoords = resolveBootstrapDiscoveryCoords();
  // IDB hydrate is non-critical enrichment — must not block first React paint.
  if (bootstrapCoords) {
    void hydrateDiscoverySessionCacheFromIdb(bootstrapCoords.lat, bootstrapCoords.lng)
      .then(() => {
        seedDiscoveryQueryCacheFromSession();
        warmDefaultDiscoveryHome();
      })
      .catch(() => {
        /* ignore — localStorage seed already applied */
      });
  }

  const config = await ensureAppConfig();
  // Config may refine API base — wake again with the authoritative URL.
  warmMarketplaceApi();

  // Short race only — kitchens must not wait on hero. Defaults/session cache cover first paint.
  await warmHomeHeroBeforePaint(180);

  renderApp();

  if (import.meta.env.DEV && config.features.mswEnabled) {
    try {
      const { startMockServiceWorker } = await import('@/marketplace-api/mocks/browser');
      await startMockServiceWorker();
    } catch (error) {
      console.warn('[OrderBhojan] MSW failed to start; continuing without mocks', error);
    }
  }

  trackEvent({ name: 'app_ready' });

  if (import.meta.env.DEV && typeof window !== 'undefined') {
    void import('@/features/cart/store/cartStore').then(({ useCartStore }) => {
      (window as any).__useCartStore = useCartStore;
    });
    void import('@/features/location/store/locationSessionStore').then(({ useLocationSessionStore }) => {
      (window as any).__useLocationSessionStore = useLocationSessionStore;
    });
    void import('@/features/search/store/searchStore').then(({ useSearchSessionStore, useSearchFilterStore }) => {
      (window as any).__useSearchSessionStore = useSearchSessionStore;
      (window as any).__useSearchFilterStore = useSearchFilterStore;
    });
  }

  // Warm kitchen/menu route chunks after first paint so open skips Suspense skeleton.
  window.setTimeout(() => {
    void import('@/features/food/ui/FoodRoutePage');
    void import('@/features/restaurant');
    void import('@/features/checkout/infrastructure/razorpayCheckout').then((m) => {
      m.prefetchRazorpayCheckoutScript();
    });
  }, 900);
}

bootstrap().catch((error) => {
  console.error('[OrderBhojan] bootstrap failed', error);
  if (isNativePlatform()) {
    import('@capacitor/splash-screen').then(({ SplashScreen }) => {
      SplashScreen.hide({ fadeOutDuration: 200 }).catch(() => {});
    }).catch(() => {});
  }
  const rootElement = document.getElementById('root');
  if (rootElement) {
    const title = document.createElement('h1');
    title.textContent = 'OrderBhojan failed to start';
    const detail = document.createElement('p');
    detail.textContent = error instanceof Error ? error.message : String(error);
    const retry = document.createElement('button');
    retry.textContent = 'Retry';
    retry.onclick = () => window.location.reload();
    rootElement.replaceChildren(title, detail, retry);
  }
});

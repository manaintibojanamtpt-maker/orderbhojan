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
import { installChunkLoadRecovery } from '@/lib/chunkLoadRecovery';

installChunkLoadRecovery();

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

async function bootstrap() {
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
  warmMarketplaceApi();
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
    rootElement.innerHTML = `<div style="padding:2rem;font-family:system-ui;color:#fff;background:#070504;min-height:100vh"><h1>OrderBhojan failed to start</h1><p>${error instanceof Error ? error.message : String(error)}</p></div>`;
  }
});

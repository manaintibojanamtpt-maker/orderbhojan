/**
 * Recover from stale Vite code-split chunks after a Firebase Hosting release.
 *
 * A tab/PWA may keep an older entry bundle after a deployment. That bundle can
 * request a hashed lazy chunk which is no longer present in the new release.
 * Refresh the service worker and reload once, while avoiding reloads in
 * checkout/payment/owner routes where a refresh could interrupt active work.
 */

const RECOVERY_STORAGE_KEY = 'orderbhojan:chunk-recovery:orderbhojan-pwa-v18';
const RECOVERY_COOLDOWN_MS = 60_000;
const RELOAD_FALLBACK_MS = 1_500;
const SENSITIVE_ROUTE_PREFIXES = ['/checkout', '/payment', '/cart', '/owner'];

function isSensitiveRoute(pathname: string): boolean {
  return SENSITIVE_ROUTE_PREFIXES.some(
    (prefix) => pathname === prefix || pathname.startsWith(`${prefix}/`),
  );
}

export function installChunkLoadRecovery(targetWindow: Window = window): void {
  targetWindow.addEventListener('vite:preloadError', (rawEvent: Event) => {
    // Do not reload during checkout, payment, cart editing or owner operations.
    if (isSensitiveRoute(targetWindow.location.pathname)) return;

    // Let React's route error boundary display its fallback if recovery was
    // already attempted recently. This prevents infinite reload loops.
    rawEvent.preventDefault();

    const now = Date.now();
    try {
      const previousAttempt = Number(targetWindow.sessionStorage.getItem(RECOVERY_STORAGE_KEY) || 0);
      if (previousAttempt > 0 && now - previousAttempt < RECOVERY_COOLDOWN_MS) return;
      targetWindow.sessionStorage.setItem(RECOVERY_STORAGE_KEY, String(now));
    } catch {
      // Storage may be disabled. Do not reload without a loop-prevention guard.
      return;
    }

    let reloadStarted = false;
    let fallbackTimer: number | undefined;
    const reload = () => {
      if (reloadStarted) return;
      reloadStarted = true;
      if (fallbackTimer !== undefined) targetWindow.clearTimeout(fallbackTimer);
      targetWindow.location.reload();
    };

    // Always recover even if the service-worker update request hangs.
    fallbackTimer = targetWindow.setTimeout(reload, RELOAD_FALLBACK_MS);
    if (!('serviceWorker' in targetWindow.navigator)) {
      reload();
      return;
    }

    void targetWindow.navigator.serviceWorker
      .getRegistration()
      .then((registration) => registration?.update())
      .catch(() => undefined)
      .finally(reload);
  });
}

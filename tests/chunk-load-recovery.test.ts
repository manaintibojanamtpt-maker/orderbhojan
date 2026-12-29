import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { installChunkLoadRecovery } from '../src/lib/chunkLoadRecovery';

type PreloadHandler = (event: Event) => void;

function createMockWindow(pathname = '/orders', options?: { serviceWorker?: boolean; storageThrows?: boolean }) {
  let handler: PreloadHandler | undefined;
  let reloadCount = 0;
  let preventDefaultCount = 0;
  let updateCount = 0;
  let timerCallback: (() => void) | undefined;
  const storage = new Map<string, string>();

  const mock = {
    location: {
      pathname,
      reload: () => { reloadCount += 1; },
    },
    sessionStorage: {
      getItem: (key: string) => {
        if (options?.storageThrows) throw new Error('storage disabled');
        return storage.get(key) ?? null;
      },
      setItem: (key: string, value: string) => {
        if (options?.storageThrows) throw new Error('storage disabled');
        storage.set(key, value);
      },
    },
    navigator: options?.serviceWorker === false
      ? {}
      : {
          serviceWorker: {
            getRegistration: async () => ({
              update: async () => { updateCount += 1; },
            }),
          },
        },
    addEventListener: (type: string, callback: EventListenerOrEventListenerObject) => {
      if (type === 'vite:preloadError') {
        handler = callback as PreloadHandler;
      }
    },
    setTimeout: (callback: () => void) => {
      timerCallback = callback;
      return 1;
    },
    clearTimeout: () => {},
  } as unknown as Window;

  return {
    window: mock,
    fire: () => {
      const event = {
        preventDefault: () => { preventDefaultCount += 1; },
      } as unknown as Event;
      handler?.(event);
    },
    flush: async () => {
      await new Promise((resolve) => setTimeout(resolve, 0));
    },
    runFallbackTimer: () => timerCallback?.(),
    stats: () => ({ reloadCount, preventDefaultCount, updateCount }),
  };
}

describe('Vite lazy-chunk recovery', () => {
  it('updates the service worker and reloads once for a stale chunk on the orders route', async () => {
    const browser = createMockWindow('/orders');
    installChunkLoadRecovery(browser.window);

    browser.fire();
    await browser.flush();

    assert.deepEqual(browser.stats(), {
      reloadCount: 1,
      preventDefaultCount: 1,
      updateCount: 1,
    });
  });

  it('does not reload repeatedly when the same release has another chunk failure', async () => {
    const browser = createMockWindow('/orders');
    installChunkLoadRecovery(browser.window);

    browser.fire();
    await browser.flush();
    browser.fire();
    await browser.flush();

    assert.deepEqual(browser.stats(), {
      reloadCount: 1,
      preventDefaultCount: 2,
      updateCount: 1,
    });
  });

  it('does not reload while checkout, payment, cart or owner work may be in progress', () => {
    for (const route of ['/checkout', '/checkout/address', '/payment/success', '/cart', '/owner/orders']) {
      const browser = createMockWindow(route);
      installChunkLoadRecovery(browser.window);
      browser.fire();
      assert.deepEqual(
        browser.stats(),
        { reloadCount: 0, preventDefaultCount: 0, updateCount: 0 },
        `must not auto-reload on ${route}`,
      );
    }
  });

  it('uses a bounded reload fallback if the service worker update stalls', () => {
    const browser = createMockWindow('/orders');
    installChunkLoadRecovery(browser.window);

    browser.fire();
    browser.runFallbackTimer();

    assert.equal(browser.stats().reloadCount, 1);
  });

  it('does not reload if session storage is unavailable, avoiding a reload loop', () => {
    const browser = createMockWindow('/orders', { storageThrows: true });
    installChunkLoadRecovery(browser.window);
    browser.fire();

    assert.deepEqual(browser.stats(), {
      reloadCount: 0,
      preventDefaultCount: 1,
      updateCount: 0,
    });
  });

  it('reloads once when service workers are unavailable', () => {
    const browser = createMockWindow('/orders', { serviceWorker: false });
    installChunkLoadRecovery(browser.window);
    browser.fire();

    assert.equal(browser.stats().reloadCount, 1);
  });
});

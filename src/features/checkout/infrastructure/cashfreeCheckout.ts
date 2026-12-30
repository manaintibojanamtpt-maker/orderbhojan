import { createPaymentScriptLoader } from './paymentScriptLoader';
import { withRequestDeadline, waitForSignal } from '@/lib/requestDeadline';
import { getAppConfig } from '@/config';
import { fetchBearerToken } from '@/features/auth/application/authService';

const CASHFREE_SCRIPT_ID = 'cashfree-checkout-js';
const CASHFREE_SCRIPT_URL = 'https://sdk.cashfree.com/js/v3/cashfree.js';

let cashfreeCheckoutOpen = false;

interface CashfreeWindow extends Window {
  Cashfree?: (options: { mode: 'sandbox' | 'production' }) => {
    checkout: (options: {
      paymentSessionId: string;
      redirectTarget?: '_self' | '_blank' | '_top' | '_modal' | HTMLElement;
    }) => Promise<{
      error?: { message?: string };
      redirect?: boolean;
      paymentDetails?: { paymentMessage?: string };
    }>;
  };
}

const loadSdk = createPaymentScriptLoader({
  id: CASHFREE_SCRIPT_ID,
  src: CASHFREE_SCRIPT_URL,
  ready: () => Boolean((window as CashfreeWindow).Cashfree),
  active: () => cashfreeCheckoutOpen,
  document: () => document,
});

function loadCashfreeScript(): Promise<boolean> {
  return typeof window === 'undefined' ? Promise.resolve(false) : loadSdk();
}

function getApiBaseUrl(): string {
  return getAppConfig().marketplaceApiBaseUrl.replace(/\/$/, '');
}

async function cashfreeRequestHeaders(): Promise<HeadersInit> {
  const headers: Record<string, string> = { 'Content-Type': 'application/json' };
  const token = await fetchBearerToken();
  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }
  return headers;
}

async function cashfreeFetchJson<T>(path: string, body: Record<string, unknown>): Promise<T> {
  return withRequestDeadline(30_000, undefined, async (signal) => {
    const headers = await waitForSignal(cashfreeRequestHeaders, signal);
    const response = await waitForSignal(
      () =>
        fetch(getApiBaseUrl() + path, {
          method: 'POST',
          headers,
          body: JSON.stringify(body),
          signal,
        }),
      signal,
    );
    const data = (await waitForSignal(() => response.json(), signal)) as T & {
      success?: boolean;
      error?: string;
    };
    if (!response.ok || data.success !== true) {
      throw new Error(data.error || 'Cashfree payment request failed.');
    }
    return data;
  });
}

export async function runCashfreeCheckoutFlow(params: {
  readonly draftId: string;
  readonly userId?: string | null;
  readonly orderNumber?: number | string | null;
}): Promise<{ readonly orderId: string; readonly orderNumber: string | null }> {
  const created = await cashfreeFetchJson<{
    success: boolean;
    orderId: string;
    paymentSessionId: string;
    environment?: 'sandbox' | 'production';
  }>('/api/create-cashfree-order', {
    draftId: params.draftId,
    userId: params.userId ?? undefined,
    returnUrl:
      typeof window !== 'undefined'
        ? `${window.location.origin}/orders/${encodeURIComponent(params.draftId)}/track`
        : undefined,
  });

  const loaded = await loadCashfreeScript();
  const CashfreeFactory = (window as CashfreeWindow).Cashfree;
  if (!loaded || !CashfreeFactory) {
    throw new Error(
      'Cashfree SDK failed to load. Please disable your adblocker or try Cash on Delivery.',
    );
  }

  if (cashfreeCheckoutOpen) {
    throw new Error('Payment is already in progress. Close the payment window and try again.');
  }

  cashfreeCheckoutOpen = true;
  try {
    const cashfree = CashfreeFactory({
      mode: created.environment === 'sandbox' ? 'sandbox' : 'production',
    });
    const result = await cashfree.checkout({
      paymentSessionId: created.paymentSessionId,
      redirectTarget: '_modal',
    });
    if (result.error) {
      throw new Error(result.error.message || 'Payment cancelled or failed.');
    }
  } finally {
    cashfreeCheckoutOpen = false;
  }

  const verified = await cashfreeFetchJson<{
    success: boolean;
    verified: boolean;
    orderId: string;
    orderNumber?: number | string | null;
  }>('/api/verify-cashfree-payment', {
    orderId: created.orderId,
    draftId: params.draftId,
  });

  return {
    orderId: verified.orderId || params.draftId,
    orderNumber:
      verified.orderNumber != null
        ? String(verified.orderNumber)
        : params.orderNumber != null
          ? String(params.orderNumber)
          : null,
  };
}

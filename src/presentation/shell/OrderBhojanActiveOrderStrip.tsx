import { useEffect, useMemo, useState, type MouseEvent } from 'react';
import { CheckCircle2, Clock, Package, Sparkles, Truck, X, type LucideIcon } from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import { useOrdersList } from '@/features/orders';
import { normalizeTrackingStatus } from '@/features/tracking/utils/trackingSteps';
import { useAuth } from '@/shared/providers/AuthProvider';
import type { OrderSummary } from '@/types/marketplace';

const TERMINAL_ORDER_STATUSES = new Set([
  'DELIVERED',
  'CANCELLED',
  'REJECTED',
  'ACCEPTANCE_EXPIRED',
  'COMPLETED',
  'FAILED',
]);

export interface ActiveOrderDisplayConfig {
  readonly label: string;
  readonly icon: LucideIcon;
  readonly colorClass: string;
  readonly bgClass: string;
}

export function isActiveCustomerOrder(order: OrderSummary | null | undefined): order is OrderSummary {
  if (!order || !order.orderId) return false;
  const normalized = normalizeTrackingStatus(order.status);
  return !TERMINAL_ORDER_STATUSES.has(normalized);
}

export function findActiveCustomerOrder(orders: readonly OrderSummary[]): OrderSummary | null {
  const active = orders.filter(isActiveCustomerOrder);
  if (active.length === 0) return null;
  return [...active].sort((a, b) => Date.parse(b.createdAt) - Date.parse(a.createdAt))[0] ?? null;
}

export function getActiveOrderDisplayConfig(rawStatus: string): ActiveOrderDisplayConfig {
  const upper = rawStatus.trim().toUpperCase();
  if (upper === 'READY_FOR_PICKUP' || upper === 'READY') {
    return {
      label: 'Ready for pickup',
      icon: CheckCircle2,
      colorClass: 'text-emerald-400',
      bgClass: 'bg-emerald-500/15',
    };
  }
  if (upper === 'RIDER_ASSIGNED' || upper === 'RIDER_ARRIVED' || upper === 'PICKED_UP') {
    return {
      label: 'On the way',
      icon: Truck,
      colorClass: 'text-emerald-400',
      bgClass: 'bg-emerald-500/15',
    };
  }
  if (upper === 'PREPARATION_DELAYED') {
    return {
      label: 'Preparing your meal',
      icon: Package,
      colorClass: 'text-indigo-400',
      bgClass: 'bg-indigo-500/15',
    };
  }

  const status = normalizeTrackingStatus(rawStatus);
  switch (status) {
    case 'PAYMENT_VERIFICATION':
      return {
        label: 'Payment verification',
        icon: Clock,
        colorClass: 'text-orange-400',
        bgClass: 'bg-orange-500/15',
      };
    case 'PLACED':
      return {
        label: 'Order placed',
        icon: Clock,
        colorClass: 'text-orange-400',
        bgClass: 'bg-orange-500/15',
      };
    case 'ACCEPTED':
      return {
        label: 'Restaurant accepted',
        icon: Sparkles,
        colorClass: 'text-amber-400',
        bgClass: 'bg-amber-500/15',
      };
    case 'PREPARING':
      return {
        label: 'Preparing your meal',
        icon: Package,
        colorClass: 'text-indigo-400',
        bgClass: 'bg-indigo-500/15',
      };
    case 'OUT_FOR_DELIVERY':
      return {
        label: 'On the way',
        icon: Truck,
        colorClass: 'text-emerald-400',
        bgClass: 'bg-emerald-500/15',
      };
    default:
      return {
        label: 'Order placed',
        icon: Clock,
        colorClass: 'text-orange-400',
        bgClass: 'bg-orange-500/15',
      };
  }
}

export function dismissedStorageKey(orderId: string): string {
  return `ob_active_order_dismissed_${orderId}`;
}

export function readDismissedStatus(orderId: string): string | null {
  if (typeof window === 'undefined') return null;
  try {
    return window.localStorage.getItem(dismissedStorageKey(orderId));
  } catch {
    return null;
  }
}

export function writeDismissedStatus(orderId: string, status: string): void {
  if (typeof window === 'undefined') return;
  try {
    window.localStorage.setItem(dismissedStorageKey(orderId), status);
  } catch {
    /* ignore storage failures */
  }
}

/**
 * Real-time Active Order Strip floating above the bottom navigation.
 * Uses real authenticated customer orders from useOrdersList() and restores
 * visibility automatically whenever the order status transitions.
 */
export function OrderBhojanActiveOrderStrip() {
  const { isAuthenticated } = useAuth();
  const navigate = useNavigate();
  const ordersQuery = useOrdersList();

  const activeOrder = useMemo(() => {
    if (!isAuthenticated) return null;
    return findActiveCustomerOrder(ordersQuery.data?.orders ?? []);
  }, [isAuthenticated, ordersQuery.data?.orders]);

  const normalizedStatus = activeOrder ? normalizeTrackingStatus(activeOrder.status) : '';
  const [dismissedForStatus, setDismissedForStatus] = useState<string | null>(null);

  useEffect(() => {
    if (!activeOrder) {
      setDismissedForStatus(null);
      return;
    }
    setDismissedForStatus(readDismissedStatus(activeOrder.orderId));
  }, [activeOrder?.orderId, normalizedStatus]);

  const visible = Boolean(activeOrder && dismissedForStatus !== normalizedStatus);

  useEffect(() => {
    if (typeof document === 'undefined') return;
    document.documentElement.style.setProperty(
      '--ob-active-order-strip-offset',
      visible ? '68px' : '0px',
    );
    return () => {
      document.documentElement.style.setProperty('--ob-active-order-strip-offset', '0px');
    };
  }, [visible]);

  if (!activeOrder || !visible) {
    return null;
  }

  const config = getActiveOrderDisplayConfig(activeOrder.status);
  const Icon = config.icon;

  const handleDismiss = (e: MouseEvent<HTMLButtonElement>) => {
    e.stopPropagation();
    writeDismissedStatus(activeOrder.orderId, normalizedStatus);
    setDismissedForStatus(normalizedStatus);
  };

  return (
    <div
      className="pointer-events-none fixed inset-x-0 z-40 flex justify-center px-4"
      style={{
        bottom: 'calc(5rem + max(env(safe-area-inset-bottom, 0px), var(--ob-safe-bottom, 0px)))',
      }}
      data-testid="active-order-strip"
    >
      <div
        role="button"
        tabIndex={0}
        onClick={() => navigate(`/orders/${activeOrder.orderId}/track`)}
        onKeyDown={(e) => {
          if (e.key === 'Enter' || e.key === ' ') {
            e.preventDefault();
            navigate(`/orders/${activeOrder.orderId}/track`);
          }
        }}
        className="pointer-events-auto flex w-full max-w-sm cursor-pointer items-center justify-between gap-3 rounded-2xl border border-white/10 bg-[#14100D]/95 px-4 py-2.5 text-[#FFF5E9] shadow-[0_14px_34px_rgba(0,0,0,0.55)] backdrop-blur-xl transition active:scale-[0.98]"
        aria-label={`Active order: ${config.label}`}
      >
        <div className="flex min-w-0 items-center gap-3">
          <div className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-xl ${config.bgClass} ${config.colorClass}`}>
            <Icon className="h-4 w-4" aria-hidden />
          </div>
          <div className="min-w-0">
            <p className="text-[10px] font-extrabold uppercase tracking-[0.18em] text-[#B8ACA0]/70 leading-none mb-1">
              Active Order
            </p>
            <p className="truncate text-[13px] font-bold text-[#FFF5E9] leading-none">
              {config.label}
            </p>
          </div>
        </div>

        <div className="flex shrink-0 items-center gap-2.5 border-l border-white/10 pl-3">
          <div className="flex flex-col items-center">
            <span className="mb-1 h-1.5 w-1.5 rounded-full bg-emerald-500 animate-pulse shadow-[0_0_8px_rgba(16,185,129,0.85)]" />
            <span className="text-[9px] font-extrabold uppercase tracking-widest text-emerald-400 leading-none">
              Live
            </span>
          </div>
          <button
            type="button"
            onClick={handleDismiss}
            className="flex h-7 w-7 items-center justify-center rounded-lg bg-white/5 text-[#B8ACA0] transition hover:bg-white/15 hover:text-white"
            aria-label="Dismiss active order strip"
            data-testid="active-order-strip-dismiss"
          >
            <X className="h-3.5 w-3.5" aria-hidden />
          </button>
        </div>
      </div>
    </div>
  );
}

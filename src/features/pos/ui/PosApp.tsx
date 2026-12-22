import React, { useState, useEffect, useMemo } from 'react';
import {
  Wifi,
  WifiOff,
  Volume2,
  VolumeX,
  Maximize,
  Minimize,
  Clock,
  ShoppingBag,
  ChefHat,
  Receipt,
  TrendingUp,
  Sparkles,
  Package,
  RefreshCw,
} from 'lucide-react';
import { posDb } from '../db/posDatabase';
import { getOrderSyncService } from '../services/orderSyncService';
import { useAuthorizedPosTenant } from '../hooks/useAuthorizedPosTenant';
import { useTheme } from '@/features/theme/themeService';
import {
  FernlyAppShell,
  useFernlyAccent,
  type FernlyNavGroup,
} from '@/components/ui/fernly-shell';
import { getFirebaseAuth } from '@/firebase/init';
import { getAppConfig } from '@/config';
import { audioAlert } from '../services/audioAlertService';
import { wakeLockService } from '../services/wakeLockService';
import type { PosOrder } from '../domain/pos.types';
import type { QueueHealth } from '../services/posCommandPlanner';
import { OnlineOrdersScreen } from './OnlineOrdersScreen';
import { WalkInBillingScreen } from './WalkInBillingScreen';
import { KotScreen } from './KotScreen';
import { EodReconciliationScreen } from './EodReconciliationScreen';
import { OwnerIntelligenceScreen } from './OwnerIntelligenceScreen';
import { MenuStockScreen } from './MenuStockScreen';
import './ThermalReceiptStyles.css';

type PosTab = 'ONLINE_ORDERS' | 'WALK_IN' | 'KOT' | 'EOD' | 'OWNER_INTELLIGENCE' | 'MENU_STOCK';

const EMPTY_HEALTH: QueueHealth = {
  pending: 0,
  inFlight: 0,
  blocked: 0,
  oldestPendingAgeMs: 0,
  offline: false,
  awaitingAuth: false,
};

/** Stable per-install identifier used for traceability and command ordering. */
const resolveDeviceId = (): string => {
  if (typeof localStorage === 'undefined') return 'pos-unknown-device';
  const existing = localStorage.getItem('bhojan_pos_device_id');
  if (existing) return existing;
  const generated = `pos_${Math.random().toString(36).slice(2, 10)}${Date.now().toString(36)}`;
  localStorage.setItem('bhojan_pos_device_id', generated);
  return generated;
};

export const PosApp: React.FC = () => {
  /**
   * The tenant this terminal may act on. Resolved from the signed-in account's
   * server-side memberships; there is no hardcoded id to fall back on, so until
   * this resolves there is no tenant and nothing can trade.
   */
  const tenant = useAuthorizedPosTenant();
  const { effectiveTheme, setTheme } = useTheme();
  const [accent] = useFernlyAccent('#1d7347');
  const [activeTab, setActiveTab] = useState<PosTab>('ONLINE_ORDERS');
  const [isOnline, setIsOnline] = useState(typeof navigator !== 'undefined' ? navigator.onLine : true);
  const [syncQueueCount, setSyncQueueCount] = useState(0);
  const [isSyncing, setIsSyncing] = useState(false);
  const [isMuted, setIsMuted] = useState(audioAlert.getMuted());
  const [isFullscreen, setIsFullscreen] = useState(false);
  const [currentTime, setCurrentTime] = useState(new Date().toLocaleTimeString());
  const [orders, setOrders] = useState<PosOrder[]>([]);
  const [activeKotsCount, setActiveKotsCount] = useState(0);
  const [queueHealth, setQueueHealth] = useState<QueueHealth>(EMPTY_HEALTH);
  const [blockedDetail, setBlockedDetail] = useState<string | null>(null);
  const [reauthNotice, setReauthNotice] = useState<string | null>(null);
  const [deviceId] = useState(resolveDeviceId);

  const restaurantId = tenant.tenantId ?? '';
  const restaurantName = tenant.tenantName;
  /** No authorized tenant means nothing below this may run. */
  const hasTenant = tenant.status === 'ready' && restaurantId.length > 0;

  // One service instance per tab; it owns the durable queue lifecycle.
  const syncService = useMemo(
    () =>
      getOrderSyncService(
        async () => {
          const auth = getFirebaseAuth();
          const user = auth?.currentUser;
          if (!user) return null;
          // Fresh token per attempt so an offline queue does not replay with an
          // expired credential.
          return user.getIdToken();
        },
        getAppConfig().marketplaceApiBaseUrl
      ),
    []
  );

  // Screen Wake Lock API for Nokia tablet
  useEffect(() => {
    wakeLockService.requestWakeLock();
    return () => {
      wakeLockService.releaseWakeLock();
    };
  }, []);

  // Clock
  useEffect(() => {
    const timer = window.setInterval(() => {
      setCurrentTime(new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' }));
    }, 1000);
    return () => window.clearInterval(timer);
  }, []);

  // Online / Offline monitor
  useEffect(() => {
    const handleOnline = () => {
      setIsOnline(true);
      syncService.flushSyncQueue().catch(() => {});
    };
    const handleOffline = () => setIsOnline(false);

    window.addEventListener('online', handleOnline);
    window.addEventListener('offline', handleOffline);
    return () => {
      window.removeEventListener('online', handleOnline);
      window.removeEventListener('offline', handleOffline);
    };
  }, [syncService]);

  // Queue health, recovery and periodic flush.
  useEffect(() => {
    /**
     * Nothing is initialized until a tenant is authorized. Binding the queue to
     * an empty tenant would recover and flush against a scope that belongs to
     * nobody.
     */
    if (!hasTenant) return;

    let cancelled = false;
    const bind = async () => {
      /**
       * Releasing the lease before taking the next one is what makes a switch
       * safe. The lease is per device, so without this the previous tenant's
       * ownership would still be held while the queue refills for the new
       * tenant, and a stale worker could keep draining the old scope.
       */
      syncService.stopListening();
      await syncService.shutdown();
      if (cancelled) return;

      await syncService.initialize({ tenantId: restaurantId, deviceId });
      if (cancelled) return;
      await syncService.flushSyncQueue();
    };
    void bind().catch(() => undefined);

    const unsubscribeHealth = syncService.onQueueHealth((health) => {
      if (cancelled) return;
      setQueueHealth(health);
      setSyncQueueCount(health.pending + health.inFlight);
      setIsSyncing(health.inFlight > 0);
      setIsOnline(!health.offline);
    });
    const unsubscribeReauth = syncService.onReauthRequired((detail) => {
      if (cancelled) return;
      setReauthNotice(detail);
    });

    const interval = window.setInterval(() => {
      void syncService.flushSyncQueue().catch(() => undefined);
    }, 5000);
    return () => {
      cancelled = true;
      window.clearInterval(interval);
      unsubscribeHealth();
      unsubscribeReauth();
      syncService.stopListening();
      // Hand ownership back on switch and on unmount so another tab, or the
      // next tenant, can flush without waiting for expiry.
      void syncService.shutdown();
    };
  }, [syncService, restaurantId, deviceId, hasTenant]);

  // Surface actionable sync failures instead of hiding them in the queue.
  useEffect(() => {
    if (queueHealth.blocked === 0) {
      setBlockedDetail(null);
      return;
    }
    let cancelled = false;
    void syncService.getBlockedCommands().then(async (items) => {
      if (cancelled || items.length === 0) return;
      const newest = items[items.length - 1];
      setBlockedDetail(
        `${items.length} queued action${items.length === 1 ? '' : 's'} need attention: ${newest.failureDetail ?? 'sync failed'}`
      );
    });
    return () => {
      cancelled = true;
    };
  }, [queueHealth.blocked, syncService]);

  const handleRetryBlocked = async () => {
    await syncService.releaseAuthBlocked();
    setReauthNotice(null);
    await syncService.flushSyncQueue();
  };

  // Refresh orders and KOTs count from local Dexie DB
  const refreshOrders = async () => {
    const records = await posDb.getOrders(restaurantId);
    setOrders(records);

    const pendingKots = await posDb.kots
      .where('restaurantId')
      .equals(restaurantId)
      .filter((k) => k.status !== 'READY')
      .count();
    setActiveKotsCount(pendingKots);
  };

  // Start real-time Firestore sync & new order notifications
  useEffect(() => {
    if (!hasTenant) return;
    refreshOrders();
    syncService.startListening(restaurantId);

    const unsubscribeNewOrder = syncService.onNewOrder(() => {
      refreshOrders();
    });

    return () => {
      unsubscribeNewOrder();
      syncService.stopListening();
    };
  }, [restaurantId, syncService, hasTenant]);

  const toggleFullscreen = () => {
    if (!document.fullscreenElement) {
      document.documentElement.requestFullscreen().then(() => setIsFullscreen(true)).catch(() => {});
    } else {
      document.exitFullscreen().then(() => setIsFullscreen(false)).catch(() => {});
    }
  };

  const toggleSound = () => {
    const muted = audioAlert.toggleMute();
    setIsMuted(muted);
  };

  const newOrdersCount = orders.filter((o) => o.orderStatus === 'NEW').length;

  /**
   * Authorization gate. Until the server has confirmed a tenant this account may
   * use, the shell renders no POS surface at all. This is the fail-closed
   * boundary: there is deliberately no branch here that substitutes a default
   * tenant, because that branch is what the hardcoded id used to be.
   */
  if (!hasTenant) {
    return (
      <div className={`fy-root ${effectiveTheme === 'dark' ? 'fy-dark' : ''} min-h-screen bg-zinc-950 text-white flex items-center justify-center p-6 font-sans`}>
        <div className="max-w-lg w-full rounded-2xl border border-zinc-800 bg-zinc-900 p-8 flex flex-col gap-5">
          <div className="flex items-center gap-3">
            <div className="w-11 h-11 rounded-xl bg-amber-500 text-zinc-950 flex items-center justify-center font-black text-lg">
              OB
            </div>
            <div>
              <div className="text-sm font-black tracking-tight">ORDERBHOJAN POS</div>
              <div className="text-xs text-zinc-400 font-semibold">Terminal setup</div>
            </div>
          </div>

          {tenant.status === 'loading' && (
            <div className="flex items-center gap-3 text-sm text-zinc-300">
              <RefreshCw className="w-4 h-4 animate-spin" />
              Checking which restaurant this terminal may use…
            </div>
          )}

          {tenant.status === 'locked_out' && (
            <>
              <div className="rounded-xl border border-amber-700 bg-amber-950/40 px-4 py-3 text-sm text-amber-200">
                {tenant.message}
              </div>
              <p className="text-xs text-zinc-400 leading-relaxed">
                The POS only operates a restaurant you are a member of. This terminal will not open a
                register for a restaurant your account has not been given access to.
              </p>

              {tenant.tenants.length > 0 && (
                <div className="flex flex-col gap-2 pt-2 border-t border-zinc-800">
                  <div className="text-xs font-bold text-zinc-300 uppercase tracking-wide">
                    Choose one of your authorized restaurants:
                  </div>
                  <div className="flex flex-col gap-2 max-h-48 overflow-y-auto">
                    {tenant.tenants.map((t) => (
                      <button
                        key={t.tenantId}
                        onClick={() => {
                          if (typeof window !== 'undefined') {
                            const url = new URL(window.location.href);
                            url.searchParams.set('tenantId', t.tenantId);
                            window.location.href = url.pathname + url.search;
                          }
                        }}
                        className="px-4 py-2.5 rounded-xl border border-zinc-700 bg-zinc-800 hover:bg-zinc-700 text-left text-xs font-semibold text-zinc-200 flex items-center justify-between transition-colors"
                      >
                        <span className="font-bold text-zinc-100">{t.name || t.tenantId}</span>
                        <span className="text-[10px] uppercase font-bold text-amber-400 bg-amber-400/10 px-2 py-0.5 rounded">
                          {t.role}
                        </span>
                      </button>
                    ))}
                  </div>
                </div>
              )}

              <div className="flex flex-col sm:flex-row gap-3">
                <a
                  href={`/auth?returnTo=${encodeURIComponent(typeof window !== 'undefined' ? window.location.pathname + window.location.search : '/pos')}`}
                  className="min-h-[48px] px-5 rounded-xl bg-amber-500 text-zinc-950 font-black text-xs uppercase flex items-center justify-center gap-2 hover:bg-amber-400 transition-colors"
                >
                  Sign in to BhojanOS
                </a>
                <button
                  onClick={() => void tenant.refresh()}
                  className="min-h-[48px] px-5 rounded-xl border border-zinc-700 bg-zinc-800 text-zinc-200 font-black text-xs uppercase flex items-center justify-center gap-2 hover:bg-zinc-700 transition-colors"
                >
                  <RefreshCw className="w-4 h-4" />
                  Try again
                </button>
              </div>
            </>
          )}

          {tenant.status === 'error' && (
            <>
              <div className="rounded-xl border border-rose-800 bg-rose-950/40 px-4 py-3 text-sm text-rose-200">
                {tenant.message}
              </div>
              <button
                onClick={() => void tenant.refresh()}
                className="min-h-[48px] px-5 rounded-xl bg-amber-500 text-zinc-950 font-black text-xs uppercase flex items-center justify-center gap-2"
              >
                <RefreshCw className="w-4 h-4" />
                Retry
              </button>
            </>
          )}
        </div>
      </div>
    );
  }

  const posNavGroups: FernlyNavGroup[] = [
    {
      id: 'service',
      label: 'Service',
      items: [
        { id: 'ONLINE_ORDERS', label: 'Online Orders', shortLabel: 'Orders', icon: ShoppingBag, badge: newOrdersCount > 0 ? newOrdersCount : undefined, mobilePrimary: true },
        { id: 'WALK_IN', label: 'Walk-in Billing', shortLabel: 'Billing', icon: Receipt, mobilePrimary: true },
        { id: 'KOT', label: 'Kitchen (KOT)', shortLabel: 'KOT', icon: ChefHat, badge: activeKotsCount > 0 ? activeKotsCount : undefined, mobilePrimary: true },
      ],
    },
    {
      id: 'backoffice',
      label: 'Operations',
      items: [
        { id: 'EOD', label: 'EOD & Cash', icon: TrendingUp },
        { id: 'OWNER_INTELLIGENCE', label: 'Insights', icon: Sparkles },
        { id: 'MENU_STOCK', label: 'Menu & Stock', icon: Package },
      ],
    },
  ];

  const hasSyncBanner = Boolean(reauthNotice || blockedDetail || queueHealth.oldestPendingAgeMs > 5 * 60_000);

  return (
    <FernlyAppShell
      workspaceName="IntiBojanam POS"
      workspaceBadge={restaurantName || 'Tablet PWA'}
      navGroups={posNavGroups}
      activeNavId={activeTab}
      onNavigate={(id) => setActiveTab(id as PosTab)}
      theme={effectiveTheme}
      onThemeChange={setTheme}
      accent={accent}
      className="select-none"
      sidebarSummary={{
        title: isOnline ? (isSyncing ? 'Syncing queue…' : 'POS Online') : 'Offline Mode',
        subtitle: syncQueueCount > 0 ? `${syncQueueCount} actions queued` : `Device ${deviceId.slice(-6)}`,
        progressPct: isOnline && syncQueueCount === 0 ? 100 : 50,
        actionLabel: 'New Walk-in Bill',
        onAction: () => setActiveTab('WALK_IN'),
      }}
      user={{
        name: tenant.role ? `POS · ${tenant.role}` : 'POS Terminal',
        subtitle: restaurantName || deviceId,
      }}
      toolbarActions={
        <div className="flex items-center gap-1.5 sm:gap-2">
          {tenant.tenants.length > 1 && (
            <select
              value={restaurantId}
              disabled={tenant.status === 'switching'}
              onChange={(event) => void tenant.switchTenant(event.target.value)}
              className="hidden h-10 max-w-[150px] rounded-full border border-[var(--border)] bg-[var(--card)] px-3 text-xs font-semibold text-[var(--foreground)] sm:block disabled:opacity-50"
              aria-label="Select restaurant"
            >
              {tenant.tenants.map((entry) => (
                <option key={entry.tenantId} value={entry.tenantId}>
                  {entry.name ?? entry.tenantId}
                </option>
              ))}
            </select>
          )}

          <div
            className={`hidden sm:inline-flex h-10 items-center gap-2 rounded-full px-3 text-xs font-bold ${
              !isOnline
                ? 'bg-[var(--fy-rose-bg)] text-[var(--fy-rose)]'
                : isSyncing
                  ? 'bg-[var(--fy-amber-bg)] text-[var(--fy-amber)]'
                  : 'bg-[var(--fy-soft)] text-[var(--fy-text)]'
            }`}
          >
            {!isOnline ? (
              <WifiOff className="h-4 w-4" />
            ) : isSyncing ? (
              <RefreshCw className="h-4 w-4 animate-spin" />
            ) : (
              <Wifi className="h-4 w-4" />
            )}
            <span>{!isOnline ? 'OFFLINE' : isSyncing ? 'SYNCING' : 'ONLINE'}</span>
            {syncQueueCount > 0 ? <span className="rounded-full bg-black/10 px-1.5 py-0.5 text-[10px]">{syncQueueCount}</span> : null}
          </div>

          <button
            type="button"
            onClick={toggleSound}
            className="fy-focus grid h-10 w-10 place-items-center rounded-full bg-[var(--card)] text-[var(--foreground)] sm:h-11 sm:w-11"
            title={isMuted ? 'Unmute Sound' : 'Mute Sound'}
            aria-label={isMuted ? 'Unmute Sound' : 'Mute Sound'}
          >
            {isMuted ? <VolumeX className="h-[18px] w-[18px] text-[var(--fy-rose)]" /> : <Volume2 className="h-[18px] w-[18px] text-[var(--fy-mark)]" />}
          </button>

          <button
            type="button"
            onClick={toggleFullscreen}
            className="fy-focus hidden h-11 w-11 place-items-center rounded-full bg-[var(--card)] text-[var(--foreground)] sm:grid"
            title="Toggle Tablet Fullscreen"
            aria-label="Toggle Tablet Fullscreen"
          >
            {isFullscreen ? <Minimize className="h-[18px] w-[18px]" /> : <Maximize className="h-[18px] w-[18px]" />}
          </button>

          <div className="hidden xl:flex items-center gap-1.5 px-2 text-xs font-mono text-[var(--muted-foreground)]">
            <Clock className="h-3.5 w-3.5" />
            <span>{currentTime}</span>
          </div>
        </div>
      }
      banner={
        hasSyncBanner ? (
          <div className="flex flex-col gap-1.5">
            {reauthNotice && (
              <div className="flex items-center justify-between gap-3 rounded-2xl border border-amber-500/30 bg-[var(--fy-amber-bg)] px-4 py-2 text-xs text-[var(--fy-amber)]">
                <span className="font-semibold">{reauthNotice}</span>
                <button
                  type="button"
                  onClick={handleRetryBlocked}
                  className="fy-primary rounded-full px-3 py-1.5 text-[11px] font-bold uppercase"
                >
                  Resume sync
                </button>
              </div>
            )}
            {blockedDetail && (
              <div className="flex items-center justify-between gap-3 rounded-2xl border border-rose-500/30 bg-[var(--fy-rose-bg)] px-4 py-2 text-xs text-[var(--fy-rose)]">
                <span className="font-semibold">{blockedDetail}</span>
                <span className="text-[10px] uppercase opacity-80">recorded locally — reconcile before close</span>
              </div>
            )}
            {!reauthNotice && !blockedDetail && queueHealth.oldestPendingAgeMs > 5 * 60_000 && (
              <div className="rounded-2xl border border-[var(--border)] bg-[var(--card)] px-4 py-2 text-xs text-[var(--muted-foreground)]">
                {queueHealth.pending} action(s) waiting for the server — oldest queued for{' '}
                {Math.round(queueHealth.oldestPendingAgeMs / 60000)} min.
              </div>
            )}
          </div>
        ) : undefined
      }
    >
      <div className="flex h-full min-h-[540px] flex-col">
        {activeTab === 'ONLINE_ORDERS' && (
          <OnlineOrdersScreen
            orders={orders}
            restaurantId={restaurantId}
            restaurantName={restaurantName}
            deviceId={deviceId}
            onRefresh={refreshOrders}
          />
        )}

        {activeTab === 'WALK_IN' && (
          <WalkInBillingScreen
            restaurantId={restaurantId}
            restaurantName={restaurantName}
            deviceId={deviceId}
            onOrderCreated={refreshOrders}
          />
        )}

        {activeTab === 'KOT' && (
          <KotScreen restaurantId={restaurantId} />
        )}

        {activeTab === 'EOD' && (
          <EodReconciliationScreen
            restaurantId={restaurantId}
            restaurantName={restaurantName}
          />
        )}

        {activeTab === 'OWNER_INTELLIGENCE' && (
          <OwnerIntelligenceScreen restaurantId={restaurantId} />
        )}

        {activeTab === 'MENU_STOCK' && (
          <MenuStockScreen restaurantId={restaurantId} />
        )}
      </div>
    </FernlyAppShell>
  );
};

export default PosApp;

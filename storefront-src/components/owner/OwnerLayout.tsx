import React, { useEffect, useState } from 'react';
import { useNavigate, useLocation } from 'react-router-dom';
import { Copy, ExternalLink, CheckCircle2, AlertCircle, Volume2, VolumeX, ClipboardList, Shield } from 'lucide-react';
import { useAuth } from '../../context/AuthContext';
import { useTheme } from '../../context/ThemeContext';
import {
  FernlyAppShell,
  useFernlyAccent,
  type FernlyNavGroup,
} from '../ui/fernly-shell';
import { DashboardRealtimeProvider } from '../../context/DashboardRealtimeProvider';
import { OrderAlertProvider, useOrderAlerts } from '../../hooks/useOrderAlerts';
import { NotificationBell } from '../../modules/notifications/NotificationBell';
import { useEntitlements } from '../../hooks/useEntitlements';
import { useTenant } from '../../context/TenantContext';
import { sendEmailVerification } from 'firebase/auth';
import toast from 'react-hot-toast';
import { EnvironmentConfig } from '../../config/environment';
import { buildCustomerPreviewStoreUrl } from '../../lib/storefrontPreview';
import { ownerNavItems, ownerNavGroups, getOwnerPageTitle, OwnerNavItem } from '../../config/ownerNavigation';
import { isOwnerBranchEnabledDefault } from '../../lib/owner-branches/ownerBranchFeatureFlags';
import { StoreSetupGuide } from './StoreSetupGuide';
import { OwnerHomeScreenBanner } from './OwnerHomeScreenBanner';
import { needsStoreSetup } from '../../lib/storeSetupProgress';
import { useOwnerMenuCount } from '../../hooks/useOwnerMenuCount';
import { syncOwnerTenantsViaApi } from '../../lib/ownerProvisioning';
import { cacheOwnerTenantIds } from '../../lib/ownerRedirect';
import { fetchOwnerMenuItemsCached } from '../../lib/ownerMenuCache';
import { fetchOwnerOrdersListCached } from '../../lib/ownerOrdersCache';
import { FOUNDER_TENANT_ID, hasFounderTenantEntitlements, isFounderOwnerEmail } from '../../config/founder';
import {
  resolvePreferredOwnerTenantId,
  writeOwnerActiveTenantId,
} from '../../lib/ownerActiveTenant';

const OwnerLayoutShell: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const { theme, setTheme } = useTheme();
  const [accent] = useFernlyAccent('#1d7347');
  const { currentUser, userProfile, logout } = useAuth();
  const { tenantInfo, tenantSlug, tenantId: contextTenantId, refreshTenant } = useTenant();
  const entitlements = useEntitlements();
  const { pendingCount, soundEnabled, showSoundPrompt, setSoundEnabled, enableSoundAlerts } = useOrderAlerts();
  const navigate = useNavigate();
  const location = useLocation();
  const [copied, setCopied] = useState(false);
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);
  const [sendingEmail, setSendingEmail] = useState(false);

  const handleResendEmail = async () => {
    if (!currentUser || sendingEmail) return;
    setSendingEmail(true);
    try {
      await sendEmailVerification(currentUser);
      toast.success('Verification email sent! Check your inbox.');
    } catch (err: any) {
      toast.error(err.message || 'Failed to send verification email.');
    } finally {
      setSendingEmail(false);
    }
  };

  const navItems = ownerNavItems
    .filter((item) => !item.ownerBranchFlag || isOwnerBranchEnabledDefault())
    .map((item) => {
      const founderBypass = hasFounderTenantEntitlements(
        currentUser?.email,
        tenantInfo?.id || contextTenantId,
        tenantInfo?.slug || tenantSlug,
      );
      return {
        ...item,
        disabled: founderBypass
          ? false
          : item.featureGate
            ? !entitlements.features[item.featureGate]
            : false,
      };
    });

  const ownerMenuCount = useOwnerMenuCount();

  const showSetupNav =
    tenantInfo &&
    needsStoreSetup(tenantInfo, ownerMenuCount) &&
    location.pathname !== '/owner/setup';

  const navItemsWithSetup: typeof navItems = showSetupNav
    ? [
        {
          id: 'setup',
          label: 'Store setup',
          shortLabel: 'Setup',
          path: '/owner/setup',
          icon: ClipboardList,
          group: 'store' as const,
          mobileBar: false,
          disabled: false,
        },
        ...navItems,
      ]
    : navItems;

  const mobileBarItems = navItemsWithSetup.filter((item) => item.mobileBar);

  const ownedIds = (userProfile?.ownedTenantIds ?? []).filter(
    (id) => id && (id !== FOUNDER_TENANT_ID || isFounderOwnerEmail(currentUser?.email)),
  );
  const tenantId = resolvePreferredOwnerTenantId(ownedIds, currentUser?.email) || contextTenantId;
  const storeSlug = tenantInfo?.slug || tenantSlug || tenantId;
  const storeUrl = storeSlug ? EnvironmentConfig.getStorefrontUrl(storeSlug) : '';
  const customerPreviewUrl = storeUrl ? buildCustomerPreviewStoreUrl(storeUrl) : '';
  const currentPage = getOwnerPageTitle(location.pathname);

  useEffect(() => {
    setMobileMenuOpen(false);
  }, [location.pathname]);

  useEffect(() => {
    if (!currentUser) return;
    try {
      const previewRaw = sessionStorage.getItem('tenant_preview');
      if (previewRaw) {
        const preview = JSON.parse(previewRaw) as { id?: string };
        const previewId = preview?.id || '';
        const ownsPreview = ownedIds.includes(previewId);
        if (
          (previewId === FOUNDER_TENANT_ID && !isFounderOwnerEmail(currentUser.email)) ||
          (previewId && !ownsPreview)
        ) {
          sessionStorage.removeItem('tenant_preview');
        }
      }
    } catch {
      sessionStorage.removeItem('tenant_preview');
    }
    void syncOwnerTenantsViaApi()
      .then((ids) => {
        if (ids.length > 0) cacheOwnerTenantIds(ids);
      })
      .catch((error) => {
        console.warn('Owner tenant sync on layout mount failed:', error);
      });
  }, [currentUser?.uid]);

  // Prefetch orders + menu into session cache so tab switches feel instant.
  useEffect(() => {
    if (!tenantId) return;
    const idle =
      typeof window !== 'undefined' && 'requestIdleCallback' in window
        ? window.requestIdleCallback
        : (cb: () => void) => window.setTimeout(cb, 400);
    const cancel =
      typeof window !== 'undefined' && 'cancelIdleCallback' in window
        ? window.cancelIdleCallback
        : window.clearTimeout;

    const handle = idle(() => {
      void fetchOwnerMenuItemsCached(tenantId).catch(() => undefined);
      void fetchOwnerOrdersListCached(tenantId, 50).catch(() => undefined);
    });

    return () => {
      cancel(handle as number);
    };
  }, [tenantId]);

  const copyStoreLink = () => {
    if (!storeUrl) return;
    navigator.clipboard.writeText(storeUrl);
    setCopied(true);
    setTimeout(() => setCopied(false), 2000);
  };

  const handleKitchenSwitch = (nextTenantId: string) => {
    if (!nextTenantId || nextTenantId === tenantId) return;
    writeOwnerActiveTenantId(nextTenantId);
    void refreshTenant().then(() => {
      window.location.reload();
    });
  };

  const navGroups: FernlyNavGroup[] = (Object.keys(ownerNavGroups) as Array<keyof typeof ownerNavGroups>).map((groupKey) => ({
    id: groupKey,
    label: ownerNavGroups[groupKey],
    items: navItemsWithSetup
      .filter((item) => item.group === groupKey)
      .map((item) => ({
        id: item.path,
        label: item.label,
        shortLabel: item.shortLabel,
        icon: item.icon,
        badge: item.path === '/owner/orders' && pendingCount > 0 ? pendingCount : undefined,
        disabled: item.disabled,
        mobilePrimary: item.mobileBar,
      })),
  }));

  if (userProfile?.role === 'superadmin') {
    navGroups.push({
      id: 'platform',
      label: 'Platform',
      items: [{ id: '/super-admin', label: 'Command Center', icon: Shield }],
    });
  }

  return (
    <FernlyAppShell
      workspaceName="BhojanOS"
      workspaceBadge={tenantInfo?.name || 'Owner Portal'}
      navGroups={navGroups}
      activeNavId={location.pathname}
      onNavigate={(path) => navigate(path)}
      theme={theme}
      onThemeChange={setTheme}
      accent={accent}
      extraNotificationNode={<NotificationBell tenantId={tenantId} />}
      sidebarSummary={
        tenantId
          ? {
              title: tenantInfo?.name || storeSlug || 'Your Storefront',
              subtitle: pendingCount > 0 ? `${pendingCount} pending orders` : 'Storefront ready for orders',
              progressPct: showSetupNav ? 60 : 100,
              actionLabel: copied ? 'Link Copied!' : 'Copy Store Link',
              onAction: copyStoreLink,
            }
          : undefined
      }
      user={{
        name: userProfile?.name || 'Owner',
        subtitle: userProfile?.email || currentUser?.email || 'Admin',
        onProfileClick: () => navigate('/owner/settings'),
        onLogout: logout,
      }}
      toolbarActions={
        <div className="flex items-center gap-1.5 sm:gap-2">
          {ownedIds.length > 1 ? (
            <select
              aria-label="Active kitchen"
              value={tenantId || ''}
              onChange={(e) => handleKitchenSwitch(e.target.value)}
              className="hidden h-10 max-w-[150px] rounded-full border border-[var(--border)] bg-[var(--card)] px-3 text-xs font-semibold text-[var(--foreground)] sm:block"
            >
              {ownedIds.map((id) => (
                <option key={id} value={id}>
                  {id === FOUNDER_TENANT_ID ? 'mana-inti (founder)' : id}
                </option>
              ))}
            </select>
          ) : null}

          {tenantId ? (
            <a
              href={storeUrl || customerPreviewUrl}
              target="_blank"
              rel="noopener noreferrer"
              className="fy-ghost fy-focus hidden h-10 items-center gap-1.5 rounded-full px-3.5 text-xs font-semibold sm:inline-flex"
            >
              <ExternalLink size={14} />
              Visit Store
            </a>
          ) : null}

          <button
            type="button"
            onClick={() => {
              if (!soundEnabled) {
                void enableSoundAlerts();
                return;
              }
              setSoundEnabled(false);
            }}
            className="fy-focus grid h-10 w-10 place-items-center rounded-full bg-[var(--card)] text-[var(--foreground)] sm:h-11 sm:w-11"
            aria-label={soundEnabled ? 'Mute order sounds' : 'Enable order sounds'}
            title={soundEnabled ? 'Order sounds on' : 'Order sounds off'}
          >
            {soundEnabled ? <Volume2 size={18} /> : <VolumeX size={18} className="text-[var(--fy-rose)]" />}
          </button>
        </div>
      }
      banner={
        <div className="space-y-2">
          {showSoundPrompt && (
            <div className="flex flex-col sm:flex-row items-start sm:items-center justify-between gap-3 rounded-2xl border border-amber-500/20 bg-[var(--fy-amber-bg)] px-4 py-3">
              <div className="flex items-start sm:items-center gap-3">
                <Volume2 size={18} className="text-[var(--fy-amber)] mt-0.5 sm:mt-0 shrink-0" />
                <div>
                  <p className="text-sm font-bold text-[var(--fy-amber)]">Enable order sound alerts</p>
                  <p className="text-xs text-[var(--muted-foreground)] mt-0.5">Tap once so your home-screen app can ring when a new order arrives.</p>
                </div>
              </div>
              <button
                type="button"
                onClick={() => void enableSoundAlerts()}
                className="fy-primary fy-focus rounded-full px-4 py-2 text-xs font-bold whitespace-nowrap shrink-0"
              >
                Enable sounds
              </button>
            </div>
          )}

          {tenantInfo && !showSetupNav && <OwnerHomeScreenBanner />}

          {(!currentUser?.emailVerified && tenantInfo?.kyc?.emailVerificationStatus !== 'verified') && (
            <div className="flex flex-col sm:flex-row items-start sm:items-center justify-between gap-3 rounded-2xl border border-rose-500/20 bg-[var(--fy-rose-bg)] px-4 py-3">
              <div className="flex items-start sm:items-center gap-3">
                <AlertCircle size={18} className="text-[var(--fy-rose)] mt-0.5 sm:mt-0 shrink-0" />
                <div>
                  <p className="text-sm font-bold text-[var(--fy-rose)]">Verify your email to unlock Live Publishing.</p>
                  <p className="text-xs text-[var(--muted-foreground)] mt-0.5">You can test your store in Sandbox Mode, but you cannot publish to Live or activate premium plans until your email is verified.</p>
                </div>
              </div>
              <button
                onClick={handleResendEmail}
                disabled={sendingEmail}
                className="fy-primary fy-focus rounded-full px-4 py-2 text-xs font-bold whitespace-nowrap shrink-0 disabled:opacity-50"
              >
                {sendingEmail ? 'Sending...' : 'Resend Email'}
              </button>
            </div>
          )}
        </div>
      }
    >
      <div className="w-full max-w-none min-w-0 space-y-4 pb-20">
        {showSetupNav && location.pathname !== '/owner/dashboard' && (
          <StoreSetupGuide tenantInfo={tenantInfo} menuCount={ownerMenuCount} variant="compact" />
        )}
        {children}
      </div>
    </FernlyAppShell>
  );
};

const OwnerLayout: React.FC<{ children: React.ReactNode }> = ({ children }) => (
  <DashboardRealtimeProvider>
    <OrderAlertProvider>
      <OwnerLayoutShell>{children}</OwnerLayoutShell>
    </OrderAlertProvider>
  </DashboardRealtimeProvider>
);

export default OwnerLayout;

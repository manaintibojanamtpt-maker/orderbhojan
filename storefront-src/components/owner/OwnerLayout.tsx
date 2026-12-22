import React, { useEffect, useState } from 'react';
import { useNavigate, useLocation } from 'react-router-dom';
import { Store, ShoppingBag, LogOut, Copy, ExternalLink, CheckCircle2, ChevronRight, X, Menu as MenuIcon, AlertCircle, Volume2, VolumeX, ClipboardList, Shield } from 'lucide-react';
import { useAuth } from '../../context/AuthContext';
import { useTheme } from '../../context/ThemeContext';
import { m, AnimatePresence, MotionConfig } from 'framer-motion';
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
  const { theme } = useTheme();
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

  const goTo = (path: string) => {
    navigate(path);
    setMobileMenuOpen(false);
  };

  const mobileShortLabels = Object.fromEntries(
    navItems.map((item) => [item.label, item.shortLabel])
  ) as Record<string, string>;

  return (
    <MotionConfig reducedMotion="user">
      <div className={`fy-root ${theme === 'dark' ? 'fy-dark' : ''} flex h-[100dvh] bg-[#0a0a0a] text-white overflow-hidden font-sans`}>
      
      {/* SaaS Sidebar */}
      <aside className="hidden lg:flex w-72 flex-shrink-0 border-r border-white/10 bg-[#0f0f11] flex-col relative z-20">
        
        {/* Top Branding */}
        <div className="h-20 flex items-center px-6 border-b border-white/5 bg-gradient-to-b from-white/5 to-transparent">
          <div className="w-8 h-8 rounded-lg bg-gradient-to-tr from-red-600 to-orange-500 flex items-center justify-center shadow-lg shadow-red-500/20 mr-3">
            <Store size={18} className="text-white" />
          </div>
          <div>
            <h1 className="font-black text-lg tracking-tight leading-none">BhojanOS</h1>
            <p className="text-[10px] uppercase tracking-widest text-white/40 font-bold mt-1">Owner portal</p>
          </div>
        </div>

        {/* User Profile Snippet */}
        <div className="p-6">
          <div className="bg-white/5 border border-white/10 rounded-2xl p-4 flex items-center space-x-4 shadow-inner">
            <div className="w-10 h-10 rounded-full bg-red-500/20 flex items-center justify-center text-red-500 font-bold border border-red-500/30">
              {userProfile?.name?.charAt(0) || 'O'}
            </div>
            <div className="flex-1 min-w-0">
              <p className="text-sm font-bold truncate text-white">{userProfile?.name || 'Owner'}</p>
              <p className="text-xs text-white/50 truncate">{userProfile?.email || 'Admin'}</p>
              {ownedIds.length > 1 ? (
                <label className="mt-2 block">
                  <span className="sr-only">Active kitchen</span>
                  <select
                    value={tenantId || ''}
                    onChange={(e) => handleKitchenSwitch(e.target.value)}
                    className="mt-1 w-full rounded-lg border border-white/10 bg-[#0a0a0a] px-2 py-1.5 text-[11px] font-semibold text-white/80"
                  >
                    {ownedIds.map((id) => (
                      <option key={id} value={id}>
                        {id === FOUNDER_TENANT_ID ? 'mana-inti (founder)' : id}
                      </option>
                    ))}
                  </select>
                </label>
              ) : tenantInfo?.name ? (
                <p className="text-[11px] text-orange-300/80 truncate mt-1">{tenantInfo.name}</p>
              ) : null}
            </div>
          </div>
        </div>

        {/* Navigation */}
        <nav className="flex-1 px-4 space-y-4 mt-2 overflow-y-auto no-scrollbar">
          {(Object.keys(ownerNavGroups) as Array<keyof typeof ownerNavGroups>).map((groupKey) => (
            <div key={groupKey}>
              <div className="px-3 mb-2">
                <span className="text-[10px] font-black uppercase tracking-widest text-white/30">{ownerNavGroups[groupKey]}</span>
              </div>
              <div className="space-y-1">
                {navItemsWithSetup.filter((item) => item.group === groupKey).map((item) => {
                  const Icon = item.icon;
                  const isActive = location.pathname === item.path;
                  return (
                    <button
                      key={item.id}
                      onClick={() => !item.disabled && navigate(item.path)}
                      disabled={item.disabled}
                      className={`w-full flex items-center min-w-0 px-4 py-3 rounded-xl transition-all group relative ${
                        isActive
                          ? 'bg-gradient-to-r from-red-600/10 to-transparent text-red-500'
                          : 'text-white/60 hover:text-white hover:bg-white/5'
                      } ${item.disabled ? 'opacity-40 cursor-not-allowed' : ''}`}
                    >
                      {isActive && (
                        <m.div
                          layoutId="ownerSidebarActive"
                          className="absolute left-0 w-1 h-6 bg-red-500 rounded-r-full"
                          initial={{ opacity: 0 }}
                          animate={{ opacity: 1 }}
                        />
                      )}
                      <Icon size={18} className={`mr-3 shrink-0 ${isActive ? 'text-red-500' : 'text-white/40 group-hover:text-white/80'}`} />
                      <span className="font-semibold text-sm tracking-wide truncate flex-1 text-left">{item.label}</span>
                      {item.disabled && (
                        <span className="ml-auto text-[9px] uppercase tracking-wider bg-white/10 px-2 py-0.5 rounded-full">Upgrade</span>
                      )}
                    </button>
                  );
                })}
              </div>
            </div>
          ))}
          {userProfile?.role === 'superadmin' && (
            <div>
              <div className="px-3 mb-2">
                <span className="text-[10px] font-black uppercase tracking-widest text-white/30">Platform</span>
              </div>
              <button
                type="button"
                onClick={() => navigate('/super-admin')}
                className="w-full flex items-center min-w-0 px-4 py-3 rounded-xl transition-all text-white/60 hover:text-white hover:bg-white/5"
              >
                <Shield size={18} className="mr-3 shrink-0 text-white/40" />
                <span className="font-semibold text-sm tracking-wide truncate flex-1 text-left">Command Center</span>
              </button>
            </div>
          )}
        </nav>

        {/* Bottom Actions */}
        <div className="p-4 border-t border-white/5 space-y-3">
          {tenantId && (
            <div className="bg-[#151515] border border-white/10 rounded-xl p-3">
              <p className="text-[10px] uppercase tracking-widest text-white/40 font-bold mb-2">OrderBhojan link</p>
              <p className="text-[10px] text-white/40 mb-2 truncate font-mono">{storeSlug}</p>
              <div className="flex items-center space-x-2">
                <button 
                  onClick={copyStoreLink}
                  className="flex-1 flex items-center justify-center bg-[#222] hover:bg-[#2a2a2a] py-2 px-3 rounded-lg text-xs font-semibold transition-colors"
                >
                  {copied ? <CheckCircle2 size={14} className="text-emerald-500 mr-2" /> : <Copy size={14} className="text-white/60 mr-2" />}
                  {copied ? 'Copied!' : 'Copy'}
                </button>
                <a 
                  href={storeUrl || customerPreviewUrl}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="flex items-center justify-center bg-red-600/10 hover:bg-red-600/20 text-red-500 py-2 px-3 rounded-lg text-xs font-bold transition-colors"
                >
                  <ExternalLink size={14} className="mr-1.5" />
                  Visit
                </a>
              </div>
            </div>
          )}

          <button 
            onClick={logout}
            className="w-full flex items-center px-4 py-3 text-white/60 hover:text-red-400 hover:bg-red-500/10 rounded-xl transition-colors font-semibold text-sm"
          >
            <LogOut size={18} className="mr-4" />
            Sign Out
          </button>
        </div>
      </aside>

      <AnimatePresence>
        {mobileMenuOpen && (
          <>
            <m.button
              type="button"
              aria-label="Close owner menu"
              className="fixed inset-0 z-40 bg-black/70 backdrop-blur-sm lg:hidden"
              initial={{ opacity: 0 }}
              animate={{ opacity: 1 }}
              exit={{ opacity: 0 }}
              onClick={() => setMobileMenuOpen(false)}
            />
            <m.aside
              className="fixed inset-y-0 left-0 z-50 flex w-[86vw] max-w-sm flex-col border-r border-white/10 bg-[#0f0f11] shadow-2xl lg:hidden"
              style={{ paddingTop: 'env(safe-area-inset-top)' }}
              initial={{ x: '-100%' }}
              animate={{ x: 0 }}
              exit={{ x: '-100%' }}
              transition={{ type: 'spring', stiffness: 360, damping: 34 }}
            >
              <div className="flex min-h-[4rem] items-center justify-between border-b border-white/5 px-4 py-3">
                <div className="flex items-center gap-3">
                  <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-gradient-to-tr from-red-600 to-orange-500 shadow-lg shadow-red-500/20">
                    <Store size={18} className="text-white" />
                  </div>
                  <div>
                    <h1 className="font-black leading-none tracking-tight">BhojanOS</h1>
                    <p className="mt-1 text-[10px] font-bold uppercase tracking-widest text-white/40">Tenant Portal</p>
                  </div>
                </div>
                <button
                  type="button"
                  onClick={() => setMobileMenuOpen(false)}
                  className="flex h-10 w-10 items-center justify-center rounded-full border border-white/10 bg-white/5 text-white/70"
                >
                  <X size={18} />
                </button>
              </div>

              <div className="p-4">
                <div className="flex items-center gap-3 rounded-2xl border border-white/10 bg-white/5 p-4">
                  <div className="flex h-10 w-10 items-center justify-center rounded-full border border-red-500/30 bg-red-500/20 font-bold text-red-500">
                    {userProfile?.name?.charAt(0) || 'O'}
                  </div>
                  <div className="min-w-0 flex-1">
                    <p className="truncate text-sm font-bold text-white">{userProfile?.name || 'Owner'}</p>
                    <p className="truncate text-xs text-white/50">{userProfile?.email || 'Admin'}</p>
                  </div>
                </div>
              </div>

              <nav className="flex-1 space-y-1 overflow-y-auto px-4">
                {navItems.map((item) => {
                  const Icon = item.icon;
                  const isActive = location.pathname === item.path;

                  return (
                    <button
                      key={item.id}
                      type="button"
                      onClick={() => !item.disabled && goTo(item.path)}
                      disabled={item.disabled}
                      className={`flex w-full min-w-0 items-center rounded-2xl px-4 py-3 text-left transition-all ${
                        isActive
                          ? 'bg-red-600/15 text-red-400'
                          : 'text-white/65 hover:bg-white/5 hover:text-white'
                      } ${item.disabled ? 'cursor-not-allowed opacity-40' : ''}`}
                    >
                      <Icon size={18} className="mr-3 shrink-0" />
                      <span className="truncate text-sm font-bold">{item.label}</span>
                    </button>
                  );
                })}
              </nav>

              <div className="space-y-3 border-t border-white/5 p-4 pb-[calc(1rem+env(safe-area-inset-bottom))]">
                {tenantId && (
                  <div className="rounded-2xl border border-white/10 bg-[#151515] p-3">
                    <p className="mb-2 text-[10px] font-bold uppercase tracking-widest text-white/40">Store Link</p>
                    <div className="flex items-center gap-2">
                      <button
                        type="button"
                        onClick={copyStoreLink}
                        className="flex flex-1 items-center justify-center rounded-xl bg-[#222] px-3 py-3 text-xs font-semibold"
                      >
                        {copied ? <CheckCircle2 size={14} className="mr-2 text-emerald-500" /> : <Copy size={14} className="mr-2 text-white/60" />}
                        {copied ? 'Copied!' : 'Copy'}
                      </button>
                      <a
                        href={customerPreviewUrl}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="flex items-center justify-center rounded-xl bg-red-600/10 px-3 py-3 text-xs font-bold text-red-500"
                      >
                        <ExternalLink size={14} className="mr-1.5" />
                        Visit
                      </a>
                    </div>
                  </div>
                )}

                <button
                  type="button"
                  onClick={logout}
                  className="flex w-full items-center rounded-2xl bg-red-500/10 px-4 py-3 text-sm font-bold text-red-400"
                >
                  <LogOut size={18} className="mr-4" />
                  Sign Out
                </button>
              </div>
            </m.aside>
          </>
        )}
      </AnimatePresence>

      {/* Main Content Area */}
      <main className="flex-1 flex flex-col min-w-0 bg-[#050505] relative z-10 h-[100dvh] overflow-hidden">
        
        {/* Topbar */}
        <header 
          style={{ paddingTop: 'calc(env(safe-area-inset-top, 0px) + 0.75rem)' }}
          className="pb-3 px-3 sm:px-4 md:px-8 flex items-center justify-between border-b border-white/5 bg-[#0a0a0a]/90 backdrop-blur-md flex-shrink-0 relative z-20 min-h-[3.5rem]"
        >
          <div className="flex min-w-0 items-center gap-2 text-white/50 text-sm font-bold">
            <button
              type="button"
              onClick={() => setMobileMenuOpen(true)}
              className="mr-1 flex h-10 w-10 items-center justify-center rounded-full border border-white/10 bg-white/5 text-white/80 lg:hidden hover:bg-white/10 transition-colors"
              aria-label="Open owner menu"
            >
              <MenuIcon size={18} />
            </button>
            <span className="hidden lg:inline text-white/40">BhojanOS</span>
            <ChevronRight size={14} className="hidden lg:block text-white/20" />
            <span className="truncate text-white capitalize text-lg tracking-tight drop-shadow-sm">{currentPage}</span>
          </div>
          
          <div className="relative flex items-center space-x-2 sm:space-x-4">
            <button
              type="button"
              onClick={() => {
                if (!soundEnabled) {
                  void enableSoundAlerts();
                  return;
                }
                setSoundEnabled(false);
              }}
              className="flex h-10 w-10 items-center justify-center rounded-full border border-white/10 bg-white/5 text-white/80 hover:bg-white/10 transition-colors"
              aria-label={soundEnabled ? 'Mute order sounds' : 'Enable order sounds'}
              title={soundEnabled ? 'Order sounds on' : 'Order sounds off'}
            >
              {soundEnabled ? <Volume2 size={18} /> : <VolumeX size={18} className="text-red-400" />}
            </button>
            <NotificationBell tenantId={tenantId} />
            <button onClick={logout} className="hidden sm:flex lg:hidden w-10 h-10 rounded-full bg-red-500/10 border border-red-500/20 items-center justify-center text-red-500 hover:text-red-400 transition-colors">
              <LogOut size={18} />
            </button>
          </div>
        </header>

        {showSoundPrompt && (
          <div className="bg-amber-500/10 border-b border-amber-500/20 px-4 py-3 flex flex-col sm:flex-row items-start sm:items-center justify-between gap-3 shrink-0 relative z-10">
            <div className="flex items-start sm:items-center gap-3">
              <Volume2 size={18} className="text-amber-400 mt-0.5 sm:mt-0 shrink-0" />
              <div>
                <p className="text-sm font-bold text-amber-300">Enable order sound alerts</p>
                <p className="text-xs text-amber-300/70 mt-0.5">Tap once so your home-screen app can ring when a new order arrives.</p>
              </div>
            </div>
            <button
              type="button"
              onClick={() => void enableSoundAlerts()}
              className="text-xs font-bold bg-amber-500 hover:bg-amber-600 text-black px-4 py-2 rounded-lg transition-colors whitespace-nowrap shrink-0"
            >
              Enable sounds
            </button>
          </div>
        )}

        {tenantInfo && !showSetupNav && <OwnerHomeScreenBanner />}

        {/* Email Verification Banner */}
        {(!currentUser?.emailVerified && tenantInfo?.kyc?.emailVerificationStatus !== 'verified') && (
          <div className="bg-rose-500/10 border-b border-rose-500/20 px-4 py-3 flex flex-col sm:flex-row items-start sm:items-center justify-between gap-3 shrink-0 relative z-10">
            <div className="flex items-start sm:items-center gap-3">
              <AlertCircle size={18} className="text-rose-500 mt-0.5 sm:mt-0 shrink-0" />
              <div>
                <p className="text-sm font-bold text-rose-400">Verify your email to unlock Live Publishing.</p>
                <p className="text-xs text-rose-400/70 mt-0.5">You can test your store in Sandbox Mode, but you cannot publish to Live or activate premium plans until your email is verified.</p>
              </div>
            </div>
            <button 
              onClick={handleResendEmail}
              disabled={sendingEmail}
              className="text-xs font-bold bg-rose-500 hover:bg-rose-600 text-white px-4 py-2 rounded-lg transition-colors whitespace-nowrap shrink-0 disabled:opacity-50"
            >
              {sendingEmail ? 'Sending...' : 'Resend Email'}
            </button>
          </div>
        )}

        {/* Scrollable Content Container */}
        <div className="flex-1 overflow-y-auto overscroll-contain no-scrollbar p-3 sm:p-4 md:p-6 lg:p-8">
          <div className="max-w-6xl mx-auto w-full pb-[calc(5.5rem+env(safe-area-inset-bottom))] lg:pb-8 space-y-4">
            {showSetupNav && location.pathname !== '/owner/dashboard' && (
              <StoreSetupGuide tenantInfo={tenantInfo} menuCount={ownerMenuCount} variant="compact" />
            )}
            {children}
          </div>
        </div>

        <div
          style={{ paddingBottom: 'max(env(safe-area-inset-bottom), 0.75rem)' }}
          className="shrink-0 border-t border-white/5 bg-[#0a0a0a]/95 px-3 pt-2 backdrop-blur-md lg:hidden"
        >
          <nav className="mx-auto max-w-lg rounded-[1.75rem] border border-white/10 bg-[#141416]/90 px-1 py-1 shadow-[0_8px_24px_-8px_rgba(0,0,0,0.6)]">
            <div className="grid grid-cols-5 gap-0.5">
              {mobileBarItems.map((item) => {
                const Icon = item.icon;
                const isActive = location.pathname === item.path;
                const showOrderBadge = item.path === '/owner/orders' && pendingCount > 0;

                return (
                  <button
                    key={item.id}
                    type="button"
                    onClick={() => !item.disabled && goTo(item.path)}
                    disabled={item.disabled}
                    className={`relative flex min-w-0 flex-col items-center justify-center rounded-[1.25rem] px-1 py-2 text-[10px] font-bold transition-colors ${
                      isActive ? 'bg-red-500/10 text-red-500' : 'text-white/45 active:text-white/70'
                    } ${item.disabled ? 'opacity-40' : ''}`}
                  >
                    <Icon size={isActive ? 20 : 18} className="mb-0.5 shrink-0" />
                    {showOrderBadge && (
                      <span className="absolute right-2 top-1 min-w-[16px] h-4 px-1 rounded-full bg-red-500 text-[9px] font-bold leading-4 text-center">
                        {pendingCount > 9 ? '9+' : pendingCount}
                      </span>
                    )}
                    <span className="w-full truncate text-center leading-tight">
                      {mobileShortLabels[item.label] || item.shortLabel}
                    </span>
                  </button>
                );
              })}

              <button
                type="button"
                onClick={() => setMobileMenuOpen(true)}
                className="flex min-w-0 flex-col items-center justify-center rounded-[1.25rem] px-1 py-2 text-[10px] font-bold text-white/45 active:text-white/70"
                aria-label="Open full menu"
              >
                <MenuIcon size={18} className="mb-0.5 shrink-0" />
                <span className="w-full truncate text-center leading-tight">More</span>
              </button>
            </div>
          </nav>
        </div>

      </main>

      </div>
    </MotionConfig>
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

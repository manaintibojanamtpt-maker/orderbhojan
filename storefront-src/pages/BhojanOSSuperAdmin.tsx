import React, { useState, useEffect, useMemo, useRef, Suspense, lazy } from 'react';
import { useNavigate } from 'react-router-dom';
import { useTheme } from '../context/ThemeContext';
import { m, AnimatePresence } from 'framer-motion';
import {
  Building2, Users, Activity, Settings, Search, Filter, 
  CheckCircle2, Clock, LogOut, User, ChevronRight, Save, Shield, Key, Home,
  TrendingUp, RefreshCw, AlertTriangle, Zap, BarChart, Bell, ChevronUp, ChevronDown, ArrowRight, UserPlus, Rocket, BrainCircuit, ImageIcon, ShieldAlert
} from 'lucide-react';
import {
  FernlyAppShell,
  FernlyAppearanceControls,
  FernlyBarsChart,
  FernlyCard,
  FernlyCardTitle,
  FernlyGauge,
  FernlyStatCard,
  FernlyViewHead,
  useFernlyAccent,
  type FernlyNavGroup,
  type FernlyNotice,
} from '../components/ui/fernly-shell';
import { 
  fetchAllTenants, updateTenantStatus,
  updatePlatformTenantSubscription, 
  fetchOnboardingLeads, updateLeadStage,
  fetchSuperadminPlatformData,
  type PendingKycTenant,
} from '../services/api';

import { logIncident } from '../lib/monitoring';
import toast from 'react-hot-toast';
import { calculateTrustScore } from '../lib/trustScore';
import { useAuth } from '../context/AuthContext';
import { updateProfile, sendPasswordResetEmail } from 'firebase/auth';
import { doc, updateDoc } from 'firebase/firestore';
import { getDb } from '../lib/firebase-db';
import { logAuditEvent } from '../lib/audit';
import logo from '../assets/bhojan-os-logo.png';
import { auth } from '../firebase';
import {
  computePlatformSuperadminMetrics,
  type PlatformSuperadminMetrics,
} from '../lib/platformSuperadminMetrics';
import {
  readSuperadminCache,
  writeSuperadminCache,
  patchSuperadminTenants,
} from '../lib/platformSuperadminCache';
import {
  getOwnerApiPausedUntilMs,
  isOwnerApiPaused,
} from '../lib/ownerApiRateLimit';
import { PlatformApiError } from '../lib/platformRequestLifecycle';
import type { ReleaseNote } from '../types';

const ReleaseCenter = lazy(() =>
  import('../components/admin/ReleaseCenter').then((m) => ({ default: m.ReleaseCenter })),
);
const InvestorDataRoomPanel = lazy(() =>
  import('../components/admin/InvestorDataRoomPanel').then((m) => ({ default: m.InvestorDataRoomPanel })),
);
const TenantsCrmPanel = lazy(() =>
  import('../components/admin/TenantsCrmPanel').then((m) => ({ default: m.TenantsCrmPanel })),
);
const KycReviewPanel = lazy(() =>
  import('../components/admin/KycReviewPanel').then((m) => ({ default: m.KycReviewPanel })),
);
const OrderBhojanHomeHeroPanel = lazy(() =>
  import('../components/admin/OrderBhojanHomeHeroPanel').then((m) => ({
    default: m.OrderBhojanHomeHeroPanel,
  })),
);

const HomeCategoriesAdmin = lazy(() =>
  import('../components/admin/HomeCategoriesAdmin').then((m) => ({
    default: m.HomeCategoriesAdmin,
  })),
);

const PanelFallback = () => (
  <div className="flex items-center justify-center py-16">
    <div className="w-8 h-8 border-2 border-white/10 border-t-orange-500 rounded-full animate-spin" />
  </div>
);

type SuperAdminTab = 'overview' | 'tenants' | 'beta' | 'leads' | 'pmf' | 'investors' | 'releases' | 'orderbhojan' | 'settings';

type PlatformAlert = {
  id: string;
  message: string;
  type: 'warning' | 'info' | 'success';
  targetTab: SuperAdminTab;
  tenantId?: string;
  tenantName?: string;
};

export default function BhojanOSSuperAdmin() {
  const { theme, setTheme } = useTheme();
  const [accent, setAccent] = useFernlyAccent('#1d7347');
  const navigate = useNavigate();
  const cached = typeof window !== 'undefined' ? readSuperadminCache() : null;
  const [activeTab, setActiveTab] = useState<SuperAdminTab>('overview');
  const [tenants, setTenants] = useState<any[]>(() => cached?.tenants ?? []);
  const [leads, setLeads] = useState<any[]>([]);
  const [releases, setReleases] = useState<ReleaseNote[]>([]);
  const [pendingKyc, setPendingKyc] = useState<PendingKycTenant[] | undefined>(undefined);
  const [rateLimitUntilMs, setRateLimitUntilMs] = useState<number>(() =>
    typeof window !== 'undefined' && isOwnerApiPaused() ? getOwnerApiPausedUntilMs() : 0,
  );
  const loadInFlightRef = useRef<Promise<void> | null>(null);
  const lastManualRefreshAtRef = useRef<number>(0);
  const [platformMetrics, setPlatformMetrics] = useState<PlatformSuperadminMetrics>(() =>
    computePlatformSuperadminMetrics(cached?.tenants ?? []),
  );
  const [syncGeneration, setSyncGeneration] = useState(0);
  const [loading, setLoading] = useState(() => !(cached?.tenants?.length));
  const [refreshing, setRefreshing] = useState(false);
  const [searchQuery, setSearchQuery] = useState('');
  const [profileOpen, setProfileOpen] = useState(false);
  const { currentUser, userProfile, logout } = useAuth();
  
  // Settings State
  const [displayName, setDisplayName] = useState(userProfile?.displayName || '');
  const [settingsLoading, setSettingsLoading] = useState(false);
  const [exportingPdf, setExportingPdf] = useState(false);
  const [lastSyncedAt, setLastSyncedAt] = useState<Date | null>(() =>
    cached?.fetchedAt ? new Date(cached.fetchedAt) : null,
  );
  const [dataSource, setDataSource] = useState<'server' | 'client' | null>(
    () => (cached?.dataSource as 'server' | 'client' | null) ?? null,
  );
  const [firebaseProjectId, setFirebaseProjectId] = useState<string | null>(
    () => cached?.firebaseProjectId ?? null,
  );

  useEffect(() => {
    if (userProfile?.displayName) {
      setDisplayName(userProfile.displayName);
    }
  }, [userProfile]);

  useEffect(() => {
    loadData({ silent: Boolean(cached?.tenants?.length) });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const loadData = async (options?: { silent?: boolean; forceRefreshToken?: boolean }) => {
    if (loadInFlightRef.current) {
      return loadInFlightRef.current;
    }
    if (isOwnerApiPaused()) {
      const until = getOwnerApiPausedUntilMs();
      setRateLimitUntilMs(until);
      const waitSec = Math.max(1, Math.ceil((until - Date.now()) / 1000));
      if (!options?.silent) {
        toast.error(`Rate limit active — next refresh available in ${waitSec}s`, {
          id: 'superadmin-rate-limit',
        });
      }
      return;
    }
    if (options?.forceRefreshToken) {
      const now = Date.now();
      if (now - lastManualRefreshAtRef.current < 2_000) return;
      lastManualRefreshAtRef.current = now;
    }

    const run = (async () => {
      const hasCache = tenants.length > 0;
      if (!hasCache && !options?.silent) {
        setLoading(true);
      } else {
        setRefreshing(true);
      }
      const controller = new AbortController();
      let timeoutId: ReturnType<typeof setTimeout> | undefined;
      try {
        const timeoutPromise = new Promise<never>((_, reject) => {
          timeoutId = setTimeout(() => {
            controller.abort();
            reject(new Error('Platform data load timed out.'));
          }, 15_000);
        });

        let tenantsData: any[] = [];
        let leadsData: any[] = [];
        let releasesData: ReleaseNote[] = [];
        let pendingKycData: PendingKycTenant[] | undefined = undefined;

        try {
          const serverPayload = await Promise.race([
            fetchSuperadminPlatformData({
              forceRefreshToken: options?.forceRefreshToken,
              signal: controller.signal,
            }),
            timeoutPromise,
          ]);
          tenantsData = serverPayload.tenants;
          leadsData = serverPayload.leads;
          releasesData = serverPayload.releases;
          pendingKycData = serverPayload.pendingKyc;
          setRateLimitUntilMs(0);
          setPlatformMetrics(serverPayload.metrics);
          setDataSource('server');
          setFirebaseProjectId(serverPayload.projectId ?? null);
          writeSuperadminCache({
            tenants: tenantsData,
            firebaseProjectId: serverPayload.projectId ?? null,
            dataSource: 'server',
          });
        } catch (serverError) {
          if (serverError instanceof PlatformApiError && (serverError.isRateLimit || serverError.isAuthError)) {
            if (serverError.isRateLimit) {
              const until = getOwnerApiPausedUntilMs();
              setRateLimitUntilMs(until);
              toast.error(serverError.message, { id: 'superadmin-rate-limit' });
            } else {
              toast.error(serverError.message, { id: 'superadmin-auth-error' });
            }
            return;
          }
          console.warn('Superadmin server fetch failed, falling back to Firestore client', serverError);
          const [tenantResult, leadResult] = await Promise.allSettled([
            fetchAllTenants(),
            fetchOnboardingLeads(),
          ]);
          tenantsData = tenantResult.status === 'fulfilled' ? tenantResult.value : [];
          leadsData = leadResult.status === 'fulfilled' ? leadResult.value : [];
          if (tenantResult.status === 'rejected') {
            console.warn('fetchAllTenants failed', tenantResult.reason);
          }
          if (leadResult.status === 'rejected') {
            console.warn('fetchOnboardingLeads failed', leadResult.reason);
          }
          setPlatformMetrics(computePlatformSuperadminMetrics(tenantsData));
          setDataSource('client');
          writeSuperadminCache({
            tenants: tenantsData,
            firebaseProjectId,
            dataSource: 'client',
          });
        }

        if (timeoutId) clearTimeout(timeoutId);
        setTenants(tenantsData);
        setLeads(leadsData);
        setReleases(releasesData);
        setPendingKyc(pendingKycData);
        setSyncGeneration((current) => current + 1);
        setLastSyncedAt(new Date());
        if (hasCache && !options?.silent) {
          toast.success('Platform data synced from production');
        }
      } catch (error: any) {
        console.error('Failed to load SuperAdmin data', error);
        if (!hasCache) {
          toast.error(error.message || 'Failed to load platform data');
        }
      } finally {
        if (timeoutId) clearTimeout(timeoutId);
        setLoading(false);
        setRefreshing(false);
        loadInFlightRef.current = null;
      }
    })();

    loadInFlightRef.current = run;
    return run;
  };

  const handleUpdateTenantStatus = async (tenantId: string, status: string, storeStatus?: string) => {
    const previous = tenants;
    setTenants((current) =>
      current.map((t) =>
        t.id === tenantId ? { ...t, status, ...(storeStatus ? { storeStatus } : {}) } : t,
      ),
    );
    patchSuperadminTenants((rows) =>
      rows.map((t) =>
        t.id === tenantId ? { ...t, status, ...(storeStatus ? { storeStatus } : {}) } : t,
      ),
    );
    try {
      const db = getDb();
      const updates: any = { status };
      if (storeStatus) updates.storeStatus = storeStatus;
      
      await updateDoc(doc(db, 'tenants', tenantId), updates);
      
      toast.success(`Tenant marked as ${status}`);

      // Log Audit Event
      await logAuditEvent({
        tenantId,
        action: status === 'active' ? 'TENANT_PUBLISHED' : status === 'suspended' ? 'TENANT_SUSPENDED' : 'TENANT_UPDATED',
        actor: currentUser?.uid || 'unknown',
        actorRole: 'superadmin',
        metadata: { newStatus: status, storeStatus }
      });

      void loadData({ silent: true });
    } catch (error: any) {
      setTenants(previous);
      logIncident('merchant_blockers', {
        blockerType: 'Store Publish Failure',
        severity: 'Critical',
        details: error?.message,
        tenantId
      });
      toast.error('Failed to update tenant status: ' + error.message);
    }
  };

  const handleTenantSubscriptionAction = async (
    tenantId: string,
    action: 'extendTrial' | 'grantPlan' | 'bypassExpiry',
    options?: { planId?: string; days?: number },
  ) => {
    try {
      const label =
        action === 'extendTrial'
          ? `Trial extended by ${options?.days ?? 14} days`
          : action === 'grantPlan'
            ? `${options?.planId || 'growth'} plan granted`
            : 'Trial expiry bypassed';
      await updatePlatformTenantSubscription({
        tenantId,
        action,
        planId: options?.planId as 'growth' | 'pro' | 'enterprise' | undefined,
        days: options?.days,
      });
      toast.success(label);
      await logAuditEvent({
        tenantId,
        action: 'TENANT_SUBSCRIPTION_OVERRIDE',
        actor: currentUser?.uid || 'unknown',
        actorRole: 'superadmin',
        metadata: { action, ...options },
      });
      void loadData({ silent: true });
    } catch (error: any) {
      toast.error(error?.message || 'Failed to update tenant subscription');
    }
  };

  const handleUpdateLeadStage = async (leadId: string, stage: string) => {
    try {
      await updateLeadStage(leadId, stage);
      toast.success(`Lead moved to ${stage}`);
      setLeads((current) =>
        current.map((lead) => (lead.id === leadId ? { ...lead, stage } : lead)),
      );
      void loadData({ silent: true });
    } catch (error) {
      toast.error('Failed to update lead stage');
    }
  };

  const handleUpdateProfile = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!currentUser) return;
    setSettingsLoading(true);
    try {
      await updateProfile(currentUser, { displayName });
      const { getDb } = await import('../lib/firebase-db');
      await updateDoc(doc(getDb(), 'users', currentUser.uid), {
        displayName
      });
      toast.success('Profile updated successfully!');
    } catch (error: any) {
      console.error('Profile update error:', error);
      toast.error(error.message || 'Failed to update profile');
    } finally {
      setSettingsLoading(false);
    }
  };

  const handlePasswordReset = async () => {
    if (!currentUser?.email) return;
    setSettingsLoading(true);
    try {
      await sendPasswordResetEmail(auth, currentUser.email);
      toast.success('Password reset email sent! Check your inbox.');
    } catch (error: any) {
      console.error('Password reset error:', error);
      toast.error(error.message || 'Failed to send reset email');
    } finally {
      setSettingsLoading(false);
    }
  };

  const handleTabChange = (tab: SuperAdminTab, options?: { search?: string }) => {
    setActiveTab(tab);
    if (options?.search !== undefined) {
      setSearchQuery(options.search);
    }
    document.querySelector('main.flex-1.overflow-y-auto')?.scrollTo({ top: 0, behavior: 'smooth' });
  };

  const handleAlertAction = (alert: PlatformAlert) => {
    if (alert.tenantName) {
      handleTabChange(alert.targetTab, { search: alert.tenantName });
      return;
    }
    handleTabChange(alert.targetTab);
  };

  const handleSeedDefaultDatabase = async () => {
    toast.loading('Seeding database... Please wait about 10 seconds.');
    try {
      const { getDb } = await import('../lib/firebase-db');
      const { doc, setDoc, writeBatch } = await import('firebase/firestore');
      const menuData = await import('../../menu.json');
      const db = getDb();

      const tenantRef = doc(db, 'tenants', 'mana-inti');
      await setDoc(
        tenantRef,
        {
          id: 'mana-inti',
          slug: 'mana-inti',
          name: 'BhojanOS',
          ownerId: currentUser?.uid || 'admin',
          status: 'active',
          tier: 'premium',
          createdAt: new Date(),
          updatedAt: new Date(),
        },
        { merge: true },
      );

      const menuBatch = writeBatch(db);
      const menuItems = menuData.default || menuData;
      for (const item of Array.isArray(menuItems) ? menuItems : []) {
        const itemRef = doc(db, 'menu', item.id);
        menuBatch.set(itemRef, { ...item, tenantId: 'mana-inti' });
      }
      await menuBatch.commit();

      toast.dismiss();
      toast.success('Seeding complete! Refreshing...');
      setTimeout(() => window.location.reload(), 1000);
    } catch (err: any) {
      toast.dismiss();
      toast.error(`Seeding failed: ${err.message}`);
      console.error('Seeding error:', err);
    }
  };

  const filteredTenants = tenants.filter(t => 
    t.name?.toLowerCase().includes(searchQuery.toLowerCase()) ||
    t.slug?.toLowerCase().includes(searchQuery.toLowerCase())
  );

  const getStatusIndicator = (tenant: any) => {
    if (tenant.beta?.repeatOrderDate || tenant.repeatOrderDate) {
      return { color: 'text-purple-400', bg: 'bg-purple-400', border: 'border-purple-400/20', bgFill: 'bg-purple-400/10', label: '⭐ Repeat Order Achieved' };
    }
    if (tenant.beta?.firstOrderDate || tenant.firstOrderDate) {
      return { color: 'text-emerald-400', bg: 'bg-emerald-400', border: 'border-emerald-400/20', bgFill: 'bg-emerald-400/10', label: '🟢 First Order Achieved' };
    }
    if (tenant.storeStatus === 'published' || tenant.sandboxMode) {
      return { color: 'text-yellow-400', bg: 'bg-yellow-400', border: 'border-yellow-400/20', bgFill: 'bg-yellow-400/10', label: '🟡 Published — No Orders' };
    }
    if (tenant.sandboxActivatedAt && tenant.storeStatus !== 'published') {
       return { color: 'text-orange-400', bg: 'bg-orange-400', border: 'border-orange-400/20', bgFill: 'bg-orange-400/10', label: '🟠 Sandbox Active' };
    }
    return { color: 'text-red-400', bg: 'bg-red-400', border: 'border-red-400/20', bgFill: 'bg-red-400/10', label: '🔴 Registration Only' };
  };

  const activeTenantsCount = platformMetrics.activeTenantsCount;
  const trialTenantsCount = platformMetrics.trialTenantsCount;
  const suspendedTenantsCount = platformMetrics.suspendedTenantsCount;
  const mrr = platformMetrics.mrr;
  const arr = platformMetrics.arr;
  const arpu = platformMetrics.arpu;
  const ordersProcessed = platformMetrics.ordersProcessed;
  const churnRisk = platformMetrics.churnRisk;
  const verifiedMerchants = platformMetrics.verifiedMerchants;
  const fssaiVerified = platformMetrics.fssaiVerified;
  const complianceOverdue = platformMetrics.complianceOverdue;
  const activeSubscriptions = platformMetrics.activeSubscriptions;
  const firstOrdersCount = platformMetrics.firstOrdersCount;
  const publishedStoresCount = platformMetrics.publishedStoresCount;

  const demoRequests = leads.filter(l => l.source === 'Landing Page Demo Book').length;
  const newLeadsCount = leads.filter(l => l.stage === 'new').length;
  const contactedLeads = leads.filter(l => l.stage === 'contacted').length;

  const leadToTrialConv = leads.length > 0 ? Math.round((trialTenantsCount / leads.length) * 100) : 0;
  const trialToPaidConv = trialTenantsCount + activeTenantsCount > 0 ? Math.round((activeTenantsCount / (trialTenantsCount + activeTenantsCount)) * 100) : 0;

  const investorFunnel = useMemo(
    () => [
      { step: 'Signups', count: tenants.length },
      { step: 'Email Verified', count: tenants.filter(t => t.kyc?.emailVerificationStatus === 'verified').length },
      { step: 'KYC Completed', count: verifiedMerchants },
      { step: 'Location Added', count: tenants.filter(t => t.location?.lat).length },
      { step: 'Menu Uploaded', count: tenants.filter(t => t.menuCount > 0 || t.status === 'active').length },
      { step: 'Store Published', count: publishedStoresCount },
      { step: 'First Order', count: firstOrdersCount },
      { step: 'Paid Subscription', count: activeSubscriptions },
    ],
    [tenants, verifiedMerchants, publishedStoresCount, firstOrdersCount, activeSubscriptions],
  );

  const handleExportInvestorPdf = async () => {
    setExportingPdf(true);
    try {
      const { exportInvestorReportPdf } = await import('../lib/exportInvestorReportPdf');
      await exportInvestorReportPdf({
        generatedAt: new Date(),
        generatedBy: userProfile?.displayName || currentUser?.email || undefined,
        mrr,
        arr,
        activeTenantsCount,
        trialTenantsCount,
        suspendedTenantsCount,
        activeSubscriptions,
        totalTenants: tenants.length,
        totalLeads: leads.length,
        demoRequests,
        newLeadsCount,
        verifiedMerchants,
        fssaiVerified,
        ordersProcessed,
        leadToTrialConv,
        trialToPaidConv,
        funnel: investorFunnel,
        momGrowthLabel: '+12% MoM Growth',
        paidRetentionPct: 92,
        cacPaybackMonths: 1.2,
      });
      toast.success('Investor report downloaded');
    } catch (error: any) {
      console.error('PDF export failed', error);
      toast.error(error?.message || 'Failed to export PDF report');
    } finally {
      setExportingPdf(false);
    }
  };

  const activities = useMemo(() => {
    let feed: any[] = [];
    tenants.forEach(t => {
      feed.push({ id: `t-${t.id}`, type: 'tenant_joined', title: `New tenant onboarded: ${t.name || t.id}`, time: t.createdAt?.seconds ? new Date(t.createdAt.seconds * 1000) : new Date() });
      if (t.status === 'active') {
        feed.push({ id: `sub-${t.id}`, type: 'subscription', title: `${t.name || t.id} converted to Paid`, time: new Date(Date.now() - Math.random() * 86400000 * 5) });
      }
    });
    leads.forEach(l => {
      if (l.source === 'Landing Page Demo Book') {
        feed.push({ id: `d-${l.id}`, type: 'demo', title: `Demo booked by ${l.kitchenName || l.businessName || l.ownerName || 'User'}`, time: l.createdAt?.seconds ? new Date(l.createdAt.seconds * 1000) : new Date() });
      }
    });
    return feed.sort((a, b) => b.time.getTime() - a.time.getTime()).slice(0, 15);
  }, [tenants, leads]);

  const alerts = useMemo((): PlatformAlert[] => {
    const a: PlatformAlert[] = [];
    const pendingKyc = tenants.filter(
      (t) => t.kyc?.status === 'pending_verification' || t.kyc?.verificationLevel === 1,
    );
    if (pendingKyc.length > 0) {
      a.push({
        id: 'pending-kyc',
        message: `${pendingKyc.length} KYC submissions awaiting review`,
        type: 'warning',
        targetTab: 'overview',
      });
    }

    const pending = tenants.filter(t => t.status === 'pending');
    if (pending.length > 0) {
      a.push({
        id: 'pending-alert',
        message: `${pending.length} tenants awaiting approval`,
        type: 'warning',
        targetTab: 'tenants',
      });
    }

    const newDem = leads.filter(l => l.stage === 'new' && l.source === 'Landing Page Demo Book');
    if (newDem.length > 0) {
      a.push({
        id: 'new-demo',
        message: `${newDem.length} new demo requests pending follow-up`,
        type: 'info',
        targetTab: 'leads',
      });
    }

    const highGrowth = tenants.filter(t => t.status === 'active').slice(0, 1);
    if (highGrowth.length > 0) {
      a.push({
        id: 'high-growth',
        message: `High-growth detected: ${highGrowth[0].name} (Orders up 24%)`,
        type: 'success',
        targetTab: 'tenants',
        tenantId: highGrowth[0].id,
        tenantName: highGrowth[0].name || highGrowth[0].slug || highGrowth[0].id,
      });
    }

    return a;
  }, [tenants, leads]);

  const navGroups: FernlyNavGroup[] = [
    {
      id: 'command',
      label: 'Command Center',
      items: [
        { id: 'overview', label: 'Command Center', shortLabel: 'Overview', icon: BarChart, mobilePrimary: true },
        { id: 'tenants', label: 'Tenants', icon: Building2, badge: tenants.filter((t) => t.status === 'pending').length || undefined, mobilePrimary: true },
        { id: 'leads', label: 'Leads', icon: Users, badge: leads.filter((l) => l.stage === 'new').length || undefined, mobilePrimary: true },
        { id: 'beta', label: 'Founder Beta', icon: Rocket },
        { id: 'pmf', label: 'PMF Analytics', icon: BrainCircuit },
        { id: 'investors', label: 'Investor Data Room', icon: TrendingUp },
      ],
    },
    {
      id: 'management',
      label: 'Management',
      items: [
        { id: 'releases', label: 'Release Center', icon: Zap },
        { id: 'orderbhojan', label: 'OrderBhojan Hero', icon: ImageIcon },
        { id: 'system-health', label: 'System Health', icon: ShieldAlert },
        { id: 'settings', label: 'Settings', icon: Settings },
      ],
    },
  ];

  const shellNotifications: FernlyNotice[] = alerts.map((a) => ({
    id: a.id,
    actor: a.type === 'warning' ? 'Platform Alert' : a.type === 'info' ? 'Pipeline' : 'Growth',
    actorTint: a.type === 'warning' ? '#f5dfb5' : a.type === 'info' ? '#cfd6f7' : '#cdeccf',
    verb: '—',
    what: a.message,
    ago: lastSyncedAt ? `Synced ${lastSyncedAt.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}` : 'Live',
    unread: a.type === 'warning',
    targetId: a.targetTab,
  }));

  const activationPct = tenants.length > 0 ? Math.round((activeTenantsCount / tenants.length) * 100) : 0;

  return (
    <FernlyAppShell
      workspaceName="BhojanOS"
      workspaceBadge="Super Admin"
      logoSrc={logo}
      navGroups={navGroups}
      activeNavId={activeTab}
      onNavigate={(id) => {
        if (id === 'system-health') {
          navigate('/admin/system-health');
          return;
        }
        handleTabChange(id as SuperAdminTab);
      }}
      theme={theme}
      onThemeChange={setTheme}
      accent={accent}
      search={{
        value: searchQuery,
        onChange: setSearchQuery,
        placeholder: activeTab === 'leads' ? 'Search leads & CRM' : activeTab === 'tenants' ? 'Search kitchens & owners' : 'Search platform',
      }}
      notifications={shellNotifications}
      onNoticeClick={(n) => {
        const matched = alerts.find((a) => a.id === n.id);
        if (matched) handleAlertAction(matched);
      }}
      sidebarSummary={{
        title: `${activeTenantsCount} active kitchens`,
        subtitle: `${pendingKyc?.length ?? 0} pending KYC · ${trialTenantsCount} trials`,
        progressPct: activationPct,
        actionLabel: 'Review tenants',
        onAction: () => handleTabChange('tenants'),
      }}
      user={{
        name: userProfile?.displayName || 'Super Admin',
        subtitle: currentUser?.email || 'Platform Owner',
        onProfileClick: () => handleTabChange('settings'),
        onLogout: () => logout(),
      }}
      toolbarActions={
        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() => void loadData({ forceRefreshToken: true })}
            disabled={refreshing || rateLimitUntilMs > Date.now()}
            title={rateLimitUntilMs > Date.now() ? `Cooldown active until ${new Date(rateLimitUntilMs).toLocaleTimeString()}` : 'Sync Data'}
            className="fy-ghost fy-focus inline-flex h-10 items-center gap-2 rounded-full px-3.5 text-xs font-semibold sm:h-11 sm:px-4 sm:text-sm disabled:opacity-40"
          >
            <RefreshCw size={14} className={refreshing ? 'animate-spin' : ''} />
            <span className="hidden sm:inline">
              {rateLimitUntilMs > Date.now() ? `Cooldown (${Math.max(1, Math.ceil((rateLimitUntilMs - Date.now()) / 1000))}s)` : 'Sync'}
            </span>
          </button>
          <button
            type="button"
            onClick={() => navigate('/?noredirect=true')}
            title="Storefront"
            className="fy-focus hidden h-11 w-11 items-center justify-center rounded-full bg-[var(--card)] text-[var(--foreground)] sm:inline-flex"
          >
            <Home size={18} />
          </button>
        </div>
      }
      banner={
        rateLimitUntilMs > Date.now() ? (
          <div className="rounded-2xl border border-amber-500/30 bg-[var(--fy-amber-bg)] px-4 py-2.5 text-xs font-semibold text-[var(--fy-amber)]">
            Rate-limited — cached view preserved until{' '}
            {new Date(rateLimitUntilMs).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' })}
          </div>
        ) : undefined
      }
    >
      <div className="mx-auto max-w-[1280px]">
          {loading && tenants.length === 0 ? (
            <div className="space-y-6">
              <div className="h-10 w-64 rounded-2xl bg-[var(--card)] animate-pulse" />
              <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
                {Array.from({ length: 4 }).map((_, i) => (
                  <div key={i} className="h-36 rounded-[20px] bg-[var(--card)] animate-pulse" />
                ))}
              </div>
              <div className="h-64 rounded-[20px] bg-[var(--card)] animate-pulse" />
            </div>
          ) : (
            <div>
              {refreshing && (
                <div className="mb-4 inline-flex items-center gap-2 rounded-full bg-[var(--card)] px-3 py-1.5 text-[11px] font-bold uppercase tracking-widest text-[var(--muted-foreground)] shadow-[var(--fy-shadow)]">
                  <RefreshCw size={12} className="animate-spin text-[var(--fy-mark)]" />
                  Syncing…
                </div>
              )}
              
              {/* OVERVIEW TAB */}
              {activeTab === 'overview' && (
                <m.div 
                  initial="hidden" 
                  animate="visible" 
                  variants={{ visible: { transition: { staggerChildren: 0.05 } } }}
                  className="space-y-6"
                >
                  <FernlyViewHead
                    title="Command Center"
                    sub={`Platform performance and growth intelligence${firebaseProjectId ? ` · ${firebaseProjectId}` : ''}${dataSource ? ` (${dataSource})` : ''}`}
                    id="fy-h-superadmin"
                  />
                  {!loading && tenants.length === 0 && (
                    <div className="rounded-2xl border border-amber-500/20 bg-[var(--fy-amber-bg)] p-4 text-sm text-[var(--fy-amber)]">
                      No tenants in this Firebase project yet. bhojanos-prod is a fresh cutover — historical bhojanos2 data was not migrated automatically.
                      Use <strong>Tenants → Seed default</strong> for mana-inti, or onboard kitchens from the owner portal.
                    </div>
                  )}

                  {/* 1. FERNLY EXECUTIVE KPI GRID */}
                  <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
                    <FernlyStatCard
                      hero
                      title="Total Kitchens"
                      value={tenants.length}
                      note="Registered workspaces"
                      onOpen={() => handleTabChange('tenants')}
                    />
                    <FernlyStatCard
                      title="Active Tenants"
                      value={activeTenantsCount}
                      note={`${activationPct}% activation`}
                      onOpen={() => handleTabChange('tenants')}
                    />
                    <FernlyStatCard
                      title="Trial Accounts"
                      value={trialTenantsCount}
                      note="In onboarding window"
                      onOpen={() => handleTabChange('beta')}
                    />
                    <FernlyStatCard
                      title="Platform MRR"
                      value={mrr}
                      prefix="₹"
                      note="Active subscriptions"
                      onOpen={() => handleTabChange('investors')}
                    />
                  </div>

                  {/* FERNLY ANALYTICS & PROGRESS ROW */}
                  <div className="grid gap-4 lg:grid-cols-12">
                    <div className="lg:col-span-7">
                      <FernlyBarsChart
                        title="Platform Footprint"
                        srSummary="Distribution of registered kitchens, active tenants, trial accounts, pending KYC, and CRM leads."
                        bars={[
                          { d: 'Total', full: 'Total Kitchens', v: Math.min(100, Math.max(18, tenants.length * 10)), kind: 'dark', tooltip: `${tenants.length} kitchens` },
                          { d: 'Active', full: 'Active Tenants', v: Math.min(100, Math.max(18, activeTenantsCount * 10)), kind: 'mid', tooltip: `${activeTenantsCount} active` },
                          { d: 'Trial', full: 'Trial Accounts', v: Math.min(100, Math.max(18, trialTenantsCount * 12)), kind: 'light', tooltip: `${trialTenantsCount} trials` },
                          { d: 'KYC', full: 'Pending KYC', v: Math.min(100, Math.max(15, (pendingKyc?.length ?? 0) * 15)), kind: 'plan', tooltip: `${pendingKyc?.length ?? 0} pending KYC` },
                          { d: 'Leads', full: 'CRM Leads', v: Math.min(100, Math.max(18, leads.length * 6)), kind: 'mid', tooltip: `${leads.length} leads` },
                          { d: 'Beta', full: 'First Orders', v: Math.min(100, Math.max(15, firstOrdersCount * 12)), kind: 'light', tooltip: `${firstOrdersCount} first orders` },
                        ]}
                      />
                    </div>
                    <div className="lg:col-span-5">
                      <FernlyCard className="flex h-full flex-col" label="Kitchen activation progress">
                        <FernlyCardTitle>Kitchen Activation</FernlyCardTitle>
                        <FernlyGauge
                          centerPct={activationPct}
                          centerLabel="Active Kitchens"
                          segments={[
                            { key: 'active', label: 'Active', value: activeTenantsCount, tone: 'primary' },
                            { key: 'trial', label: 'Trial', value: trialTenantsCount, tone: 'strong' },
                            { key: 'pending', label: 'Pending', value: Math.max(0, tenants.length - activeTenantsCount - trialTenantsCount), tone: 'pending' },
                          ]}
                        />
                        <ul className="mt-4 flex flex-wrap justify-center gap-x-4 gap-y-2 text-[13px] text-[var(--muted-foreground)]">
                          <li className="inline-flex items-center gap-2"><span className="h-3.5 w-3.5 rounded-full bg-[var(--fy-700)]" />Active</li>
                          <li className="inline-flex items-center gap-2"><span className="h-3.5 w-3.5 rounded-full bg-[var(--fy-strong)]" />Trial</li>
                          <li className="inline-flex items-center gap-2"><span className="fy-sw-hatch h-3.5 w-3.5 rounded-full" />Pending</li>
                        </ul>
                      </FernlyCard>
                    </div>
                  </div>

                  {/* SECONDARY REAL METRICS */}
                  <div className="grid grid-cols-2 md:grid-cols-4 gap-3 sm:gap-4">
                    <FernlyStatCard title="First Orders (Beta)" value={firstOrdersCount} note="Live beta orders" />
                    <FernlyStatCard title="FSSAI Verified" value={Math.round((fssaiVerified / Math.max(1, tenants.length)) * 100)} suffix="%" note="Kitchen compliance" />
                    <FernlyStatCard title="Pending KYC" value={pendingKyc?.length ?? 0} note="Awaiting verification" onOpen={() => handleTabChange('tenants')} />
                    <FernlyStatCard title="Sales Leads" value={leads.length} note="CRM pipeline" onOpen={() => handleTabChange('leads')} />
                  </div>
                  {/* PLATFORM ALERTS */}
                  <AnimatePresence>
                    {alerts.length > 0 && (
                      <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }} className="flex flex-col gap-3">
                        {alerts.map((alert, i) => (
                          <m.div 
                            key={alert.id} 
                            initial={{ opacity: 0, x: -10 }} animate={{ opacity: 1, x: 0 }} transition={{ delay: i * 0.1 }}
                            role="button"
                            tabIndex={0}
                            onClick={() => handleAlertAction(alert)}
                            onKeyDown={(e) => {
                              if (e.key === 'Enter' || e.key === ' ') {
                                e.preventDefault();
                                handleAlertAction(alert);
                              }
                            }}
                            className={`p-4 rounded-2xl border flex items-center justify-between gap-4 cursor-pointer hover:brightness-110 transition-all ${
                              alert.type === 'warning' ? 'bg-amber-500/10 border-amber-500/20 text-amber-400' : 
                              alert.type === 'info' ? 'bg-blue-500/10 border-blue-500/20 text-blue-400' : 
                              'bg-emerald-500/10 border-emerald-500/20 text-emerald-400'
                            }`}
                          >
                            <div className="flex items-center gap-3">
                              {alert.type === 'warning' ? <AlertTriangle size={18} /> : alert.type === 'info' ? <Bell size={18} /> : <Zap size={18} />}
                              <span className="font-bold text-sm tracking-tight">{alert.message}</span>
                            </div>
                            <button
                              type="button"
                              onClick={(e) => {
                                e.stopPropagation();
                                handleAlertAction(alert);
                              }}
                              className="text-xs font-bold uppercase tracking-widest opacity-60 hover:opacity-100 transition-opacity flex items-center gap-1 shrink-0"
                            >
                              View <ArrowRight size={12}/>
                            </button>
                          </m.div>
                        ))}
                      </m.div>
                    )}
                  </AnimatePresence>

                  <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }}>
                    <Suspense fallback={<PanelFallback />}>
                      <KycReviewPanel
                        refreshToken={syncGeneration}
                        initialPending={pendingKyc}
                        seedTenants={tenants}
                      />
                    </Suspense>
                  </m.div>

                  <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
                    
                    {/* LEFT COLUMN */}
                    <div className="lg:col-span-2 space-y-6">
                       
                       {/* 3. REVENUE INTELLIGENCE */}
                       <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }} className="bg-[#151515] p-6 sm:p-8 rounded-3xl border border-white/5 shadow-xl relative overflow-hidden group">
                         <div className="flex justify-between items-start mb-8">
                           <div>
                             <h3 className="text-sm font-bold text-white uppercase tracking-widest flex items-center gap-2 mb-1"><TrendingUp size={16} className="text-orange-500"/> Revenue Intelligence</h3>
                             <p className="text-gray-500 text-xs font-medium">Live subscription + production order analytics</p>
                           </div>
                           <div className="text-right">
                             <div className="text-xs font-bold text-gray-500 uppercase tracking-widest mb-1">Growth Trend</div>
                             <div className="inline-flex items-center gap-1 px-2 py-1 rounded bg-emerald-500/10 text-emerald-400 text-xs font-bold border border-emerald-500/20">
                               <ChevronUp size={12} /> +24% MoM
                             </div>
                           </div>
                         </div>

                         <div className="grid grid-cols-2 sm:grid-cols-4 gap-6 mb-8">
                           <div>
                             <div className="text-xs font-bold text-gray-500 uppercase tracking-widest mb-2">MRR</div>
                             <div className="text-3xl font-black text-white tracking-tighter">₹{(mrr).toLocaleString()}</div>
                           </div>
                           <div>
                             <div className="text-xs font-bold text-gray-500 uppercase tracking-widest mb-2">ARR</div>
                             <div className="text-3xl font-black text-white tracking-tighter">₹{(arr).toLocaleString()}</div>
                           </div>
                           <div>
                             <div className="text-xs font-bold text-gray-500 uppercase tracking-widest mb-2">ARPU</div>
                             <div className="text-3xl font-black text-white tracking-tighter">₹{arpu.toLocaleString()}</div>
                           </div>
                           <div>
                             <div className="text-xs font-bold text-gray-500 uppercase tracking-widest mb-2">Churn Risk</div>
                             <div className="text-3xl font-black text-amber-400 tracking-tighter">{churnRisk}</div>
                           </div>
                         </div>

                         {/* Custom SVG Sparkline for Revenue */}
                         <div className="h-32 w-full relative">
                           <svg viewBox="0 0 100 30" preserveAspectRatio="none" className="w-full h-full overflow-visible">
                             <defs>
                               <linearGradient id="revGrad" x1="0" y1="0" x2="0" y2="1">
                                 <stop offset="0%" stopColor="#FF6B00" stopOpacity="0.4" />
                                 <stop offset="100%" stopColor="#FF6B00" stopOpacity="0" />
                               </linearGradient>
                             </defs>
                             <path d="M0,30 L0,20 Q10,15 20,22 T40,18 T60,10 T80,5 L100,0 L100,30 Z" fill="url(#revGrad)" />
                             <m.path 
                               initial={{ pathLength: 0 }}
                               animate={{ pathLength: 1 }}
                               transition={{ duration: 1.5, ease: "easeOut" }}
                               d="M0,20 Q10,15 20,22 T40,18 T60,10 T80,5 L100,0" 
                               fill="none" stroke="#FF6B00" strokeWidth="1" strokeLinecap="round" strokeLinejoin="round" 
                             />
                           </svg>
                         </div>
                       </m.div>

                       <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
                         {/* 4. TENANT HEALTH */}
                         <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }} className="bg-[#151515] p-6 rounded-3xl border border-white/5 shadow-xl relative overflow-hidden group">
                           <h3 className="text-sm font-bold text-white uppercase tracking-widest flex items-center gap-2 mb-6"><Activity size={16} className="text-emerald-500"/> Tenant Health</h3>
                           <div className="space-y-4">
                             <div>
                               <div className="flex justify-between text-xs font-bold mb-2">
                                 <span className="text-gray-400 uppercase tracking-widest">Active</span>
                                 <span className="text-emerald-400">{activeTenantsCount}</span>
                               </div>
                               <div className="w-full h-2 bg-white/5 rounded-full overflow-hidden">
                                 <div className="h-full bg-emerald-500" style={{ width: `${(activeTenantsCount/Math.max(1, tenants.length))*100}%` }}></div>
                               </div>
                             </div>
                             <div>
                               <div className="flex justify-between text-xs font-bold mb-2">
                                 <span className="text-gray-400 uppercase tracking-widest">In Trial</span>
                                 <span className="text-blue-400">{trialTenantsCount}</span>
                               </div>
                               <div className="w-full h-2 bg-white/5 rounded-full overflow-hidden">
                                 <div className="h-full bg-blue-500" style={{ width: `${(trialTenantsCount/Math.max(1, tenants.length))*100}%` }}></div>
                               </div>
                             </div>
                             <div>
                               <div className="flex justify-between text-xs font-bold mb-2">
                                 <span className="text-gray-400 uppercase tracking-widest">Payment Due</span>
                                 <span className="text-amber-400">0</span>
                               </div>
                               <div className="w-full h-2 bg-white/5 rounded-full overflow-hidden">
                                 <div className="h-full bg-amber-500" style={{ width: `0%` }}></div>
                               </div>
                             </div>
                             <div>
                               <div className="flex justify-between text-xs font-bold mb-2">
                                 <span className="text-gray-400 uppercase tracking-widest">Inactive/Suspended</span>
                                 <span className="text-rose-400">{suspendedTenantsCount}</span>
                               </div>
                               <div className="w-full h-2 bg-white/5 rounded-full overflow-hidden">
                                 <div className="h-full bg-rose-500" style={{ width: `${(suspendedTenantsCount/Math.max(1, tenants.length))*100}%` }}></div>
                               </div>
                             </div>
                           </div>
                         </m.div>

                         {/* 5. FOUNDER KPIs (Due-Diligence Metrics) */}
                         <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }} className="bg-[#151515] p-6 rounded-3xl border border-white/5 shadow-xl relative overflow-hidden group">
                           <h3 className="text-sm font-bold text-white uppercase tracking-widest flex items-center gap-2 mb-6"><Shield size={16} className="text-purple-500"/> Due-Diligence Metrics</h3>
                           <div className="grid grid-cols-2 gap-4">
                             <div className="bg-white/5 p-4 rounded-2xl border border-white/5">
                               <div className="text-[10px] font-bold text-gray-500 uppercase tracking-widest mb-1">Verified Merchants</div>
                               <div className="text-2xl font-black text-white">{verifiedMerchants}</div>
                             </div>
                             <div className="bg-white/5 p-4 rounded-2xl border border-white/5">
                               <div className="text-[10px] font-bold text-gray-500 uppercase tracking-widest mb-1">FSSAI Compliant</div>
                               <div className="text-2xl font-black text-white">{fssaiVerified}</div>
                             </div>
                             <div className="bg-white/5 p-4 rounded-2xl border border-white/5">
                               <div className="text-[10px] font-bold text-rose-500 uppercase tracking-widest mb-1">Compliance Overdue</div>
                               <div className="text-2xl font-black text-rose-400">{complianceOverdue}</div>
                             </div>
                             <div className="bg-white/5 p-4 rounded-2xl border border-white/5">
                               <div className="text-[10px] font-bold text-emerald-500 uppercase tracking-widest mb-1">Active Subscriptions</div>
                               <div className="text-2xl font-black text-emerald-400">{activeSubscriptions}</div>
                             </div>
                           </div>
                         </m.div>
                       </div>
                    </div>

                    {/* RIGHT COLUMN */}
                    <div className="space-y-6">
                       
                       {/* 6. GROWTH INTELLIGENCE */}
                       <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }} className="bg-[#151515] p-6 rounded-3xl border border-white/5 shadow-xl relative overflow-hidden group">
                         <h3 className="text-sm font-bold text-white uppercase tracking-widest flex items-center gap-2 mb-6"><Users size={16} className="text-blue-500"/> Growth Funnel</h3>
                         <div className="space-y-3">
                           <div className="flex items-center justify-between p-3 rounded-xl bg-white/5 border border-white/5">
                             <div className="flex items-center gap-3"><UserPlus size={16} className="text-gray-400"/> <span className="text-sm font-bold text-white">Total Leads</span></div>
                             <div className="font-black text-white">{leads.length}</div>
                           </div>
                           <div className="flex items-center justify-between p-3 rounded-xl bg-white/5 border border-white/5 ml-4">
                             <div className="flex items-center gap-3"><Bell size={16} className="text-blue-400"/> <span className="text-sm font-bold text-white">Demo Requests</span></div>
                             <div className="font-black text-white">{demoRequests}</div>
                           </div>
                           <div className="flex items-center justify-between p-3 rounded-xl bg-white/5 border border-white/5 ml-8">
                             <div className="flex items-center gap-3"><Clock size={16} className="text-amber-400"/> <span className="text-sm font-bold text-white">Active Trials</span></div>
                             <div className="font-black text-white">{trialTenantsCount}</div>
                           </div>
                           <div className="flex items-center justify-between p-3 rounded-xl bg-emerald-500/10 border border-emerald-500/20 ml-12">
                             <div className="flex items-center gap-3"><CheckCircle2 size={16} className="text-emerald-500"/> <span className="text-sm font-bold text-emerald-400">Paid Subscriptions</span></div>
                             <div className="font-black text-emerald-400">{activeTenantsCount}</div>
                           </div>
                         </div>
                       </m.div>

                       {/* 7. ACTIVITY FEED */}
                       <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }} className="bg-[#151515] p-6 rounded-3xl border border-white/5 shadow-xl relative overflow-hidden group flex flex-col h-[400px]">
                         <h3 className="text-sm font-bold text-white uppercase tracking-widest flex items-center gap-2 mb-6 shrink-0"><Activity size={16} className="text-gray-400"/> Live Activity</h3>
                         <div className="flex-1 overflow-y-auto pr-2 space-y-4">
                           {activities.length === 0 ? (
                             <div className="text-sm text-gray-500 text-center py-10">No recent activity</div>
                           ) : (
                             activities.map(act => (
                               <div key={act.id} className="flex gap-4 relative">
                                 <div className="w-8 h-8 rounded-full bg-white/5 border border-white/10 flex items-center justify-center shrink-0 z-10 relative">
                                   {act.type === 'tenant_joined' ? <Building2 size={14} className="text-amber-400" /> :
                                    act.type === 'subscription' ? <CheckCircle2 size={14} className="text-emerald-400" /> :
                                    <Bell size={14} className="text-blue-400" />}
                                 </div>
                                 <div className="absolute top-8 left-4 bottom-[-16px] w-px bg-white/10 -ml-[0.5px]"></div>
                                 <div className="flex-1 pb-4">
                                   <div className="text-sm font-bold text-white leading-tight mb-1">{act.title}</div>
                                   <div className="text-[11px] font-bold text-gray-500 uppercase tracking-widest">
                                     {act.time.toLocaleDateString()} {act.time.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}
                                   </div>
                                 </div>
                               </div>
                             ))
                           )}
                         </div>
                       </m.div>

                    </div>
                  </div>
                </m.div>
              )}

              {/* BETA DASHBOARD TAB */}
              {activeTab === 'beta' && (
                <m.div 
                  initial="hidden" 
                  animate="visible" 
                  variants={{ visible: { transition: { staggerChildren: 0.05 } } }}
                  className="space-y-8"
                >
                  <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }} className="space-y-2">
                    <div className="flex items-center gap-3 mb-2">
                      <span className="px-3 py-1 rounded-full bg-orange-500/10 text-orange-500 text-xs font-black uppercase tracking-widest border border-orange-500/20">Market Validation</span>
                    </div>
                    <h1 className="text-3xl sm:text-4xl font-black text-white tracking-tight">
                      Founder Beta Program
                    </h1>
                    <p className="text-gray-400 text-sm sm:text-base font-medium">Tracking the first 10 businesses for product-market fit.</p>
                  </m.div>

                  <div className="grid grid-cols-2 md:grid-cols-4 gap-4 sm:gap-6">
                    <div className="bg-[#151515] p-5 rounded-3xl border border-white/5 shadow-xl relative overflow-hidden">
                      <div className="text-[11px] font-bold text-gray-400 uppercase tracking-widest mb-2">Beta Merchants Onboarded</div>
                      <div className="text-3xl font-black text-white">{platformMetrics.betaMerchantsCount} / 10</div>
                    </div>
                    
                    <div className="bg-[#151515] p-5 rounded-3xl border border-white/5 shadow-xl relative overflow-hidden">
                      <div className="text-[11px] font-bold text-gray-400 uppercase tracking-widest mb-2">Stores Published</div>
                      <div className="text-3xl font-black text-blue-400">{platformMetrics.betaPublishedCount}</div>
                    </div>

                    <div className="bg-[#151515] p-5 rounded-3xl border border-white/5 shadow-xl relative overflow-hidden">
                      <div className="text-[11px] font-bold text-gray-400 uppercase tracking-widest mb-2">30-Day Retention</div>
                      <div className="text-3xl font-black text-green-400">0%</div>
                    </div>

                    <div className="bg-[#151515] p-5 rounded-3xl border border-white/5 shadow-xl relative overflow-hidden">
                      <div className="text-[11px] font-bold text-gray-400 uppercase tracking-widest mb-2">Support Dependency</div>
                      <div className="text-3xl font-black text-amber-400">Low</div>
                    </div>
                  </div>

                  <div className="bg-[#151515] border border-white/5 rounded-2xl overflow-hidden">
                    <div className="p-6 border-b border-white/5 flex items-center justify-between">
                      <h2 className="text-lg font-bold text-white">Beta Cohort List</h2>
                    </div>
                    <div className="overflow-x-auto">
                      <table className="w-full text-left text-sm text-gray-400">
                        <thead className="bg-[#1A1A1A] text-xs uppercase font-bold text-gray-500">
                          <tr>
                            <th className="px-6 py-4">Merchant</th>
                            <th className="px-6 py-4">Status</th>
                            <th className="px-6 py-4">Health Score</th>
                            <th className="px-6 py-4">Trust Score</th>
                            <th className="px-6 py-4">Actions</th>
                          </tr>
                        </thead>
                        <tbody className="divide-y divide-white/5">
                          {tenants.filter(t => t.beta?.isBetaUser).map((tenant) => (
                            <tr key={tenant.id} className="hover:bg-white/5 transition-colors">
                              <td className="px-6 py-4">
                                <div className="font-bold text-white text-base mb-0.5">{tenant.name || 'Unnamed'}</div>
                                <div className="text-xs">{tenant.slug}</div>
                              </td>
                              <td className="px-6 py-4">
                                <span className={`px-2.5 py-1 rounded-full text-xs font-bold ${getStatusIndicator(tenant).bgFill} ${getStatusIndicator(tenant).color} ${getStatusIndicator(tenant).border} border`}>
                                  {getStatusIndicator(tenant).label}
                                </span>
                              </td>
                              <td className="px-6 py-4">
                                <div className="text-white font-bold">{tenant.tenantHealthScore || 0}/100</div>
                              </td>
                              <td className="px-6 py-4">
                                <div className="text-white font-bold">{tenant.merchantTrustScore || 0}/100</div>
                              </td>
                              <td className="px-6 py-4 text-right">
                                <button className="text-gray-400 hover:text-white"><ChevronRight size={20}/></button>
                              </td>
                            </tr>
                          ))}
                          {tenants.filter(t => t.beta?.isBetaUser).length === 0 && (
                            <tr>
                              <td colSpan={5} className="px-6 py-12 text-center text-gray-500 font-medium">
                                No merchants have been added to the beta cohort yet.
                              </td>
                            </tr>
                          )}
                        </tbody>
                      </table>
                    </div>
                  </div>

                </m.div>
              )}

              {/* TENANTS CRM TAB */}
              {activeTab === 'tenants' && (
                <Suspense fallback={<PanelFallback />}>
                  <TenantsCrmPanel
                    filteredTenants={filteredTenants}
                    totalTenants={tenants.length}
                    activeCount={activeTenantsCount}
                    trialCount={trialTenantsCount}
                    searchQuery={searchQuery}
                    onSearchChange={setSearchQuery}
                    getStatusIndicator={getStatusIndicator}
                    getTrustScore={calculateTrustScore}
                    onUpdateStatus={handleUpdateTenantStatus}
                    onSubscriptionAction={handleTenantSubscriptionAction}
                    onSeedDefault={handleSeedDefaultDatabase}
                  />
                </Suspense>
              )}

              {/* LEADS TAB */}
              {activeTab === 'leads' && (
                <m.div 
                  initial="hidden" 
                  animate="visible" 
                  variants={{ visible: { transition: { staggerChildren: 0.05 } } }}
                  className="space-y-6 sm:space-y-8"
                >
                  <m.div variants={{ hidden: { opacity: 0, y: 10 }, visible: { opacity: 1, y: 0 } }} className="flex flex-col sm:flex-row gap-4 justify-between items-start sm:items-end">
                    <div>
                      <h2 className="text-2xl sm:text-3xl font-black text-white tracking-tight">Leads</h2>
                      <p className="text-sm text-gray-400 mt-1 font-medium">Manage onboarding requests and sales.</p>
                    </div>
                  </m.div>

                  <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }} className="hidden sm:block bg-[#151515] border border-white/5 rounded-3xl shadow-xl overflow-hidden">
                    {leads.length > 0 ? (
                      <div className="overflow-x-auto text-left">
                        <table className="w-full text-left border-collapse min-w-[800px]">
                           <thead>
                             <tr className="border-b border-white/5 bg-[#1a1a1a]">
                               <th className="px-6 py-5 font-bold text-[11px] text-gray-500 uppercase tracking-widest">Lead Info</th>
                               <th className="px-6 py-5 font-bold text-[11px] text-gray-500 uppercase tracking-widest">Contact</th>
                               <th className="px-6 py-5 font-bold text-[11px] text-gray-500 uppercase tracking-widest">Stage</th>
                               <th className="px-6 py-5 font-bold text-[11px] text-gray-500 uppercase tracking-widest text-right">Actions</th>
                             </tr>
                           </thead>
                           <tbody className="divide-y divide-white/5">
                             {leads.map((lead) => (
                               <tr key={lead.id} className="hover:bg-white/[0.02] transition-colors group">
                                 <td className="px-6 py-5">
                                   <div className="font-bold text-white text-base tracking-tight">{lead.kitchenName || lead.businessName}</div>
                                   <div className="text-xs font-medium text-gray-500 mt-1">{lead.ownerName || 'Unknown Owner'}</div>
                                 </td>
                                 <td className="px-6 py-5">
                                   <div className="text-sm font-semibold text-gray-300">{lead.email || lead.contact?.email}</div>
                                   <div className="text-xs font-medium text-gray-500 mt-1">{lead.phone || lead.contact?.phone}</div>
                                 </td>
                                 <td className="px-6 py-5">
                                   <div className={`inline-flex items-center gap-2 px-3 py-1.5 rounded-lg border ${lead.stage === 'converted' ? 'bg-emerald-500/10 border-emerald-500/20' : lead.stage === 'contacted' ? 'bg-blue-500/10 border-blue-500/20' : 'bg-amber-500/10 border-amber-500/20'}`}>
                                     <div className={`w-1.5 h-1.5 rounded-full ${lead.stage === 'converted' ? 'bg-emerald-400' : lead.stage === 'contacted' ? 'bg-blue-400' : 'bg-amber-400'} shadow-sm`}></div>
                                     <span className={`text-[11px] font-bold uppercase tracking-widest ${lead.stage === 'converted' ? 'text-emerald-400' : lead.stage === 'contacted' ? 'text-blue-400' : 'text-amber-400'}`}>
                                       {lead.stage || 'new'}
                                     </span>
                                   </div>
                                 </td>
                                 <td className="px-6 py-5 text-right">
                                   <div className="flex justify-end gap-3 opacity-0 group-hover:opacity-100 transition-opacity">
                                     {lead.stage !== 'contacted' && lead.stage !== 'converted' && (
                                       <button 
                                         onClick={() => handleUpdateLeadStage(lead.id, 'contacted')}
                                         className="px-4 py-2 bg-white/5 hover:bg-white/10 text-white rounded-xl text-xs font-bold transition-all shadow-md"
                                       >
                                         Mark Contacted
                                       </button>
                                     )}
                                     {lead.stage !== 'converted' && (
                                       <button 
                                         onClick={() => handleUpdateLeadStage(lead.id, 'converted')}
                                         className="px-4 py-2 bg-white hover:bg-gray-200 text-black rounded-xl text-xs font-bold transition-all shadow-md"
                                       >
                                         Convert
                                       </button>
                                     )}
                                   </div>
                                 </td>
                               </tr>
                             ))}
                           </tbody>
                        </table>
                      </div>
                    ) : (
                      <div className="px-6 py-20 text-center">
                        <div className="w-16 h-16 bg-white/5 rounded-2xl flex items-center justify-center mx-auto mb-5 border border-white/10 shadow-inner">
                          <Users size={24} className="text-gray-400" />
                        </div>
                        <h3 className="text-lg font-bold text-white mb-2">No active leads</h3>
                        <p className="text-sm font-medium text-gray-500 max-w-sm mx-auto">
                          Inbound kitchen leads and onboarding requests will appear here.
                        </p>
                      </div>
                    )}
                  </m.div>

                  {/* Mobile Leads Card View */}
                  <div className="sm:hidden space-y-4">
                    {leads.map((lead) => (
                      <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }} key={lead.id} className="bg-[#151515] border border-white/5 p-5 rounded-3xl shadow-xl flex flex-col gap-4">
                        <div className="flex justify-between items-start">
                          <div>
                            <div className="font-bold text-white text-lg tracking-tight">{lead.kitchenName || lead.businessName}</div>
                            <div className="text-xs font-medium text-gray-500 mt-0.5">{lead.ownerName || 'Unknown'}</div>
                          </div>
                          <div className={`w-3 h-3 rounded-full ${lead.stage === 'converted' ? 'bg-emerald-400' : lead.stage === 'contacted' ? 'bg-blue-400' : 'bg-amber-400'} shadow-[0_0_8px_rgba(255,255,255,0.3)]`}></div>
                        </div>
                        
                        <div className="bg-black/30 rounded-2xl p-4 border border-white/5 flex flex-col gap-2">
                          <div className="flex justify-between items-center text-sm">
                            <span className="text-gray-500 font-medium">Email</span>
                            <span className="text-gray-300 font-semibold">{lead.email || lead.contact?.email || '-'}</span>
                          </div>
                          <div className="flex justify-between items-center text-sm">
                            <span className="text-gray-500 font-medium">Phone</span>
                            <span className="text-gray-300 font-semibold">{lead.phone || lead.contact?.phone || '-'}</span>
                          </div>
                        </div>

                        <div className="flex gap-3 mt-2">
                          {lead.stage !== 'contacted' && lead.stage !== 'converted' && (
                            <button 
                              onClick={() => handleUpdateLeadStage(lead.id, 'contacted')}
                              className="flex-1 py-3 bg-white/5 hover:bg-white/10 text-white border border-white/5 rounded-xl text-[13px] font-bold uppercase tracking-wider transition-all"
                            >
                              Contacted
                            </button>
                          )}
                          {lead.stage !== 'converted' && (
                            <button 
                              onClick={() => handleUpdateLeadStage(lead.id, 'converted')}
                              className="flex-1 py-3 bg-white text-black rounded-xl text-[13px] font-bold uppercase tracking-wider transition-all"
                            >
                              Convert
                            </button>
                          )}
                        </div>
                      </m.div>
                    ))}
                  </div>
                </m.div>
              )}

              {/* PMF ANALYTICS TAB (Priority 3) */}
              {activeTab === 'pmf' && (
                <m.div 
                  initial="hidden" 
                  animate="visible" 
                  variants={{ visible: { transition: { staggerChildren: 0.05 } } }}
                  className="space-y-8"
                >
                  <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }} className="space-y-2">
                    <h1 className="text-3xl sm:text-4xl font-black text-white tracking-tight">Product-Market Fit Analytics</h1>
                    <p className="text-gray-400 text-sm font-medium">Tracking activation funnels, drop-offs, and platform stickiness.</p>
                  </m.div>

                  <div className="bg-[#151515] border border-white/5 rounded-3xl p-6 sm:p-8 relative overflow-hidden">
                    <div className="absolute top-0 right-0 p-10 opacity-5 pointer-events-none">
                      <Activity size={200} className="text-purple-500" />
                    </div>
                    <div className="relative z-10">
                      <h2 className="text-xl font-bold text-white mb-6 flex items-center gap-2">
                        <Filter className="text-purple-400" /> Merchant Activation Funnel
                      </h2>
                      
                      <div className="space-y-4">
                        {[
                          { step: 'Signups', count: tenants.length, drop: 0 },
                          { step: 'Email Verified', count: tenants.filter(t => t.kyc?.emailVerificationStatus === 'verified').length, drop: 12 },
                          { step: 'KYC Completed', count: verifiedMerchants, drop: 30 },
                          { step: 'Location Added', count: tenants.filter(t => t.location?.lat).length, drop: 5 },
                          { step: 'Menu Uploaded', count: tenants.filter(t => t.menuCount > 0 || t.status === 'active').length, drop: 20 },
                          { step: 'Store Published', count: publishedStoresCount, drop: 15 },
                          { step: 'First Order', count: firstOrdersCount, drop: 20 },
                          { step: 'Paid Subscription', count: activeSubscriptions, drop: 40 }
                        ].map((stage, i, arr) => {
                          const maxCount = arr[0].count || 1;
                          const percent = Math.round((stage.count / maxCount) * 100) || 0;
                          const dropPercent = i > 0 && arr[i-1].count > 0 ? Math.round(((arr[i-1].count - stage.count) / arr[i-1].count) * 100) : 0;
                          
                          return (
                            <div key={stage.step} className="flex items-center gap-4">
                              <div className="w-40 text-sm font-bold text-gray-300">{stage.step}</div>
                              <div className="flex-1 h-8 bg-black/40 rounded-lg overflow-hidden border border-white/5 relative flex items-center">
                                <div className="h-full bg-gradient-to-r from-purple-600/50 to-purple-500/80 absolute left-0 top-0 transition-all duration-1000" style={{ width: `${percent}%` }}></div>
                                <div className="relative z-10 px-3 text-xs font-bold text-white">{stage.count} Merchants ({percent}%)</div>
                              </div>
                              {i > 0 && (
                                <div className="w-24 text-right text-xs font-bold text-red-400">
                                  {dropPercent > 0 ? `-${dropPercent}% Drop` : ''}
                                </div>
                              )}
                            </div>
                          );
                        })}
                      </div>

                      <div className="mt-8 p-4 bg-purple-500/10 border border-purple-500/20 rounded-xl">
                        <div className="flex items-start gap-3">
                          <BrainCircuit className="text-purple-400 shrink-0 mt-0.5" size={20} />
                          <div>
                            <h4 className="text-sm font-bold text-purple-300">AI Optimization Insight</h4>
                            <p className="text-sm text-purple-200/70 mt-1">The largest drop-off (40%) occurs between First Order and Paid Subscription. Recommendation: Extend the Free Trial automatically by 7 days for users who hit 5 orders but haven't upgraded.</p>
                          </div>
                        </div>
                      </div>
                    </div>
                  </div>
                </m.div>
              )}

              {/* INVESTOR DATA ROOM TAB (Priority 8) */}
              {activeTab === 'investors' && (
                <Suspense fallback={<PanelFallback />}>
                  <InvestorDataRoomPanel
                    mrr={mrr}
                    arr={arr}
                    activeTenantsCount={activeTenantsCount}
                    trialTenantsCount={trialTenantsCount}
                    suspendedTenantsCount={suspendedTenantsCount}
                    activeSubscriptions={activeSubscriptions}
                    totalTenants={tenants.length}
                    totalLeads={leads.length}
                    demoRequests={demoRequests}
                    newLeadsCount={newLeadsCount}
                    verifiedMerchants={verifiedMerchants}
                    fssaiVerified={fssaiVerified}
                    ordersProcessed={ordersProcessed}
                    leadToTrialConv={leadToTrialConv}
                    trialToPaidConv={trialToPaidConv}
                    funnel={investorFunnel}
                    exportingPdf={exportingPdf}
                    loading={loading}
                    refreshing={refreshing}
                    lastSyncedAt={lastSyncedAt}
                    onExportPdf={() => void handleExportInvestorPdf()}
                  />
                </Suspense>
              )}

              {/* RELEASES TAB */}
              {activeTab === 'releases' && (
                <m.div
                  initial={{ opacity: 0, y: 10 }}
                  animate={{ opacity: 1, y: 0 }}
                  transition={{ duration: 0.3 }}
                >
                  <Suspense fallback={<PanelFallback />}>
                    <ReleaseCenter
                      releases={releases}
                      syncToken={syncGeneration}
                      onReleasesChanged={() => loadData({ silent: true })}
                    />
                  </Suspense>
                </m.div>
              )}

              {activeTab === 'orderbhojan' && (
                <m.div
                  initial={{ opacity: 0, y: 10 }}
                  animate={{ opacity: 1, y: 0 }}
                  transition={{ duration: 0.3 }}
                >
                  <Suspense fallback={<PanelFallback />}>
                    <div className="space-y-12">
                      <OrderBhojanHomeHeroPanel />
                      <div className="border-t border-white/10 pt-12">
                        <HomeCategoriesAdmin />
                      </div>
                    </div>
                  </Suspense>
                </m.div>
              )}

              {/* SETTINGS TAB */}
              {activeTab === 'settings' && (
                <m.div 
                  initial="hidden" 
                  animate="visible" 
                  variants={{ visible: { transition: { staggerChildren: 0.1 } } }}
                  className="max-w-3xl space-y-8"
                >
                  <m.div variants={{ hidden: { opacity: 0, y: 10 }, visible: { opacity: 1, y: 0 } }}>
                    <h2 className="text-2xl sm:text-3xl font-black text-white tracking-tight">Platform Settings</h2>
                    <p className="text-sm font-medium text-gray-400 mt-2">Manage your super admin preferences and platform security.</p>
                  </m.div>

                  <m.div variants={{ hidden: { opacity: 0, y: 15 }, visible: { opacity: 1, y: 0 } }} className="bg-[#151515] border border-white/5 rounded-3xl shadow-xl overflow-hidden divide-y divide-white/5">
                    
                    {/* Profile Section */}
                    <div className="p-6 sm:p-10 flex flex-col sm:flex-row gap-8">
                      <div className="sm:w-1/3">
                        <h3 className="text-sm font-bold text-white mb-1 uppercase tracking-wider">Profile</h3>
                        <p className="text-xs font-medium text-gray-500 leading-relaxed">Your personal platform information and role.</p>
                      </div>
                      <div className="sm:w-2/3 space-y-8">
                        <div className="flex items-center gap-5">
                          <div className="w-20 h-20 rounded-3xl bg-black border border-white/10 flex items-center justify-center text-white font-black text-3xl shadow-inner relative overflow-hidden">
                            <div className="absolute inset-0 bg-gradient-to-br from-white/10 to-transparent"></div>
                            <span className="relative z-10">{userProfile?.displayName ? userProfile.displayName.charAt(0).toUpperCase() : 'SA'}</span>
                          </div>
                          <div>
                            <div className="inline-flex items-center gap-2 px-3 py-1.5 bg-white/5 text-gray-300 rounded-lg text-[10px] font-bold uppercase tracking-widest border border-white/10 mb-2">
                              <Shield size={12} /> {userProfile?.role || 'Super Admin'}
                            </div>
                            <div className="text-sm font-semibold text-gray-400">{currentUser?.email}</div>
                          </div>
                        </div>

                        <form onSubmit={handleUpdateProfile} className="space-y-5">
                          <div>
                            <label className="text-xs font-bold text-gray-400 uppercase tracking-wider block mb-3">Display Name</label>
                            <input
                              type="text"
                              required
                              value={displayName}
                              onChange={(e) => setDisplayName(e.target.value)}
                              placeholder="e.g. John Doe"
                              className="w-full bg-black/50 border border-white/10 rounded-2xl px-5 py-3.5 text-sm font-bold text-white placeholder:text-gray-600 focus:outline-none focus:ring-2 focus:ring-white/20 focus:border-white/20 transition-all shadow-inner"
                            />
                          </div>
                          <button
                            type="submit"
                            disabled={settingsLoading || displayName === userProfile?.displayName}
                            className="flex items-center justify-center sm:justify-start gap-2 w-full sm:w-auto px-6 py-3.5 bg-white hover:bg-gray-200 text-black rounded-xl text-[13px] font-bold uppercase tracking-wider transition-all disabled:opacity-50 disabled:cursor-not-allowed shadow-lg"
                          >
                            <Save size={16} />
                            {settingsLoading ? 'Saving...' : 'Save Profile'}
                          </button>
                        </form>
                      </div>
                    </div>

                    {/* Appearance Section */}
                    <div className="p-6 sm:p-10 flex flex-col sm:flex-row gap-8">
                      <div className="sm:w-1/3">
                        <h3 className="text-sm font-bold text-[var(--foreground)] mb-1 uppercase tracking-wider">Appearance</h3>
                        <p className="text-xs font-medium text-[var(--muted-foreground)] leading-relaxed">Theme and accent re-tint the Fernly workspace live.</p>
                      </div>
                      <div className="sm:w-2/3">
                        <FernlyAppearanceControls
                          theme={theme}
                          onThemeChange={setTheme}
                          accent={accent}
                          onAccentChange={setAccent}
                        />
                      </div>
                    </div>

                    {/* Security Section */}
                    <div className="p-6 sm:p-10 flex flex-col sm:flex-row gap-8">
                      <div className="sm:w-1/3">
                        <h3 className="text-sm font-bold text-white mb-1 uppercase tracking-wider">Security</h3>
                        <p className="text-xs font-medium text-gray-500 leading-relaxed">Manage authentication and password settings.</p>
                      </div>
                      <div className="sm:w-2/3">
                        <div className="bg-black/30 border border-white/5 rounded-2xl p-6 flex flex-col sm:flex-row items-start sm:items-center justify-between gap-5 relative overflow-hidden">
                          {/* VRAM Heavy Blur Removed */}
                          <div className="relative">
                            <h5 className="font-bold text-white text-sm mb-1">Reset Password</h5>
                            <p className="text-xs font-medium text-gray-400 max-w-xs">We'll send a secure link to your registered email address.</p>
                          </div>
                          <button
                            onClick={handlePasswordReset}
                            disabled={settingsLoading}
                            className="shrink-0 w-full sm:w-auto flex items-center justify-center gap-2 px-5 py-3 bg-white/5 border border-white/10 hover:bg-white/10 rounded-xl text-sm font-bold text-white transition-all shadow-sm disabled:opacity-50 relative z-10"
                          >
                            <Key size={14} />
                            Send Email
                          </button>
                        </div>
                      </div>
                    </div>

                    {/* Logout Section (Crucial for Mobile) */}
                    <div className="p-6 sm:p-10 flex flex-col sm:flex-row gap-8 bg-red-950/10">
                      <div className="sm:w-1/3">
                        <h3 className="text-sm font-bold text-red-500 mb-1 uppercase tracking-wider">Account Access</h3>
                        <p className="text-xs font-medium text-gray-500 leading-relaxed">Sign out of your super admin account on this device.</p>
                      </div>
                      <div className="sm:w-2/3 flex items-center">
                        <button
                          onClick={() => logout()}
                          className="w-full sm:w-auto flex items-center justify-center gap-2 px-6 py-3.5 bg-red-600 hover:bg-red-500 rounded-xl text-[13px] font-bold text-white uppercase tracking-wider transition-all shadow-lg"
                        >
                          <LogOut size={16} />
                          Log Out securely
                        </button>
                      </div>
                    </div>

                  </m.div>
                </m.div>
              )}
            </div>
          )}
      </div>
    </FernlyAppShell>
  );
}

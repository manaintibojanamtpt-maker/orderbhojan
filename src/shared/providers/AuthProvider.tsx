import React, { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';
import type { User } from 'firebase/auth';
import {
  continueAsGuest,
  completePhoneSignIn,
  handlePendingGoogleRedirect,
  signInWithGoogle,
  signOut as signOutUser,
  startPhoneSignIn,
  fetchBearerToken,
} from '@/features/auth/application/authService';
import { bootstrapCustomerSession } from '@/features/auth/application/profileBootstrapService';
import { clearGoogleRedirectAttempt, mapFirebaseUser } from '@/features/auth/infrastructure/firebaseAuth';
import { formatAuthError } from '@/lib/authErrors';
import { resolveAuthPhase, type AuthPhase, type AuthSessionUser } from '@/features/auth/domain/auth.types';
import { useAuthSessionStore } from '@/features/auth/store/authSessionStore';
import {
  ensureAuthPersistence,
  initializeFirebase,
  isFirebaseConfigured,
  subscribeToAuthState,
} from '@/firebase';
import { setMarketplaceAuthTokenProvider } from '@/marketplace-api';
import { trackEvent } from '@/telemetry';

export type AuthStatus = AuthPhase;

export interface AuthContextValue {
  readonly status: AuthStatus;
  readonly user: User | null;
  readonly sessionUser: AuthSessionUser | null;
  readonly isGuest: boolean;
  readonly isAuthenticated: boolean;
  readonly redirectError: string | null;
  readonly getIdToken: () => Promise<string | null>;
  readonly signInWithGoogle: () => Promise<void>;
  readonly continueAsGuest: () => Promise<void>;
  readonly startPhoneSignIn: (phone: string, containerId: string) => Promise<void>;
  readonly completePhoneSignIn: (otp: string) => Promise<void>;
  readonly signOut: () => Promise<void>;
}

const AuthContext = createContext<AuthContextValue | null>(null);

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const guestBrowsing = useAuthSessionStore((state) => state.guestBrowsing);
  const [authReady, setAuthReady] = useState(!isFirebaseConfigured());
  const [user, setUser] = useState<User | null>(null);
  const [sessionUser, setSessionUser] = useState<AuthSessionUser | null>(null);
  const [redirectError, setRedirectError] = useState<string | null>(null);

  const [startupError, setStartupError] = useState<string | null>(null);

  useEffect(() => {
    if (!isFirebaseConfigured()) {
      clearGoogleRedirectAttempt();
      return;
    }

    let active = true;

    let unsubscribe: (() => void) | undefined;

    const failStartup = (message: string) => {
      if (!active) return;
      active = false;
      unsubscribe?.();
      clearGoogleRedirectAttempt();
      setStartupError(message);
    };
    const deadline = window.setTimeout(() => failStartup('Session initialization timed out. Check your connection and Firebase configuration.'), 15000);

    void (async () => {
      initializeFirebase();
      let redirectSessionUser: AuthSessionUser | null = null;

      try {
        await ensureAuthPersistence();
        if (!active) return;
        const result = await handlePendingGoogleRedirect();
        if (!active) return;
        redirectSessionUser = result.user;
        if (redirectSessionUser) {
          setSessionUser(redirectSessionUser);
          useAuthSessionStore.getState().setGuestBrowsing(false);
          setRedirectError(null);
        }
      } catch (error) {
        if (!active) return;
        clearGoogleRedirectAttempt();
        setRedirectError(formatAuthError(error));
        if (import.meta.env.DEV) {
          console.warn('[OrderBhojan] Google redirect result skipped', error);
        }
      }

      if (!active) return;
      unsubscribe = subscribeToAuthState((nextUser) => {
        if (!active) return;
        window.clearTimeout(deadline);
        setUser(nextUser);
        const mapped = nextUser ? mapFirebaseUser(nextUser) : null;
        // Firebase has resolved this identity, including sign-out from another tab.
        setSessionUser(mapped);
        setAuthReady(true);
        if (mapped && !mapped.isAnonymous && mapped.provider !== 'guest') {
          useAuthSessionStore.getState().setGuestBrowsing(false);
          void bootstrapCustomerSession(mapped).catch((error) => {
            if (import.meta.env.DEV) {
              console.warn('[OrderBhojan] Customer profile bootstrap skipped', error);
            }
          });
        }
        trackEvent({
          name: 'auth_state_changed',
          properties: {
            authenticated: Boolean(nextUser && !nextUser.isAnonymous),
            anonymous: Boolean(nextUser?.isAnonymous),
          },
        });
      });
    })().catch(error => {
      window.clearTimeout(deadline);
      failStartup(formatAuthError(error));
    });

    return () => {
      active = false;
      window.clearTimeout(deadline);
      unsubscribe?.();
    };
  }, []);

  const status = resolveAuthPhase({
    firebaseConfigured: isFirebaseConfigured(),
    authReady,
    firebaseUser: sessionUser,
    guestBrowsing,
  });

  const signInWithGoogleAction = useCallback(async () => {
    const result = await signInWithGoogle();
    if (result.user) {
      setSessionUser(result.user);
    }
  }, []);

  const continueAsGuestAction = useCallback(async () => {
    const result = await continueAsGuest();
    if (result.user) {
      setSessionUser(result.user);
    }
  }, []);

  const startPhoneSignInAction = useCallback(async (phone: string, containerId: string) => {
    await startPhoneSignIn(phone, containerId);
  }, []);

  const completePhoneSignInAction = useCallback(async (otp: string) => {
    const result = await completePhoneSignIn(otp);
    if (result.user) {
      setSessionUser(result.user);
    }
  }, []);

  const signOutAction = useCallback(async () => {
    await signOutUser();
    setUser(null);
    setSessionUser(null);
  }, []);

  const value = useMemo<AuthContextValue>(
    () => ({
      status,
      user,
      sessionUser,
      isGuest: status === 'guest' || status === 'unconfigured',
      isAuthenticated: status === 'authenticated',
      redirectError,
      getIdToken: () => fetchBearerToken(),
      signInWithGoogle: signInWithGoogleAction,
      continueAsGuest: continueAsGuestAction,
      startPhoneSignIn: startPhoneSignInAction,
      completePhoneSignIn: completePhoneSignInAction,
      signOut: signOutAction,
    }),
    [
      status,
      user,
      sessionUser,
      redirectError,
      signInWithGoogleAction,
      continueAsGuestAction,
      startPhoneSignInAction,
      completePhoneSignInAction,
      signOutAction,
    ],
  );

  if (startupError) {
    return <main className="p-6" role="alert">
      <h1>Could not check your session</h1>
      <p>{startupError}</p>
      <button type="button" onClick={() => window.location.reload()}>Retry</button>
    </main>;
  }
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth(): AuthContextValue {
  const ctx = useContext(AuthContext);
  if (!ctx) {
    throw new Error('useAuth must be used within AuthProvider');
  }
  return ctx;
}

export function useMarketplaceAuthBinding(): void {
  const { getIdToken } = useAuth();

  useEffect(() => {
    setMarketplaceAuthTokenProvider(getIdToken);
    return () => setMarketplaceAuthTokenProvider(null);
  }, [getIdToken]);
}

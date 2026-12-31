import { Clock3, LocateFixed, MapPin } from 'lucide-react';
import { useEffect, useRef, useState, type MouseEvent } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import BottomSheet from '@bhojan/storefront-design-system/layout/BottomSheet';
import { GlassCard } from '@bhojan/storefront-design-system/primitives/GlassCard';
import { Skeleton } from '@bhojan/storefront-design-system/primitives/Skeleton';
import { SoftButton } from '@bhojan/storefront-design-system/primitives/SoftButton';
import { EmptyStateView } from '@/shared/ui/EmptyStateView';
import { useAuth } from '@/shared/providers/AuthProvider';
import { useActiveLocation, useRecentLocationsList, useSavedAddressesList } from '../hooks/useActiveLocation';
import { useLocationActions } from '../hooks/useLocationActions';
import { useLocationUiState } from '../hooks/useActiveLocation';
import { useLocationSessionStore } from '../store/locationSessionStore';
import { persistAuthReturnTo } from '@/features/auth/domain/authReturnTo';
import { LOCATION_ERROR_CODES } from '../domain/location.errors';
import {
  autocompleteLocation,
  fetchPlaceDetails,
  type AutocompletePredictionDto,
} from '../infrastructure/marketplaceLocationClient';
import { AddressFormSheet } from './AddressFormSheet';

export function LocationSelectorSheet() {
  const open = useLocationSessionStore((s) => s.selectorOpen);
  const {
    closeSelector,
    requestCurrentLocation,
    selectSavedAddress,
    selectRecentLocation,
    refreshSavedAddresses,
  } = useLocationActions();
  const { uiStatus, uiError } = useLocationUiState();
  const captureInFlight = useLocationSessionStore((s) => s.locationCaptureInFlight);
  const isDetecting = uiStatus === 'loading' || captureInFlight;
  const active = useActiveLocation();
  const saved = useSavedAddressesList();
  const recent = useRecentLocationsList();
  const { isAuthenticated } = useAuth();
  const navigate = useNavigate();
  const routeLocation = useLocation();
  const [search, setSearch] = useState('');
  const [manualFormOpen, setManualFormOpen] = useState(false);
  const [addressSyncFailed, setAddressSyncFailed] = useState(false);
  const [predictions, setPredictions] = useState<AutocompletePredictionDto[]>([]);
  const [autocompleteBusy, setAutocompleteBusy] = useState(false);
  const sessionTokenRef = useRef<string>(
    typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
      ? crypto.randomUUID()
      : `sess-${Date.now()}`,
  );
  const { setManualSession } = useLocationActions();

  useEffect(() => {
    const query = search.trim();
    if (!open || query.length < 3) {
      setPredictions([]);
      return;
    }
    let cancelled = false;
    setAutocompleteBusy(true);
    const timer = window.setTimeout(() => {
      void autocompleteLocation({
        query,
        sessionToken: sessionTokenRef.current,
        lat: active?.coordinates.lat,
        lng: active?.coordinates.lng,
      })
        .then((res) => {
          if (!cancelled) setPredictions(res.predictions);
        })
        .catch(() => {
          if (!cancelled) setPredictions([]);
        })
        .finally(() => {
          if (!cancelled) setAutocompleteBusy(false);
        });
    }, 350);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [open, search, active?.coordinates.lat, active?.coordinates.lng]);

  const handleSelectPrediction = async (prediction: AutocompletePredictionDto) => {
    try {
      if (prediction.placeId.startsWith('nominatim:')) {
        const coordsPart = prediction.placeId.replace('nominatim:', '').split(',');
        const lat = Number(coordsPart[0]);
        const lng = Number(coordsPart[1]);
        if (Number.isFinite(lat) && Number.isFinite(lng)) {
          await setManualSession(
            { lat, lng, source: 'geocode', capturedAt: new Date().toISOString() },
            prediction.fullText,
          );
          closeSelector();
          return;
        }
      }
      const details = await fetchPlaceDetails({
        placeId: prediction.placeId,
        sessionToken: sessionTokenRef.current,
      });
      sessionTokenRef.current =
        typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
          ? crypto.randomUUID()
          : `sess-${Date.now()}`;
      await setManualSession(
        {
          lat: details.coordinates.lat,
          lng: details.coordinates.lng,
          source: 'geocode',
          capturedAt: new Date().toISOString(),
        },
        details.formattedAddress || prediction.fullText,
      );
      closeSelector();
    } catch {
      openManualAddressForm();
    }
  };

  useEffect(() => {
    if (!open || !isAuthenticated) {
      setAddressSyncFailed(false);
      return;
    }
    void refreshSavedAddresses().then((ok) => setAddressSyncFailed(!ok));
  }, [isAuthenticated, open, refreshSavedAddresses]);
  const signInPath = `/auth?returnTo=${encodeURIComponent(`${routeLocation.pathname}${routeLocation.search}`)}`;
  const returnPath = `${routeLocation.pathname}${routeLocation.search}`;

  const openManualAddressForm = () => {
    closeSelector();
    setManualFormOpen(true);
  };

  const handleSignIn = (event: MouseEvent<HTMLButtonElement>) => {
    event.preventDefault();
    event.stopPropagation();
    persistAuthReturnTo(returnPath);
    navigate(signInPath, { state: { from: returnPath } });
    closeSelector();
  };

  const filteredSaved = saved.filter((a) => {
    const label = `${a.label} ${a.customLabel ?? ''} ${a.address.formattedAddress ?? ''}`.toLowerCase();
    return label.includes(search.toLowerCase());
  });

  const isTimeoutError = uiError?.code === LOCATION_ERROR_CODES.TIMEOUT;
  const showFooterAdd = isAuthenticated && filteredSaved.length > 0 && !search.trim();

  return (
    <>
      <BottomSheet isOpen={open} onClose={closeSelector} title="Deliver to" panelClassName="bg-[#120e0c] text-white">
        <div className="flex flex-col gap-4">
          <input
            type="search"
            value={search}
            onChange={(event) => setSearch(event.target.value)}
            placeholder="Search area, street, landmark, or saved address"
            aria-label="Search addresses"
            className="w-full rounded-[1.25rem] border border-white/10 bg-white/[0.04] px-4 py-3 text-base text-white outline-none placeholder:text-white/55 focus:border-[#E8720C]/50"
          />

          {autocompleteBusy && search.trim().length >= 3 ? (
            <p className="text-xs text-white/55">Searching places…</p>
          ) : null}

          {predictions.length > 0 ? (
            <section className="flex flex-col gap-1.5" aria-label="Address suggestions">
              <p className="text-xs font-semibold uppercase tracking-wide text-white/60">Suggestions</p>
              {predictions.map((p) => (
                <SoftButton
                  key={p.placeId}
                  type="button"
                  tone="ghost"
                  fullWidth
                  className="!justify-start min-h-11 touch-manipulation text-left"
                  onClick={() => void handleSelectPrediction(p)}
                >
                  <MapPin className="h-4 w-4 shrink-0 text-[#E8720C]" aria-hidden />
                  <span className="truncate">{p.fullText}</span>
                </SoftButton>
              ))}
            </section>
          ) : null}

          <SoftButton
            type="button"
            fullWidth
            disabled={isDetecting}
            className="min-h-11 touch-manipulation"
            onClick={() => {
              void requestCurrentLocation();
            }}
          >
            <LocateFixed className="h-4 w-4" aria-hidden />
            {isDetecting ? 'Detecting…' : 'Use current location'}
          </SoftButton>

          {uiError ? (
            <div role="alert">
              <GlassCard hoverEffect={false} className="!rounded-[1.25rem] !p-4">
                <p className="text-sm text-white/80">{uiError.message}</p>
                <div className="mt-3 flex flex-wrap gap-2">
                  {uiError.retryable ? (
                    <SoftButton
                      type="button"
                      tone="ghost"
                      size="compact"
                      onClick={() => void requestCurrentLocation()}
                    >
                      Retry
                    </SoftButton>
                  ) : null}
                  <SoftButton type="button" tone="secondary" size="compact" onClick={openManualAddressForm}>
                    {isTimeoutError ? 'Enter address manually' : 'Enter manually'}
                  </SoftButton>
                </div>
              </GlassCard>
            </div>
          ) : null}

          {active?.serviceability?.message ? (
            <p className="text-xs text-white/60">{active.serviceability.message}</p>
          ) : null}

          {recent.length > 0 ? (
            <section className="flex flex-col gap-2" aria-label="Recent locations">
              <p className="text-sm font-bold text-white">Recent</p>
              {recent.map((entry) => (
                <SoftButton
                  key={entry.id}
                  type="button"
                  tone="ghost"
                  fullWidth
                  className="!justify-start min-h-11 touch-manipulation"
                  onClick={() => void selectRecentLocation(entry.id)}
                >
                  <Clock3 className="h-4 w-4" aria-hidden />
                  {entry.displayLabel}
                </SoftButton>
              ))}
            </section>
          ) : null}

          <SoftButton
            type="button"
            tone="secondary"
            fullWidth
            disabled={isDetecting}
            className="min-h-11 touch-manipulation"
            onClick={openManualAddressForm}
          >
            Enter address manually
          </SoftButton>

          {isAuthenticated ? (
            <section className="flex flex-col gap-2" aria-label="Saved addresses">
              <p className="text-sm font-bold text-white">Saved addresses</p>
              {uiStatus === 'loading' && saved.length === 0 ? (
                <Skeleton className="h-12 w-full rounded-[1.25rem]" />
              ) : null}
              {addressSyncFailed ? (
                <EmptyStateView
                  title="Could not load saved addresses"
                  description="Check your connection and try again."
                  actionLabel="Retry"
                  onAction={() => {
                    void refreshSavedAddresses().then((ok) => setAddressSyncFailed(!ok));
                  }}
                />
              ) : filteredSaved.length === 0 ? (
                <EmptyStateView
                  title={search.trim() ? 'No matching addresses' : 'No saved addresses'}
                  description={
                    search.trim()
                      ? 'Try a different search or add a new address.'
                      : 'Add home, work, or other addresses for faster checkout.'
                  }
                  actionLabel={search.trim() ? undefined : 'Add address'}
                  onAction={search.trim() ? undefined : openManualAddressForm}
                />
              ) : (
                filteredSaved.map((addr) => (
                  <SoftButton
                    key={addr.id}
                    type="button"
                    tone="ghost"
                    fullWidth
                    className="!h-auto !min-h-11 !flex-col !items-start !gap-1 !py-3 overflow-hidden min-w-0 touch-manipulation"
                    onClick={() => void selectSavedAddress(addr.id)}
                  >
                    <span className="text-sm font-bold text-white truncate w-full text-left">
                      {addr.customLabel ?? addr.label}
                      {addr.isDefault ? ' · Default' : ''}
                    </span>
                    <span className="text-xs text-white/60 truncate w-full text-left">{addr.address.formattedAddress ?? addr.address.street}</span>
                  </SoftButton>
                ))
              )}
              {showFooterAdd ? (
                <SoftButton
                  type="button"
                  tone="secondary"
                  fullWidth
                  disabled={isDetecting}
                  className="min-h-11 touch-manipulation"
                  onClick={openManualAddressForm}
                >
                  Add address
                </SoftButton>
              ) : null}
            </section>
          ) : (
            <GlassCard hoverEffect={false} className="relative z-10 !rounded-[1.25rem] !p-4">
              <p className="text-sm text-white/80">Sign in to save addresses for faster checkout.</p>
              <SoftButton
                type="button"
                tone="secondary"
                fullWidth
                className="relative z-10 mt-3 min-h-11 touch-manipulation"
                onClick={handleSignIn}
                onPointerDown={(event) => event.stopPropagation()}
              >
                Sign in
              </SoftButton>
            </GlassCard>
          )}
        </div>
      </BottomSheet>
      <AddressFormSheet open={manualFormOpen} onClose={() => setManualFormOpen(false)} />
    </>
  );
}

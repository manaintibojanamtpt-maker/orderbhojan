import { useEffect, useRef, useState } from 'react';
import { LocateFixed, MapPin } from 'lucide-react';
import { GlassCard } from '@bhojan/storefront-design-system/primitives/GlassCard';
import { SoftButton } from '@bhojan/storefront-design-system/primitives/SoftButton';
import type { GeoCoordinates } from '../domain/location.types';
import { useLocationActions } from '../hooks/useLocationActions';
import {
  isOrderBhojanMapsWebEnabled,
  loadGoogleMapsJsApi,
  type GoogleMapInstance,
  type GoogleMapsWindow,
  type GoogleMarkerInstance,
} from '../infrastructure/googleMapsJsLoader';
import { reverseGeocode } from '../infrastructure/marketplaceLocationClient';

interface MapPinPickerProps {
  readonly coordinates: GeoCoordinates;
  readonly onChange: (coords: GeoCoordinates) => void;
  readonly onAddressResolved?: (label: string) => void;
}

export function MapPinPicker({ coordinates, onChange, onAddressResolved }: MapPinPickerProps) {
  const { requestCurrentLocation } = useLocationActions();
  const mapContainerRef = useRef<HTMLDivElement | null>(null);
  const mapRef = useRef<GoogleMapInstance | null>(null);
  const markerRef = useRef<GoogleMarkerInstance | null>(null);
  const onChangeRef = useRef(onChange);
  const onResolvedRef = useRef(onAddressResolved);
  onChangeRef.current = onChange;
  onResolvedRef.current = onAddressResolved;

  const [mapReady, setMapReady] = useState(false);
  const [mapError, setMapError] = useState<string | null>(null);
  const [resolvedLabel, setResolvedLabel] = useState<string | null>(null);

  useEffect(() => {
    if (!isOrderBhojanMapsWebEnabled()) return;
    let cancelled = false;

    void loadGoogleMapsJsApi().then((loaded) => {
      if (cancelled) return;
      const win = window as GoogleMapsWindow;
      if (!loaded || !win.google?.maps || !mapContainerRef.current) {
        setMapError('Interactive map unavailable; use GPS or fine controls below.');
        return;
      }

      const center = { lat: coordinates.lat, lng: coordinates.lng };
      const map = new win.google.maps.Map(mapContainerRef.current, {
        center,
        zoom: 16,
        disableDefaultUI: true,
        zoomControl: true,
        gestureHandling: 'greedy',
      });
      const marker = new win.google.maps.Marker({
        position: center,
        map,
        draggable: true,
        title: 'Delivery location',
      });

      const commitPin = (lat: number, lng: number) => {
        onChangeRef.current({
          ...coordinates,
          lat,
          lng,
          source: 'map_pin',
          capturedAt: new Date().toISOString(),
        });
        void reverseGeocode({ lat, lng })
          .then((res) => {
            if (!cancelled && res.displayLabel) {
              setResolvedLabel(res.displayLabel);
              onResolvedRef.current?.(res.displayLabel);
            }
          })
          .catch(() => {
            // Preserve user pin even if reverse geocode fails
          });
      };

      marker.addListener('dragend', () => {
        const pos = marker.getPosition();
        if (pos) commitPin(pos.lat(), pos.lng());
      });
      map.addListener('click', (e) => {
        if (e.latLng) {
          const pos = { lat: e.latLng.lat(), lng: e.latLng.lng() };
          marker.setPosition(pos);
          commitPin(pos.lat, pos.lng);
        }
      });

      mapRef.current = map;
      markerRef.current = marker;
      setMapReady(true);
    });

    return () => {
      cancelled = true;
    };
  }, []);

  useEffect(() => {
    const pos = { lat: coordinates.lat, lng: coordinates.lng };
    if (mapRef.current && markerRef.current) {
      markerRef.current.setPosition(pos);
      mapRef.current.panTo(pos);
    }
  }, [coordinates.lat, coordinates.lng]);

  const nudge = (deltaLat: number, deltaLng: number) => {
    onChange({
      ...coordinates,
      lat: Math.round((coordinates.lat + deltaLat) * 10000) / 10000,
      lng: Math.round((coordinates.lng + deltaLng) * 10000) / 10000,
      source: 'map_pin',
      capturedAt: new Date().toISOString(),
    });
  };

  return (
    <GlassCard hoverEffect={false} className="!rounded-[1.25rem] !p-4" aria-label="Map pin location">
      <p className="text-base font-bold text-white">Confirm map pin</p>
      <p className="text-xs text-white/60">Drag the pin or tap the map to set your exact delivery spot</p>

      <div className="relative mt-4 h-44 overflow-hidden rounded-[1.25rem] border border-white/10 bg-[linear-gradient(180deg,rgba(255,122,0,0.08),rgba(255,255,255,0.02))]">
        <div ref={mapContainerRef} className="h-full w-full" data-testid="gmaps-pin-canvas" />
        {!mapReady && (
          <div
            className="absolute inset-0 flex flex-col items-center justify-center gap-1.5 px-4 text-center"
            role="img"
            aria-label="Map pin preview"
          >
            <MapPin className="h-8 w-8 text-[#E8720C]" aria-hidden />
            {mapError ? <span className="text-[11px] text-white/65">{mapError}</span> : null}
          </div>
        )}
      </div>

      <p className="mt-3 text-sm text-white/80">
        {coordinates.lat.toFixed(5)}, {coordinates.lng.toFixed(5)}
      </p>
      {resolvedLabel ? <p className="mt-1 text-xs text-[#FF8A2B]">{resolvedLabel}</p> : null}

      <div className="mt-3 grid grid-cols-4 gap-2">
        <SoftButton type="button" tone="secondary" size="compact" onClick={() => nudge(0.001, 0)} aria-label="Move pin north">N</SoftButton>
        <SoftButton type="button" tone="secondary" size="compact" onClick={() => nudge(-0.001, 0)} aria-label="Move pin south">S</SoftButton>
        <SoftButton type="button" tone="secondary" size="compact" onClick={() => nudge(0, -0.001)} aria-label="Move pin west">W</SoftButton>
        <SoftButton type="button" tone="secondary" size="compact" onClick={() => nudge(0, 0.001)} aria-label="Move pin east">E</SoftButton>
      </div>
      <SoftButton type="button" tone="ghost" fullWidth className="mt-3" onClick={() => void requestCurrentLocation()}>
        <LocateFixed className="h-4 w-4" aria-hidden />
        Use GPS for pin
      </SoftButton>
    </GlassCard>
  );
}

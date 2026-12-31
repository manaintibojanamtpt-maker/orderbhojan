/**
 * Lightweight, singleton Google Maps JavaScript API loader for OrderBhojan Web.
 * Loads Maps JS only when enabled & key is configured; fails gracefully without
 * breaking checkout or manual address entry.
 */

export interface GoogleMapsWindow extends Window {
  google?: {
    maps?: {
      Map: new (el: HTMLElement, opts: Record<string, unknown>) => GoogleMapInstance;
      Marker: new (opts: Record<string, unknown>) => GoogleMarkerInstance;
      Polyline: new (opts: Record<string, unknown>) => { setMap: (m: GoogleMapInstance | null) => void };
      Circle: new (opts: Record<string, unknown>) => { setMap: (m: GoogleMapInstance | null) => void };
      LatLngBounds: new () => { extend: (pt: { lat: number; lng: number }) => void };
      geometry?: {
        encoding?: {
          decodePath: (encoded: string) => Array<{ lat: () => number; lng: () => number }>;
        };
      };
    };
  };
}

export interface GoogleMapInstance {
  panTo: (pos: { lat: number; lng: number }) => void;
  setZoom: (zoom: number) => void;
  fitBounds: (bounds: unknown, padding?: number) => void;
  addListener: (event: string, cb: (e: { latLng?: { lat: () => number; lng: () => number } }) => void) => void;
}

export interface GoogleMarkerInstance {
  setPosition: (pos: { lat: number; lng: number }) => void;
  setMap: (map: GoogleMapInstance | null) => void;
  addListener: (event: string, cb: () => void) => void;
  getPosition: () => { lat: () => number; lng: () => number } | null;
}

let loadPromise: Promise<boolean> | null = null;

export function getOrderBhojanMapsWebKey(): string {
  const env = (import.meta as unknown as { env?: Record<string, string | undefined> }).env ?? {};
  return String(env.VITE_GOOGLE_MAPS_WEB_KEY ?? '').trim();
}

export function isOrderBhojanMapsWebEnabled(): boolean {
  const env = (import.meta as unknown as { env?: Record<string, string | undefined> }).env ?? {};
  return String(env.VITE_GOOGLE_MAPS_WEB_ENABLED ?? '').trim().toLowerCase() === 'true' &&
    getOrderBhojanMapsWebKey().length > 0;
}

export function loadGoogleMapsJsApi(): Promise<boolean> {
  if (typeof window === 'undefined' || typeof document === 'undefined') {
    return Promise.resolve(false);
  }
  const win = window as GoogleMapsWindow;
  if (win.google?.maps?.Map) {
    return Promise.resolve(true);
  }
  const apiKey = getOrderBhojanMapsWebKey();
  if (!isOrderBhojanMapsWebEnabled() || !apiKey) {
    return Promise.resolve(false);
  }
  if (loadPromise) {
    return loadPromise;
  }

  loadPromise = new Promise<boolean>((resolve) => {
    const existing = document.querySelector<HTMLScriptElement>('script[data-gmaps-sdk="orderbhojan"]');
    if (existing) {
      existing.addEventListener('load', () => resolve(Boolean(win.google?.maps?.Map)), { once: true });
      existing.addEventListener('error', () => resolve(false), { once: true });
      return;
    }

    const script = document.createElement('script');
    script.dataset.gmapsSdk = 'orderbhojan';
    script.async = true;
    script.defer = true;
    script.src = `https://maps.googleapis.com/maps/api/js?key=${encodeURIComponent(apiKey)}&libraries=geometry&v=weekly`;
    script.onload = () => resolve(Boolean(win.google?.maps?.Map));
    script.onerror = () => {
      loadPromise = null;
      resolve(false);
    };
    document.head.appendChild(script);
  });

  return loadPromise;
}

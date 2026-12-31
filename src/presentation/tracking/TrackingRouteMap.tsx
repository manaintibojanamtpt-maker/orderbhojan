import { useEffect, useRef, useState } from 'react';
import { MapPin, Navigation } from 'lucide-react';
import { GlassCard } from '@bhojan/storefront-design-system/primitives/GlassCard';
import {
  isOrderBhojanMapsWebEnabled,
  loadGoogleMapsJsApi,
  type GoogleMapInstance,
  type GoogleMapsWindow,
} from '@/features/location/infrastructure/googleMapsJsLoader';
import {
  computeDeliveryRoute,
  type RouteResponseDto,
} from '@/features/location/infrastructure/marketplaceLocationClient';

interface TrackingRouteMapProps {
  readonly kitchen?: { readonly lat: number; readonly lng: number; readonly label?: string } | null;
  readonly customer?: { readonly lat: number; readonly lng: number; readonly label?: string } | null;
  readonly rider?: { readonly lat: number; readonly lng: number } | null;
  readonly tenantId?: string;
}

function isValidPair(pt?: { lat?: number; lng?: number } | null): pt is { lat: number; lng: number } {
  return Boolean(
    pt &&
      Number.isFinite(pt.lat) &&
      Number.isFinite(pt.lng) &&
      !(pt.lat === 0 && pt.lng === 0),
  );
}

export function TrackingRouteMap({ kitchen, customer, rider, tenantId }: TrackingRouteMapProps) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const mapRef = useRef<GoogleMapInstance | null>(null);
  const [route, setRoute] = useState<RouteResponseDto | null>(null);
  const [mapReady, setMapReady] = useState(false);

  const validKitchen = isValidPair(kitchen) ? kitchen : null;
  const validCustomer = isValidPair(customer) ? customer : null;
  const validRider = isValidPair(rider) ? rider : null;

  useEffect(() => {
    if (!validKitchen || !validCustomer) return;
    let cancelled = false;
    void computeDeliveryRoute({
      origin: { lat: validKitchen.lat, lng: validKitchen.lng },
      destination: { lat: validCustomer.lat, lng: validCustomer.lng },
      tenantId,
    })
      .then((res) => {
        if (!cancelled) setRoute(res);
      })
      .catch(() => {
        if (!cancelled) setRoute(null);
      });
    return () => {
      cancelled = true;
    };
  }, [validKitchen?.lat, validKitchen?.lng, validCustomer?.lat, validCustomer?.lng, tenantId]);

  useEffect(() => {
    if (!validKitchen && !validCustomer) return;
    if (!isOrderBhojanMapsWebEnabled()) return;
    let cancelled = false;

    void loadGoogleMapsJsApi().then((loaded) => {
      if (cancelled) return;
      const win = window as GoogleMapsWindow;
      if (!loaded || !win.google?.maps || !containerRef.current) return;

      const center = validRider ?? validCustomer ?? validKitchen!;
      const map = new win.google.maps.Map(containerRef.current, {
        center: { lat: center.lat, lng: center.lng },
        zoom: 13,
        disableDefaultUI: true,
        zoomControl: true,
      });
      const bounds = new win.google.maps.LatLngBounds();

      if (validKitchen) {
        new win.google.maps.Marker({
          position: { lat: validKitchen.lat, lng: validKitchen.lng },
          map,
          title: validKitchen.label || 'Kitchen',
        });
        bounds.extend({ lat: validKitchen.lat, lng: validKitchen.lng });
      }
      if (validCustomer) {
        new win.google.maps.Marker({
          position: { lat: validCustomer.lat, lng: validCustomer.lng },
          map,
          title: validCustomer.label || 'Delivery address',
        });
        bounds.extend({ lat: validCustomer.lat, lng: validCustomer.lng });
      }
      if (validRider) {
        new win.google.maps.Marker({
          position: { lat: validRider.lat, lng: validRider.lng },
          map,
          title: 'Delivery rider (live GPS)',
        });
        bounds.extend({ lat: validRider.lat, lng: validRider.lng });
      }

      if (route?.encodedPolyline && win.google.maps.geometry?.encoding) {
        const path = win.google.maps.geometry.encoding.decodePath(route.encodedPolyline);
        new win.google.maps.Polyline({
          path,
          geodesic: true,
          strokeColor: '#E8720C',
          strokeOpacity: 0.95,
          strokeWeight: 4,
          map,
        });
      }

      if (validKitchen && validCustomer) {
        map.fitBounds(bounds, 40);
      }
      mapRef.current = map;
      setMapReady(true);
    });

    return () => {
      cancelled = true;
    };
  }, [validKitchen, validCustomer, validRider, route?.encodedPolyline]);

  if (!validKitchen && !validCustomer) {
    return null;
  }

  return (
    <GlassCard hoverEffect={false} className="!rounded-[1.25rem] !p-4">
      <div className="flex items-center justify-between gap-2">
        <div className="flex items-center gap-2">
          <Navigation className="h-4 w-4 text-[#E8720C]" aria-hidden />
          <p className="text-sm font-bold text-white">Live Route & Delivery Map</p>
        </div>
        {route?.authoritativeRoad && route.roadDistanceKm != null ? (
          <span className="text-xs font-medium text-[#FF8A2B]">
            {route.roadDistanceKm} km · {route.durationMinutes ?? '—'} min
          </span>
        ) : route ? (
          <span className="text-xs text-white/60">
            ~{route.straightLineDistanceKm} km (estimated)
          </span>
        ) : null}
      </div>

      <div className="relative mt-3 h-44 overflow-hidden rounded-xl border border-white/10 bg-white/[0.03]">
        <div ref={containerRef} className="h-full w-full" />
        {!mapReady && (
          <div className="absolute inset-0 flex flex-col items-center justify-center gap-1 px-4 text-center">
            <MapPin className="h-6 w-6 text-[#E8720C]" aria-hidden />
            <p className="text-xs text-white/65">
              {validRider
                ? `Rider GPS active (${validRider.lat.toFixed(4)}, ${validRider.lng.toFixed(4)})`
                : 'Route map will appear when Google Maps Web is enabled'}
            </p>
          </div>
        )}
      </div>
    </GlassCard>
  );
}

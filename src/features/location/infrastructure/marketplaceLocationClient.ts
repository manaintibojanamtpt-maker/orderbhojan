import { getMarketplaceApiClient } from '@/marketplace-api';
import type {
  DeliveryZoneResult,
  DistanceResult,
  PincodeValidationResult,
  ReverseGeocodeResult,
  ServiceabilityResult,
} from '@/types/marketplace-location';

export async function reverseGeocode(params: {
  lat: number;
  lng: number;
  language?: string;
}): Promise<ReverseGeocodeResult> {
  const client = getMarketplaceApiClient();
  return client.locationReverseGeocode(params);
}

export async function validatePincode(params: {
  pincode: string;
  stateCode?: string;
}): Promise<PincodeValidationResult> {
  const client = getMarketplaceApiClient();
  return client.locationValidatePincode(params);
}

export async function checkServiceability(body: {
  lat: number;
  lng: number;
  restaurantId?: string;
  contextToken?: string;
  orderType?: 'delivery' | 'pickup';
}): Promise<ServiceabilityResult> {
  const client = getMarketplaceApiClient();
  return client.locationServiceability(body);
}

export async function checkDeliveryZone(body: {
  lat: number;
  lng: number;
  restaurantId?: string;
}): Promise<DeliveryZoneResult> {
  const client = getMarketplaceApiClient();
  return client.locationDeliveryZone(body);
}

export async function calculateDistance(body: {
  origin: { lat: number; lng: number };
  destination: { lat: number; lng: number };
}): Promise<DistanceResult> {
  const client = getMarketplaceApiClient();
  return client.locationDistance(body);
}

export interface AutocompletePredictionDto {
  readonly placeId: string;
  readonly primaryText: string;
  readonly secondaryText: string;
  readonly fullText: string;
  readonly types: readonly string[];
}

export interface NormalizedLocationResponseDto {
  readonly placeId: string | null;
  readonly formattedAddress: string;
  readonly coordinates: { readonly lat: number; readonly lng: number };
  readonly addressComponents: {
    readonly flat: string;
    readonly building: string;
    readonly street: string;
    readonly area: string;
    readonly landmark: string;
    readonly city: string;
    readonly district: string;
    readonly state: string;
    readonly pincode: string;
    readonly country: string;
  };
  readonly source: 'google_maps' | 'nominatim' | 'gps' | 'map_pin' | 'manual';
}

export interface RouteResponseDto {
  readonly provider: 'google_routes' | 'haversine_fallback';
  readonly calculationMethod: 'google_routes' | 'haversine_estimate';
  readonly authoritativeRoad: boolean;
  readonly roadDistanceKm: number | null;
  readonly straightLineDistanceKm: number;
  readonly durationMinutes: number | null;
  readonly encodedPolyline: string | null;
}

function getLocationApiBase(): string {
  const env = (import.meta as unknown as { env?: Record<string, string | undefined> }).env ?? {};
  return String(env.VITE_API_BASE_URL ?? '').replace(/\/$/, '');
}

export async function autocompleteLocation(params: {
  query: string;
  sessionToken?: string;
  lat?: number;
  lng?: number;
}): Promise<{ provider: string; predictions: AutocompletePredictionDto[] }> {
  const qs = new URLSearchParams({ q: params.query });
  if (params.sessionToken) qs.set('sessionToken', params.sessionToken);
  if (params.lat !== undefined && params.lng !== undefined) {
    qs.set('lat', String(params.lat));
    qs.set('lng', String(params.lng));
  }
  const res = await fetch(`${getLocationApiBase()}/api/location/autocomplete?${qs.toString()}`);
  const json = (await res.json()) as { ok?: boolean; value?: { provider: string; predictions: AutocompletePredictionDto[] } };
  if (!res.ok || !json.ok || !json.value) {
    throw new Error('Autocomplete unavailable');
  }
  return json.value;
}

export async function fetchPlaceDetails(params: {
  placeId: string;
  sessionToken?: string;
}): Promise<NormalizedLocationResponseDto> {
  const qs = new URLSearchParams({ placeId: params.placeId });
  if (params.sessionToken) qs.set('sessionToken', params.sessionToken);
  const res = await fetch(`${getLocationApiBase()}/api/location/place-details?${qs.toString()}`);
  const json = (await res.json()) as { ok?: boolean; value?: NormalizedLocationResponseDto };
  if (!res.ok || !json.ok || !json.value) {
    throw new Error('Place details unavailable');
  }
  return json.value;
}

export async function computeDeliveryRoute(params: {
  origin: { lat: number; lng: number };
  destination: { lat: number; lng: number };
  tenantId?: string;
}): Promise<RouteResponseDto> {
  const res = await fetch(`${getLocationApiBase()}/api/location/route`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ ...params, travelMode: 'TWO_WHEELER', trafficAware: true }),
  });
  const json = (await res.json()) as { ok?: boolean; value?: RouteResponseDto };
  if (!res.ok || !json.ok || !json.value) {
    throw new Error('Route calculation unavailable');
  }
  return json.value;
}

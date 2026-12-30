export const TRACKING_STEPS = [
  { id: 'PLACED', label: 'Order placed', message: 'We received your order' },
  {
    id: 'PAYMENT_VERIFICATION',
    label: 'Payment verification',
    message: 'Kitchen is verifying your UPI payment',
  },
  { id: 'ACCEPTED', label: 'Restaurant accepted', message: 'Kitchen confirmed your order · 20 min prep standard' },
  { id: 'PREPARING', label: 'Preparing your meal', message: 'Chef is preparing your fresh meal (~20 min prep)' },
  { id: 'OUT_FOR_DELIVERY', label: 'Out for delivery', message: 'Your order is on the way' },
  { id: 'DELIVERED', label: 'Delivered', message: 'Enjoy your meal' },
] as const;

export type TrackingStepId = (typeof TRACKING_STEPS)[number]['id'];

export function normalizeTrackingStatus(status: string): TrackingStepId | 'CANCELLED' | 'REJECTED' {
  const upper = status.trim().toUpperCase();
  if (['CANCELLED', 'CANCELED', 'REJECTED', 'EXPIRED', 'ACCEPTANCE_EXPIRED', 'FAILED_DELIVERY'].includes(upper)) return 'CANCELLED';
  if (upper === 'PAYMENT_VERIFICATION') return 'PAYMENT_VERIFICATION';
  if (['PENDING', 'CREATED', 'PLACED', 'PENDING_PAYMENT', 'AWAITING_RESTAURANT_CONFIRMATION'].includes(upper)) return 'PLACED';
  if (['ACCEPTED', 'CONFIRMED', 'QUEUED_FOR_PREPARATION'].includes(upper)) return 'ACCEPTED';
  if (['PREPARING', 'PREPARATION_DELAYED', 'READY', 'READY_FOR_PICKUP'].includes(upper)) return 'PREPARING';
  if (['OUT_FOR_DELIVERY', 'DISPATCHED', 'PICKED_UP', 'IN_TRANSIT', 'COURIER_BOOKED', 'RIDER_ASSIGNED', 'RIDER_ARRIVING', 'RIDER_ARRIVED'].includes(upper)) {
    return 'OUT_FOR_DELIVERY';
  }
  if (upper === 'DELIVERED' || upper === 'COMPLETED') return 'DELIVERED';
  return 'PLACED';
}

export function trackingStepIndex(status: string): number {
  const normalized = normalizeTrackingStatus(status);
  if (normalized === 'CANCELLED' || normalized === 'REJECTED') return -1;
  return TRACKING_STEPS.findIndex((step) => step.id === normalized);
}

export function trackingStepLabel(status: string): string {
  const normalized = normalizeTrackingStatus(status);
  if (normalized === 'CANCELLED' || normalized === 'REJECTED') return 'Cancelled';
  return TRACKING_STEPS.find((step) => step.id === normalized)?.label ?? status;
}

import type { OrderTrackingResponse } from '@/types/marketplace';
import type {
  TrackingDeliveryViewModel,
  TrackingHeroViewModel,
  TrackingInvoiceViewModel,
  TrackingTimelineIcon,
  TrackingTimelineStepState,
  TrackingTimelineStepViewModel,
} from '@bhojan/storefront-design-system/orders/tracking';
import {
  TRACKING_STEPS,
  normalizeTrackingStatus,
  trackingStepIndex,
  trackingStepLabel,
} from '@/features/tracking/utils/trackingSteps';
import {
  resolveIllustrationStage,
  computeInvoiceGrandTotal,
  resolveInvoicePaymentPresentation,
} from '@bhojan/storefront-design-system/orders/tracking';

function formatTimelineAt(iso: string): string {
  try {
    return new Intl.DateTimeFormat(undefined, {
      dateStyle: 'medium',
      timeStyle: 'short',
    }).format(new Date(iso));
  } catch {
    return iso;
  }
}

function stepIcon(stepId: string): TrackingTimelineIcon {
  const normalized = stepId.toUpperCase();
  if (normalized === 'DELIVERED') return 'delivered';
  if (normalized === 'OUT_FOR_DELIVERY') return 'delivery';
  if (normalized === 'PREPARING') return 'preparing';
  if (normalized === 'ACCEPTED') return 'accepted';
  if (normalized === 'PAYMENT_VERIFICATION') return 'placed';
  return 'placed';
}

function eventTimeForStep(stepId: string, tracking: OrderTrackingResponse): string | undefined {
  const match = [...tracking.timeline]
    .reverse()
    .find((entry) => normalizeTrackingStatus(entry.status) === stepId);
  return match?.at;
}

export function mapTrackingTimelineSteps(tracking: OrderTrackingResponse): {
  steps: TrackingTimelineStepViewModel[];
  cancelled: boolean;
} {
  const normalized = normalizeTrackingStatus(tracking.status);
  if (normalized === 'CANCELLED') {
    return { steps: [], cancelled: true };
  }

  const currentIndex = trackingStepIndex(tracking.status);
  const timelineEntries = Array.isArray(tracking.timeline) ? tracking.timeline : [];
  const findExactEvent = (codes: readonly string[]) =>
    [...timelineEntries].reverse().find((e) => codes.includes(String(e.status || '').trim().toUpperCase()));

  const steps: TrackingTimelineStepViewModel[] = [];
  for (let index = 0; index < TRACKING_STEPS.length; index++) {
    const step = TRACKING_STEPS[index];
    const isDone = currentIndex > index;
    const isActive = currentIndex === index;
    const timestamp = eventTimeForStep(step.id, tracking);
    const state: TrackingTimelineStepState = isActive ? 'active' : isDone ? 'done' : 'pending';

    steps.push({
      id: step.id,
      label: step.label,
      message: isActive || isDone ? step.message : undefined,
      timestampLabel: timestamp ? formatTimelineAt(timestamp) : undefined,
      state,
      icon: stepIcon(step.id),
    });

    if (step.id === 'PREPARING') {
      const readyEvt = findExactEvent(['READY', 'READY_FOR_PICKUP']);
      if (readyEvt) {
        steps.push({
          id: 'READY_FOR_PICKUP',
          label: 'Ready for pickup',
          message: 'Your meal is packed and ready for pickup',
          timestampLabel: readyEvt.at ? formatTimelineAt(readyEvt.at) : undefined,
          state: currentIndex > index ? 'done' : 'active',
          icon: 'preparing',
        });
      }
      const assignedEvt = findExactEvent(['RIDER_ASSIGNED', 'ALLOTTED', 'ALLOTED']);
      if (assignedEvt) {
        steps.push({
          id: 'RIDER_ASSIGNED',
          label: 'Delivery partner assigned',
          message: tracking.delivery?.partner ? `${tracking.delivery.partner} assigned` : 'Delivery partner assigned',
          timestampLabel: assignedEvt.at ? formatTimelineAt(assignedEvt.at) : undefined,
          state: currentIndex > index ? 'done' : 'active',
          icon: 'delivery',
        });
      }
      const arrivedEvt = findExactEvent(['RIDER_ARRIVED', 'ARRIVED']);
      if (arrivedEvt) {
        steps.push({
          id: 'RIDER_ARRIVED',
          label: 'Rider arrived at restaurant',
          message: 'Rider is collecting your order',
          timestampLabel: arrivedEvt.at ? formatTimelineAt(arrivedEvt.at) : undefined,
          state: currentIndex > index ? 'done' : 'active',
          icon: 'delivery',
        });
      }
    }
  }

  return { steps, cancelled: false };
}

export function mapTrackingHero(
  tracking: OrderTrackingResponse,
  options: { etaLabel: string | null; liveActive: boolean; scheduledForLabel?: string | null },
): TrackingHeroViewModel {
  const phase = normalizeTrackingStatus(tracking.status);
  const illustrationStage = resolveIllustrationStage(tracking.status);
  const isTerminal = phase === 'DELIVERED' || phase === 'CANCELLED';
  const isPrepPhase = phase === 'ACCEPTED' || phase === 'PREPARING';
  const isScheduled =
    tracking.deliveryType === 'scheduled' ||
    Boolean(tracking.scheduledFor) ||
    Boolean(options.scheduledForLabel);

  const showEta = !isScheduled && Boolean(options.etaLabel) && !isTerminal;

  const statusLabel =
    illustrationStage === 'out_for_delivery'
      ? 'Your food is on the way!'
      : trackingStepLabel(tracking.status);
  const supportingText =
    illustrationStage === 'out_for_delivery'
      ? 'Our delivery partner is bringing your order to you.'
      : illustrationStage === 'preparing'
        ? 'Chef is preparing your fresh meal in the kitchen.'
        : illustrationStage === 'accepted'
          ? 'The restaurant confirmed your order and queued it for cooking.'
          : illustrationStage === 'delivered'
            ? 'Your meal has been delivered. Enjoy!'
            : illustrationStage === 'cancelled'
              ? 'This order was cancelled or could not be completed.'
              : illustrationStage === 'payment_pending'
                ? 'Awaiting payment verification before kitchen confirmation.'
                : 'Sent to the restaurant for confirmation.';

  const progressByStage: Record<string, number> = {
    placed: 16,
    payment_pending: 25,
    accepted: 42,
    preparing: 62,
    out_for_delivery: 84,
    delivered: 100,
    cancelled: 100,
  };

  const deliveryPartnerLabel =
    illustrationStage === 'out_for_delivery' && tracking.delivery?.partner
      ? tracking.delivery.partner
      : undefined;
  const riderSummary =
    illustrationStage === 'out_for_delivery' && tracking.delivery?.riderName
      ? tracking.delivery.riderName
      : undefined;

  return {
    statusLabel,
    supportingText,
    illustrationStage,
    kitchenName: tracking.restaurant?.displayName,
    orderNumberLabel: `Order #${tracking.orderNumber}`,
    etaLabel: showEta ? (options.etaLabel ?? undefined) : undefined,
    scheduledForLabel: isScheduled ? (options.scheduledForLabel ?? undefined) : undefined,
    prepBadgeLabel: isPrepPhase ? 'Kitchen preparing your order' : undefined,
    deliveryPartnerLabel,
    riderSummary,
    progressPercent: progressByStage[illustrationStage] ?? 20,
    liveLabel: options.liveActive ? 'Updating live…' : 'Live updates every 5s',
    liveActive: options.liveActive,
    showLive: !isTerminal,
  };
}

export function mapTrackingDelivery(
  delivery: NonNullable<OrderTrackingResponse['delivery']>,
): TrackingDeliveryViewModel {
  return {
    partner: delivery.partner,
    riderName: delivery.riderName,
    riderPhone: delivery.riderPhone,
    trackingUrl: delivery.trackingUrl,
    trackButtonLabel: `Track live on ${delivery.partner ?? 'partner app'}`,
  };
}

function formatMoney(value: number): string {
  return `₹${Math.round(value)}`;
}

export function mapTrackingInvoice(invoice: NonNullable<OrderTrackingResponse['invoice']>): TrackingInvoiceViewModel {
  const created = new Date(invoice.createdAt).toLocaleString('en-IN', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
  const payment = resolveInvoicePaymentPresentation({
    paymentStatus: invoice.paymentStatus,
    paymentMethod: invoice.paymentMethod,
    codCollected: true,
  });
  const gstPercent = invoice.gstPercent ?? 0;
  const grandTotal = computeInvoiceGrandTotal({
    subtotal: invoice.subtotal,
    gstAmount: invoice.gstAmount,
    packingFee: invoice.packingFee,
    deliveryFee: invoice.deliveryFee,
    discountAmount: invoice.discountAmount,
    grandTotal: invoice.grandTotal,
  });

  const totals = [
    { label: 'Subtotal', amountLabel: formatMoney(invoice.subtotal) },
    ...(invoice.discountAmount && invoice.discountAmount > 0
      ? [{ label: 'Discount', amountLabel: `−${formatMoney(invoice.discountAmount)}` }]
      : []),
    ...(invoice.gstAmount > 0
      ? [{ label: gstPercent > 0 ? `GST (${gstPercent}%)` : 'GST', amountLabel: formatMoney(invoice.gstAmount) }]
      : []),
    ...(invoice.packingFee > 0 ? [{ label: 'Packaging', amountLabel: formatMoney(invoice.packingFee) }] : []),
    ...(invoice.deliveryFee > 0 ? [{ label: 'Delivery', amountLabel: formatMoney(invoice.deliveryFee) }] : []),
    {
      label: payment.totalLabel,
      amountLabel: formatMoney(grandTotal),
      emphasis: true,
    },
  ];

  return {
    kitchenName: invoice.kitchenName,
    orderNumberLabel: `Digital invoice • Order #${invoice.orderNumber}`,
    customerName: invoice.customerName ?? 'Customer',
    createdLabel: `Date: ${created}`,
    paymentBadgeLabel: payment.badgeLabel,
    paymentBadgeTone: payment.badgeTone,
    phoneLabel: invoice.phone ? `Phone: ${invoice.phone}` : undefined,
    addressLabel: invoice.address ? `Delivery address: ${invoice.address}` : undefined,
    paymentMethodLabel: invoice.paymentMethod
      ? `Payment method: ${invoice.paymentMethod.toUpperCase() === 'RAZORPAY' ? 'Online (Razorpay)' : invoice.paymentMethod.toUpperCase()}`
      : undefined,
    items: invoice.items.map((item) => ({
      id: `${item.itemId}-${item.name}`,
      name: item.name,
      quantityLabel: String(item.quantity),
      rateLabel: formatMoney(item.unitPrice),
      totalLabel: formatMoney(item.unitPrice * item.quantity),
    })),
    totals,
    footerNote: `Thank you for ordering from ${invoice.kitchenName}. This is a computer-generated invoice.`,
  };
}

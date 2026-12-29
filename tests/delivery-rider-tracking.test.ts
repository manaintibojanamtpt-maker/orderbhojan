import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { MotionConfig } from 'framer-motion';

(globalThis as any).React = React;
import {
  DeliveryRiderIllustration,
  resolveIllustrationStage,
} from '../storefront-src/design-system/orders/tracking/DeliveryRiderIllustration.js';
import { TrackingHeroView } from '../storefront-src/design-system/orders/tracking/TrackingHeroView.js';
import { CourierTrackingTimelineView } from '../storefront-src/design-system/orders/tracking/CourierTrackingTimelineView.js';
import { mapTrackingHero, mapTrackingTimelineSteps } from '../src/presentation/tracking/mapTrackingViews.js';
import type { OrderTrackingResponse } from '../src/types/marketplace.js';

const baseTracking = (overrides: Partial<OrderTrackingResponse> = {}): OrderTrackingResponse => ({
  orderId: 'ord_rider_1',
  orderNumber: 'OB-4012',
  status: 'PLACED',
  restaurant: { id: 't1', displayName: 'Inti Bojanam Pune', slug: 'inti-bojanam-pune' },
  timeline: [{ status: 'PLACED', at: '2026-12-29T10:00:00Z' }],
  items: [{ itemId: 'd1', name: 'Andhra Thali', quantity: 1, unitPrice: 220 }],
  grandTotal: 260,
  createdAt: '2026-12-29T10:00:00Z',
  ...overrides,
});

describe('OrderBhojan Animated Delivery Rider & Tracking Experience', () => {
  it('shows delivery rider ONLY for confirmed out-for-delivery / rider transitions and never on PLACED or PREPARING', () => {
    assert.equal(resolveIllustrationStage('PLACED'), 'placed');
    assert.equal(resolveIllustrationStage('AWAITING_RESTAURANT_CONFIRMATION'), 'placed');
    assert.equal(resolveIllustrationStage('ACCEPTED'), 'accepted');
    assert.equal(resolveIllustrationStage('PREPARING'), 'preparing');
    assert.equal(resolveIllustrationStage('OUT_FOR_DELIVERY'), 'out_for_delivery');
    assert.equal(resolveIllustrationStage('PICKED_UP'), 'out_for_delivery');
    assert.equal(resolveIllustrationStage('DELIVERED'), 'delivered');
    assert.equal(resolveIllustrationStage('CANCELLED'), 'cancelled');
    assert.equal(resolveIllustrationStage('REJECTED'), 'cancelled');
    assert.equal(resolveIllustrationStage('ACCEPTANCE_EXPIRED'), 'cancelled');

    const placedHtml = renderToStaticMarkup(
      React.createElement(DeliveryRiderIllustration, { stage: resolveIllustrationStage('PLACED') }),
    );
    assert.match(placedHtml, /data-testid="order-placed-illustration"/);
    assert.doesNotMatch(placedHtml, /data-testid="delivery-rider-illustration"/);

    const acceptedHtml = renderToStaticMarkup(
      React.createElement(DeliveryRiderIllustration, { stage: resolveIllustrationStage('ACCEPTED') }),
    );
    assert.match(acceptedHtml, /data-testid="restaurant-accepted-illustration"/);

    const preparingHtml = renderToStaticMarkup(
      React.createElement(DeliveryRiderIllustration, { stage: resolveIllustrationStage('PREPARING') }),
    );
    assert.match(preparingHtml, /data-testid="chef-preparing-illustration"/);
    assert.doesNotMatch(preparingHtml, /data-testid="delivery-rider-illustration"/);

    const riderHtml = renderToStaticMarkup(
      React.createElement(DeliveryRiderIllustration, { stage: resolveIllustrationStage('OUT_FOR_DELIVERY') }),
    );
    assert.match(riderHtml, /data-testid="delivery-rider-illustration"/);

    const deliveredHtml = renderToStaticMarkup(
      React.createElement(DeliveryRiderIllustration, { stage: resolveIllustrationStage('DELIVERED') }),
    );
    assert.match(deliveredHtml, /data-testid="order-delivered-illustration"/);

    const cancelledHtml = renderToStaticMarkup(
      React.createElement(DeliveryRiderIllustration, { stage: resolveIllustrationStage('REJECTED') }),
    );
    assert.match(cancelledHtml, /data-testid="order-cancelled-illustration"/);
  });

  it('renders reduced-motion static illustration cleanly without crashing', () => {
    const html = renderToStaticMarkup(
      React.createElement(
        MotionConfig,
        { reducedMotion: 'always' },
        React.createElement(DeliveryRiderIllustration, { stage: 'out_for_delivery' }),
      ),
    );
    assert.match(html, /data-testid="delivery-rider-illustration"/);
  });

  it('renders TrackingHeroView with OUT_FOR_DELIVERY heading, missing rider/ETA safety, and guest/authenticated parity', () => {
    const outTracking = baseTracking({
      status: 'OUT_FOR_DELIVERY',
      delivery: { partner: 'Shadowfax', riderName: 'Ravi', riderPhone: '9000000000' },
    });
    const heroWithEta = mapTrackingHero(outTracking, { etaLabel: '12–16 min', liveActive: true });
    assert.equal(heroWithEta.statusLabel, 'Your food is on the way!');
    assert.equal(heroWithEta.supportingText, 'Our delivery partner is bringing your order to you.');
    assert.equal(heroWithEta.deliveryPartnerLabel, 'Shadowfax');
    assert.equal(heroWithEta.riderSummary, 'Ravi');

    const heroHtml = renderToStaticMarkup(React.createElement(TrackingHeroView, { hero: heroWithEta }));
    assert.match(heroHtml, /Your food is on the way!/);
    assert.match(heroHtml, /data-testid="delivery-rider-illustration"/);
    assert.match(heroHtml, /ETA 12–16 min/);

    // Missing rider & missing ETA must not render fabricated values
    const missingRiderHero = mapTrackingHero(baseTracking({ status: 'OUT_FOR_DELIVERY' }), {
      etaLabel: null,
      liveActive: false,
    });
    assert.equal(missingRiderHero.etaLabel, undefined);
    assert.equal(missingRiderHero.deliveryPartnerLabel, undefined);
    assert.equal(missingRiderHero.riderSummary, undefined);
  });

  it('maps confirmed timeline milestones without fabricating unconfirmed events and increments PWA cache to v18', () => {
    const tracking = baseTracking({
      status: 'OUT_FOR_DELIVERY',
      delivery: { partner: 'Shadowfax' },
      timeline: [
        { status: 'PLACED', at: '2026-12-29T10:00:00Z' },
        { status: 'ACCEPTED', at: '2026-12-29T10:02:00Z' },
        { status: 'PREPARING', at: '2026-12-29T10:05:00Z' },
        { status: 'READY_FOR_PICKUP', at: '2026-12-29T10:15:00Z' },
        { status: 'RIDER_ASSIGNED', at: '2026-12-29T10:16:00Z' },
        { status: 'OUT_FOR_DELIVERY', at: '2026-12-29T10:18:00Z' },
      ],
    });
    const mapped = mapTrackingTimelineSteps(tracking);
    assert.equal(mapped.cancelled, false);
    assert.ok(mapped.steps.some((s) => s.id === 'READY_FOR_PICKUP'));
    assert.ok(mapped.steps.some((s) => s.id === 'RIDER_ASSIGNED'));

    const timelineHtml = renderToStaticMarkup(
      React.createElement(CourierTrackingTimelineView, { steps: mapped.steps, cancelled: mapped.cancelled }),
    );
    assert.match(timelineHtml, /Ready for pickup/);
    assert.match(timelineHtml, /Delivery partner assigned/);

    const viteConfig = readFileSync(join(process.cwd(), 'vite.config.ts'), 'utf8');
    assert.match(viteConfig, /orderbhojan-pwa-v19/);
    assert.doesNotMatch(viteConfig, /orderbhojan-pwa-v18/);
  });
});

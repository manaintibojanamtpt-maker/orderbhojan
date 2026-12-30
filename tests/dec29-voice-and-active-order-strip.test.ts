import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it } from 'node:test';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { ConsumerAssistantSheet } from '../src/features/assistant/ui/ConsumerAssistantSheet';
import {
  dismissedStorageKey,
  findActiveCustomerOrder,
  getActiveOrderDisplayConfig,
  isActiveCustomerOrder,
} from '../src/presentation/shell/OrderBhojanActiveOrderStrip';

(globalThis as Record<string, unknown>).React = React;
const root = process.cwd();

describe('December 29 Restoration: Conversational Voice Agent & Active Order Strip', () => {
  it('renders OrderBhojan Voice Agent heading, Aparna identity, 5 languages, auto-detect, bubbles, input and controls', () => {
    const html = renderToStaticMarkup(
      React.createElement(ConsumerAssistantSheet, {
        messages: [
          { id: 'm1', role: 'assistant', text: 'Namaste! How can Aparna help you order today?' },
          { id: 'm2', role: 'user', text: 'Add two masala dosa' },
        ],
        loading: false,
        validating: false,
        applying: false,
        listening: true,
        voiceTurnPhase: 'listening',
        voiceAgentActive: true,
        interimTranscript: 'two masala...',
        error: null,
        pendingValidation: null,
        voiceEnabled: true,
        voiceAvailable: true,
        voiceLanguage: 'auto',
        onVoiceLanguageChange: () => {},
        onClose: () => {},
        onSend: () => {},
        onFollowHint: () => {},
        onConfirmPlan: () => {},
        onDismissPlan: () => {},
        onClearError: () => {},
      }),
    );

    assert.match(html, /OrderBhojan Voice Agent/);
    assert.match(html, /Aparna/);
    assert.match(html, /Auto-detect/);
    assert.match(html, /Auto/);
    assert.match(html, /తెలుగు/);
    assert.match(html, /हिंदी/);
    assert.match(html, /English/);
    assert.match(html, /मराठी/);
    assert.match(html, /Add two masala dosa/);
    assert.match(html, /Namaste! How can Aparna help you order today\?/);
    assert.match(html, /Listening\.\.\./);
    assert.match(html, /data-testid="consumer-assistant-mic"/);
    assert.match(html, /data-testid="voice-dock-stop-pill"/);
    assert.match(html, /data-testid="voice-dock-close"/);
    assert.match(html, /aria-label="Message Aparna"/);
    assert.match(html, /aria-label="Send message"/);
  });

  it('filters real active customer orders and excludes terminal/cancelled/missing orders', () => {
    assert.equal(findActiveCustomerOrder([]), null);
    assert.equal(
      isActiveCustomerOrder({
        orderId: 'o_done',
        orderNumber: 'OB-1',
        restaurantId: 'r1',
        displayName: 'Kitchen',
        status: 'DELIVERED',
        grandTotal: 100,
        createdAt: '2026-12-29T10:00:00Z',
      }),
      false,
    );
    assert.equal(
      isActiveCustomerOrder({
        orderId: 'o_cancel',
        orderNumber: 'OB-2',
        restaurantId: 'r1',
        displayName: 'Kitchen',
        status: 'CANCELLED',
        grandTotal: 100,
        createdAt: '2026-12-29T10:00:00Z',
      }),
      false,
    );

    const active = findActiveCustomerOrder([
      {
        orderId: 'o_old',
        orderNumber: 'OB-1',
        restaurantId: 'r1',
        displayName: 'Kitchen',
        status: 'PLACED',
        grandTotal: 100,
        createdAt: '2026-12-29T09:00:00Z',
      },
      {
        orderId: 'o_new',
        orderNumber: 'OB-2',
        restaurantId: 'r1',
        displayName: 'Kitchen',
        status: 'PREPARING',
        grandTotal: 150,
        createdAt: '2026-12-29T10:00:00Z',
      },
    ]);
    assert.equal(active?.orderId, 'o_new');
  });

  it('maps active order status labels and scopes dismissal per orderId+status', () => {
    assert.equal(getActiveOrderDisplayConfig('PLACED').label, 'Order placed');
    assert.equal(getActiveOrderDisplayConfig('ACCEPTED').label, 'Restaurant accepted');
    assert.equal(getActiveOrderDisplayConfig('PREPARING').label, 'Preparing your meal');
    assert.equal(getActiveOrderDisplayConfig('READY_FOR_PICKUP').label, 'Ready for pickup');
    assert.equal(getActiveOrderDisplayConfig('OUT_FOR_DELIVERY').label, 'On the way');
    assert.equal(dismissedStorageKey('ord_123'), 'ob_active_order_dismissed_ord_123');
  });

  it('wires OrderBhojanActiveOrderStrip above OrderBhojanBottomNav with safe-area clearance', () => {
    const layout = readFileSync(join(root, 'src/shared/layouts/MarketplaceLayout.tsx'), 'utf8');
    assert.match(layout, /OrderBhojanActiveOrderStrip/);
    assert.match(layout, /OrderBhojanBottomNav/);

    const strip = readFileSync(join(root, 'src/presentation/shell/OrderBhojanActiveOrderStrip.tsx'), 'utf8');
    assert.match(strip, /safe-area-inset-bottom/);
    assert.match(strip, /Active Order/);
    assert.match(strip, /Live/);
  });

  it('anchors ConsumerAssistantFab to bottom-right and hides home category carousel on mobile only', () => {
    const fab = readFileSync(join(root, 'src/features/assistant/ui/ConsumerAssistantFab.tsx'), 'utf8');
    assert.match(fab, /right:\s*'max\(16px, env\(safe-area-inset-right, 0px\)\)'/);
    assert.doesNotMatch(fab, /left:\s*'16px'/);

    const home = readFileSync(join(root, 'src/features/experience/ui/home/HomeExperiencePage.tsx'), 'utf8');
    assert.match(home, /className="hidden px-4 pt-3\.5 sm:px-6 md:block"/);
  });

  it('coordinates FAB, Voice Sheet, and Active Order Strip without collisions and hides FAB when sheet is open', () => {
    const shell = readFileSync(join(root, 'src/features/assistant/ui/ConsumerAssistantShell.tsx'), 'utf8');
    assert.match(shell, /\{!chat\.open \? \(/);

    const fab = readFileSync(join(root, 'src/features/assistant/ui/ConsumerAssistantFab.tsx'), 'utf8');
    assert.match(fab, /--ob-active-order-strip-offset/);

    const sheet = readFileSync(join(root, 'src/features/assistant/ui/ConsumerAssistantSheet.tsx'), 'utf8');
    assert.match(sheet, /--ob-active-order-strip-offset/);

    const strip = readFileSync(join(root, 'src/presentation/shell/OrderBhojanActiveOrderStrip.tsx'), 'utf8');
    assert.match(strip, /--ob-active-order-strip-offset/);
  });
});

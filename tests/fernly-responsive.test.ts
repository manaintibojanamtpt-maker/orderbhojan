import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const rootDir = path.resolve(import.meta.dirname, '..');
const read = (rel: string) => fs.readFileSync(path.join(rootDir, rel), 'utf8');

test('storefront-src/index.html enables viewport-fit=cover without disabling user zoom', () => {
  const html = read('storefront-src/index.html');
  assert.match(html, /viewport-fit=cover/);
  assert.doesNotMatch(html, /user-scalable\s*=\s*no/i);
  assert.doesNotMatch(html, /maximum-scale\s*=\s*1(\.0)?\b/i);
});

test('storefront-src/index.css avoids 100vw on html and #root', () => {
  const css = read('storefront-src/index.css');
  assert.doesNotMatch(css, /width:\s*100vw/);
});

test('FernlyAppShell is edge-to-edge, safe-area aware, and clamps chart tooltips', () => {
  const shell = read('storefront-src/components/ui/fernly-shell.tsx');
  assert.doesNotMatch(shell, /max-w-\[100rem\]/);
  assert.match(shell, /--fy-safe-top:env\(safe-area-inset-top,0px\)/);
  assert.match(shell, /--fy-safe-bottom:env\(safe-area-inset-bottom,0px\)/);
  assert.match(shell, /\.fy-app-viewport/);
  assert.match(shell, /\.fy-metric-grid/);
  assert.match(shell, /document\.body\.style\.overflow\s*=\s*"hidden"/);
  assert.match(shell, /Math\.max\(8,\s*Math\.min\(rawX,/);
});

test('Owner, SuperAdmin, SystemHealth, Admin, Delivery, and POS wrappers remove rigid max-w caps', () => {
  const fullWidthFiles = [
    'storefront-src/components/owner/OwnerLayout.tsx',
    'storefront-src/pages/BhojanOSSuperAdmin.tsx',
    'storefront-src/pages/SystemHealth.tsx',
    'storefront-src/pages/AdminPanel.tsx',
    'storefront-src/pages/owner/DeliveryIntelligence.tsx',
    'storefront-src/pages/owner/ForecastDashboard.tsx',
    'src/features/pos/ui/EodReconciliationScreen.tsx',
    'src/features/pos/ui/MenuStockScreen.tsx',
    'src/features/pos/ui/OwnerIntelligenceScreen.tsx',
  ];

  for (const file of fullWidthFiles) {
    const src = read(file);
    assert.ok(
      src.includes('max-w-none'),
      `${file} should expose a w-full max-w-none min-w-0 layout wrapper`
    );
  }

  const delivery = read('storefront-src/pages/owner/DeliveryIntelligence.tsx');
  assert.doesNotMatch(delivery, /bg-\[#0a0a0a\]/);
  assert.match(delivery, /fy-metric-grid/);
});

test('Fernly light/dark surface remapping, observability migration, and Voice AI clearance are enforced', () => {
  const css = read('src/styles/fernly-bhojanos.css');
  assert.match(css, /bg-\[#0B0A09\]/);
  assert.match(css, /bg-\[#111\]/);
  assert.match(css, /bg-black\/20/);
  assert.match(css, /text-white\/60/);

  const app = read('storefront-src/App.tsx');
  assert.match(app, /path="\/admin\/system-health"[^>]*superAdminOnly/);
  assert.match(app, /path="\/internal\/observability"[^>]*to="\/admin\/system-health"/);

  const ownerLayout = read('storefront-src/components/owner/OwnerLayout.tsx');
  assert.match(ownerLayout, /pb-20/);
});

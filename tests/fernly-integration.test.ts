import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';

const ROOT = process.cwd();

test('authoritative fernly-project-dashboard.tsx exists in storefront-src and src alias', () => {
  const sfPath = path.join(ROOT, 'storefront-src/components/ui/fernly-project-dashboard.tsx');
  const srcPath = path.join(ROOT, 'src/components/ui/fernly-project-dashboard.tsx');
  assert.equal(fs.existsSync(sfPath), true);
  assert.equal(fs.existsSync(srcPath), true);

  const sfSource = fs.readFileSync(sfPath, 'utf8');
  assert.match(sfSource, /export interface FernlyDashboardProps/);
  assert.match(sfSource, /export default function FernlyDashboard/);
  assert.match(sfSource, /from "motion\/react"/);
});

test('canonical FernlyAppShell and primitives are exported and used across BhojanOS surfaces', () => {
  const shellPath = path.join(ROOT, 'storefront-src/components/ui/fernly-shell.tsx');
  const shellSource = fs.readFileSync(shellPath, 'utf8');
  for (const sym of [
    'FernlyAppShell',
    'FernlyStatCard',
    'FernlyBarsChart',
    'FernlyGauge',
    'FernlyKanbanBoard',
    'FernlyCalendarPanel',
    'FernlyDialog',
    'FernlyAppearanceControls',
    'useFernlyAccent',
  ]) {
    assert.match(shellSource, new RegExp(`export (?:function|const) ${sym}\\b`));
  }

  const surfaces = [
    'storefront-src/pages/BhojanOSSuperAdmin.tsx',
    'storefront-src/pages/SystemHealth.tsx',
    'storefront-src/components/owner/OwnerLayout.tsx',
    'storefront-src/pages/AdminPanel.tsx',
    'src/features/pos/ui/PosApp.tsx',
  ];
  for (const rel of surfaces) {
    const content = fs.readFileSync(path.join(ROOT, rel), 'utf8');
    assert.match(content, /<FernlyAppShell\b/, `${rel} must render FernlyAppShell`);
  }
});

test('ThemeContext supports both light and dark modes via localStorage', () => {
  const themeSrc = fs.readFileSync(path.join(ROOT, 'storefront-src/context/ThemeContext.tsx'), 'utf8');
  assert.match(themeSrc, /setTheme:\s*\(next:\s*Theme\)\s*=>\s*void/);
  assert.match(themeSrc, /root\.classList\.toggle\('dark',\s*theme === 'dark'\)/);
});

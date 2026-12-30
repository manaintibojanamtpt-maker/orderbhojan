import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it } from 'node:test';
import { getGreetingMessage, resolveLanguageCode } from '../src/features/assistant/domain/greetingStrategy';
import { getStoredTheme, resolveEffectiveTheme } from '../src/features/theme/themeService';

const root = process.cwd();

describe('OrderBhojan Legacy Dark Recovery & Voice Pipeline Regression', () => {
  it('defaults to legacy dark theme in index.html and themeService', () => {
    const html = readFileSync(join(root, 'index.html'), 'utf8');
    assert.match(html, /var t = p === 'light' \? 'light' : 'dark';/);
    assert.equal(getStoredTheme(), 'dark');
    assert.equal(resolveEffectiveTheme('dark'), 'dark');
    assert.equal(resolveEffectiveTheme('light'), 'light');
  });

  it('supports English, Telugu, Hindi, and Marathi in voice greeting & UI switcher', () => {
    assert.equal(resolveLanguageCode('en-IN'), 'en-IN');
    assert.equal(resolveLanguageCode('te-IN'), 'te-IN');
    assert.equal(resolveLanguageCode('hi-IN'), 'hi-IN');
    assert.equal(resolveLanguageCode('mr-IN'), 'mr-IN');

    const mr = getGreetingMessage('general_new', 'mr-IN');
    assert.equal(mr.language, 'mr-IN');
    assert.match(mr.text, /OrderBhojan/);

    const sheet = readFileSync(join(root, 'src/features/assistant/ui/ConsumerAssistantSheet.tsx'), 'utf8');
    assert.match(sheet, /mr-IN/);
    assert.match(sheet, /मराठी/);
  });

  it('forwards language and handles streaming:false + disconnect in realtimeVoiceClient', () => {
    const rt = readFileSync(join(root, 'src/features/assistant/infrastructure/realtimeVoiceClient.ts'), 'utf8');
    assert.match(rt, /query:\s*\{\s*lang:\s*this\.events\.language/);
    assert.match(rt, /data\.streaming === false/);
    assert.match(rt, /this\.socket\.on\('disconnect'/);

    const sttHook = readFileSync(join(root, 'src/features/assistant/hooks/useVoiceStt.ts'), 'utf8');
    assert.match(sttHook, /language:\s*lang/);
  });

  it('includes Cashfree checkout, stale chunk recovery, and build-info generator', () => {
    assert.ok(existsSync(join(root, 'src/features/checkout/infrastructure/cashfreeCheckout.ts')));
    assert.ok(existsSync(join(root, 'src/lib/chunkLoadRecovery.ts')));
    assert.ok(existsSync(join(root, 'scripts/verify-deployment-bundle.mjs')));
    assert.ok(existsSync(join(root, 'scripts/write-build-info.mjs')));
  });
});

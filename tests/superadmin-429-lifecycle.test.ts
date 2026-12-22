import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  canonicalPlatformRequestKey,
  handlePlatformHttpFailure,
  PlatformApiError,
  resetPlatformRequestLifecycleForTests,
  runSingleFlightPlatformGet,
} from '../storefront-src/lib/platformRequestLifecycle';
import {
  isOwnerApiPaused,
  parseRetryAfterMs,
  resetOwnerApiRateLimitStateForTests,
} from '../storefront-src/lib/ownerApiRateLimit';

test('canonicalPlatformRequestKey strips volatile cache-buster timestamps', () => {
  assert.equal(
    canonicalPlatformRequestKey('/api/platform/superadmin-data?_=1797944243192'),
    '/api/platform/superadmin-data',
  );
  assert.equal(
    canonicalPlatformRequestKey('/api/platform/owner-registry?_=1797944250290&page=1'),
    '/api/platform/owner-registry?page=1',
  );
});

test('concurrent identical GET requests share one in-flight promise', async () => {
  resetOwnerApiRateLimitStateForTests();
  resetPlatformRequestLifecycleForTests();
  let calls = 0;

  const exec = () => {
    calls += 1;
    return Promise.resolve({ tenants: [], count: calls });
  };

  const [a, b] = await Promise.all([
    runSingleFlightPlatformGet('/api/platform/superadmin-data?_=1', exec),
    runSingleFlightPlatformGet('/api/platform/superadmin-data?_=2', exec),
  ]);

  assert.equal(calls, 1);
  assert.deepEqual(a, b);
});

test('HTTP 429 respects Retry-After seconds and HTTP-date, and blocks immediate retries', async () => {
  resetOwnerApiRateLimitStateForTests();
  resetPlatformRequestLifecycleForTests();

  const futureDate = new Date(Date.now() + 25_000).toUTCString();
  const parsedDateMs = parseRetryAfterMs(futureDate);
  assert.ok(parsedDateMs !== null && parsedDateMs > 15_000 && parsedDateMs <= 26_000);

  assert.throws(
    () =>
      handlePlatformHttpFailure(
        { status: 429, headers: { get: (n) => (n === 'Retry-After' ? '45' : null) } },
        { error: 'Too many requests' },
        'Fallback',
      ),
    (err: unknown) => err instanceof PlatformApiError && err.isRateLimit && err.status === 429,
  );

  assert.equal(isOwnerApiPaused(), true);

  let invokedDuringCooldown = false;
  await assert.rejects(
    () =>
      runSingleFlightPlatformGet('/api/platform/owner-registry', async () => {
        invokedDuringCooldown = true;
        return {};
      }),
    (err: unknown) => err instanceof PlatformApiError && err.isRateLimit,
  );
  assert.equal(invokedDuringCooldown, false);

  resetOwnerApiRateLimitStateForTests();
});

test('401/403 and 5xx errors preserve security and server error semantics', () => {
  assert.throws(
    () => handlePlatformHttpFailure({ status: 401 }, { error: 'Unauthorized' }, 'Fallback'),
    (err: unknown) => err instanceof PlatformApiError && err.isAuthError && !err.isRateLimit,
  );
  assert.throws(
    () => handlePlatformHttpFailure({ status: 403 }, { error: 'Forbidden' }, 'Fallback'),
    (err: unknown) => err instanceof PlatformApiError && err.isAuthError && !err.isRateLimit,
  );
  assert.throws(
    () => handlePlatformHttpFailure({ status: 503 }, { error: 'Unavailable' }, 'Fallback'),
    (err: unknown) => err instanceof PlatformApiError && err.isServerError && !err.isRateLimit,
  );
});

test('KycReviewPanel and BhojanOSSuperAdmin handle empty pendingKyc without duplicate fetch or 429 fallback', () => {
  const kycSrc = fs.readFileSync(
    path.resolve(process.cwd(), 'storefront-src/components/admin/KycReviewPanel.tsx'),
    'utf8',
  );
  assert.match(kycSrc, /Array\.isArray\(initialPending\)/);
  assert.doesNotMatch(kycSrc, /\[pending\.length\]/);

  const superAdminSrc = fs.readFileSync(
    path.resolve(process.cwd(), 'storefront-src/pages/BhojanOSSuperAdmin.tsx'),
    'utf8',
  );
  assert.match(superAdminSrc, /new AbortController\(\)/);
  assert.match(superAdminSrc, /serverError\.isRateLimit \|\| serverError\.isAuthError/);
  assert.match(superAdminSrc, /pendingKycData = serverPayload\.pendingKyc/);
});

# OrderBhojan P0 Production Recovery Report

## 1. Actual Firebase Hosting Release History (`orderbhojan` / `https://orderbhojan.web.app`)

| Release ID | Version ID | Release Time (UTC) | Release Time (IST) | Type | Files | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| `1798556911504000` | `b89db1827ed2e0a6` | `2026-12-29T15:08:31.504Z` | `2026-12-29T20:38:31.504+05:30` | `DEPLOY` | 55 | Incident release (`561523b`, branched from `origin/main` `4080f54`, `orderbhojan-pwa-v18`) |
| `1798281160644000` | `f516a710bc39bcbb` | `2026-12-26T10:32:40.644Z` | `2026-12-26T16:02:40.644+05:30` | `DEPLOY` | 66 | Previous dark-UI customer release |
| `1798279974560000` | `c13405310157d626` | `2026-12-26T10:12:54.560Z` | `2026-12-26T15:42:54.560+05:30` | `DEPLOY` | 60 | Dec 26 pre-release |
| `1798041132336000` | `b0217b250ff80cf6` | `2026-12-23T15:52:12.336Z` | `2026-12-23T21:22:12.336+05:30` | `ROLLBACK` | 70 | Restored `b0217b250ff80cf6` (2026-12-19) |

## 2. Last Verified Correct Dark Release

- **Release ID:** `1798281160644000`
- **Version ID:** `f516a710bc39bcbb`
- **Timestamp:** `2026-12-26T10:32:40.644Z` (`2026-12-26T16:02:40.644+05:30` IST)

## 3. Incorrect Deployment Source & Root Cause

- **Source:** `feat/animated-delivery-rider-tracking` (`561523b`), branched from `origin/main` (`4080f54`).
- **Root Causes:**
  1. `index.html` and `src/features/theme/themeService.ts` on `origin/main` defaulted `ob-theme-preference` to `'system'`, switching the entire storefront to `theme-light` (`#FAF7F2` white background) on any light-mode OS/browser instead of the legacy dark OrderBhojan UI (`#0E0C0A` / `#080706` / `#FA7A1E`).
  2. `origin/main` lacked Cashfree checkout (`ee013d6` on PR #14), PR #15's stale-chunk recovery (`fix/pwa-stale-chunk-recovery`), and `/build-info.json` identity metadata.
  3. Voice pipeline gaps: `realtimeVoiceClient.ts` did not forward `lang` in Socket.IO `query`, did not fall back when `voice:ready` reported `streaming: false`, did not fail fast on mid-recording `disconnect`, and Marathi (`mr-IN`) was missing from `ConsumerAssistantSheet.tsx` / `greetingStrategy.ts` and overwritten to `hi-IN` in `useVoiceTts.ts` / `voiceSpeechSynthesis.ts`.

## 4. Git Branch & Commit Reconciliation

- **Recovery Branch:** `release/orderbhojan-legacy-dark-production-recovery` (based on `origin/main` `4080f54`).
- **Included:**
  - `ee013d6` from PR #14 (`feat(payments): integrate Cashfree checkout flow in OrderBhojan`) -> `4fd2890`.
  - PR #15 (`21699fa..5926433`: `chunkLoadRecovery.ts`, `verify-deployment-bundle.mjs`, `tests/chunk-load-recovery.test.ts`, `main.tsx`) -> `f9d3785..ff7d192`.
  - `561523b` (`feat/animated-delivery-rider-tracking`: `DeliveryRiderIllustration.tsx`, `TrackingHeroView.tsx`, `trackingSteps.ts`, `mapTrackingViews.ts`, `delivery-rider-tracking.test.ts`) -> `a7f621d`.
- **Deliberately Excluded:**
  - All 26 BhojanOS Owner/SuperAdmin/POS Fernly UI commits in PR #14 (`src/styles/fernly-bhojanos.css`, `PosApp.tsx`, `fernly-shell.tsx`, etc.).
  - Uncommitted dirty files and `swiggyCommerceUi.test.ts` on `F:\Manaintibojanam_final2\orderbhojan`.

## 5. Feature Inclusion Matrix

| Feature | Status | Source |
| --- | --- | --- |
| Legacy Dark UI (`#0E0C0A` / `#FA7A1E`) | Restored | `index.html`, `themeService.ts` |
| Cashfree Checkout | Included | PR #14 (`ee013d6`) |
| Stale Chunk Recovery & Bundle Gate | Included | PR #15 (`21699fa..5926433`) |
| Animated Delivery Rider Tracking | Included | `561523b` |
| Multilingual Voice (EN/TE/HI/MR) & WS Fallback | Repaired | `realtimeVoiceClient.ts`, `useVoiceStt.ts`, `greetingStrategy.ts`, `useVoiceTts.ts`, `voiceSpeechSynthesis.ts`, `ConsumerAssistantSheet.tsx` |
| Build Identity (`/build-info.json`) | Added | `scripts/write-build-info.mjs`, `package.json` |
| PWA Cache Version | Bumped | `orderbhojan-pwa-v19` (`vite.config.ts`) |

## 6. Automated Test Results

- `npx tsc --noEmit`: **PASS** (`0` errors).
- `npm run build` + `node scripts/verify-deployment-bundle.mjs`: **PASS** (264 relative JS imports across 32 bundles verified).
- `npm run test:ai`: **174/174 PASS** (`0` failed).
- `npm run test:bds`: **30/30 PASS** (`0` failed).
- Targeted (`delivery-rider-tracking.test.ts`, `chunk-load-recovery.test.ts`, `legacy-dark-recovery.test.ts`, `connectivity-probe.test.ts`): **22/22 PASS** (`0` failed).
- `npm run test:unit`: **2,530/2,531 PASS**, `1` pre-existing failure (`tests/ob-unified-location.test.ts` expecting `/Set your delivery area/`).
- `npm run test:performance`: **2,431 KB** vs `2,350 KB` limit (+81 KB from Cashfree + animated rider + Socket.IO + chunk recovery).

## 7. Playwright Multi-Viewport Verification (Forced `colorScheme: 'light'`)

- `360x800`, `390x844`, `400x850`, `768x1024`, `1366x768`, `1920x1080`: `data-theme="dark"`, `bg="rgb(14, 12, 10)"`, `overflow=false`, `PAGE_ERRORS=[]`.
- `/orders/ord_demo_track/track`: `Your food is on the way!` + animated rider verified on `390x844` dark theme.
- Voice sheet: `EN`, `తెలుగు`, `हिंदी`, `मराठी` all verified.

## 8. Rollback Reference

- Previous dark release: Release `1798281160644000`, Version `f516a710bc39bcbb`.

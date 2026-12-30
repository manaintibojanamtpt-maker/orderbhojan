# OrderBhojan — December 29 Golden Reference Production Certification

## 1. Firebase Hosting Release History (`orderbhojan` / `https://orderbhojan.web.app`)

| Release ID | Version ID | UTC Timestamp | IST Timestamp | Type | Files |
| --- | --- | --- | --- | --- | --- |
| `1798571768694000` | `56ce8f712475cb97` | `2026-12-29T19:16:08.694Z` | `2026-12-30T00:46:08.694+05:30` | `DEPLOY` | 61 |
| `1798556911504000` | `b89db1827ed2e0a6` | `2026-12-29T15:08:31.504Z` | `2026-12-29T20:38:31.504+05:30` | `DEPLOY` | 55 |
| `1798281160644000` | `f516a710bc39bcbb` | `2026-12-26T10:32:40.644Z` | `2026-12-26T16:02:40.644+05:30` | `DEPLOY` | 66 |
| `1798041132336000` | `b0217b250ff80cf6` | `2026-12-23T15:52:12.336Z` | `2026-12-23T21:22:12.336+05:30` | `ROLLBACK` | 70 |

## 2. December 29 Golden Reference Provenance & Root Cause

- **Golden Reference (`image(20261229-192357).webp`):** White navigation header (`#FFFFFF` background, `#21170F` text, `#E87524` accent, `OrderBhojan` logo, `DELIVERING TO` location pill, wide `"Search for biryani, dosa, curries..."` bar with voice mic, `Home` link) paired with the dark culinary marketplace body (`#0E0C0A` / `#090807`, promo carousel, `₹0 platform fee`, `Filters`, `Popular`, `All | Veg | Non-Veg` pill selector, `Popular Near You`, trust strip).
- **Root Cause:** `origin/main` (`4080f54`) + `recovery` (`70fe2af`) rendered only the dark compact hero without mounting the white Golden Reference header on `/`, and `DiscoveryFiltersBar` lacked the inline `All | Veg | Non-Veg` pill group.

## 3. Git Branch & Feature Reconciliation

- **Branch:** `release/orderbhojan-dec29-golden-reference-production` (branched from `70fe2af`, based on `origin/main` `4080f54`).
- **Preserved Features:**
  - PR #14 Cashfree customer checkout (`ee013d6` -> `4fd2890`), excluding BhojanOS Owner/SuperAdmin/POS Fernly redesign commits.
  - PR #15 PWA stale-chunk recovery (`21699fa..5926433` -> `f9d3785..ff7d192`).
  - Animated delivery rider tracking (`561523b` -> `a7f621d`).
  - Voice AI pipeline fixes (WebSocket `lang` forwarding, `streaming: false` fallback, mid-recording `disconnect` handling, Marathi `mr-IN` + English `en-IN` + Telugu `te-IN` + Hindi `hi-IN`).
  - `/build-info.json` build identity (`orderbhojan-pwa-v19`).

## 4. Hybrid Design Restoration

- [OrderBhojanGoldenHeader.tsx](src/presentation/shell/OrderBhojanGoldenHeader.tsx): Independent `#FFFFFF` sticky header (`data-header-surface="light"`, `#21170F` text, `#E8E4DE` border, `#E87524` accent) mounted on `/` in [MarketplaceLayout.tsx](src/shared/layouts/MarketplaceLayout.tsx).
- [MarketplaceDiscoveryHeroView.tsx](storefront-src/design-system/adapters/marketplace/MarketplaceDiscoveryHeroView.tsx) & [OrderBhojanHomeHero.tsx](src/presentation/discovery/OrderBhojanHomeHero.tsx): `hideTopBar` avoids duplicate dark brand/search bar below the white header.
- [DiscoveryFiltersBar.tsx](src/features/discovery/ui/DiscoveryFiltersBar.tsx): Inline `All | Veg | Non-Veg` pill group (`whitespace-nowrap` + `flex-wrap`).

## 5. Automated Gates & Playwright 7-Viewport Certification

- `npx tsc --noEmit`: **PASS** (`0` errors).
- `npm run build` + `node scripts/verify-deployment-bundle.mjs`: **PASS** (264 relative JS imports across 32 bundles verified).
- `npm run test:ai`: **174/174 PASS**.
- `npm run test:bds`: **30/30 PASS**.
- Targeted suites (`hybrid-golden-reference`, `delivery-rider-tracking`, `chunk-load-recovery`, `legacy-dark-recovery`, `connectivity-probe`, `px2-design-implementation`): **36/36 PASS**.
- `npm run test:unit`: **2,530/2,531 PASS** (`1` pre-existing failure in `tests/ob-unified-location.test.ts` expecting `/Set your delivery area/`).
- **Playwright (`colorScheme: 'light'` & `colorScheme: 'dark'` across `360x800`, `390x844`, `400x850`, `430x932`, `768x1024`, `1366x768`, `1920x1080`):**
  - `headerBg`: `rgb(255, 255, 255)`
  - `headerColor`: `rgb(33, 23, 15)`
  - `bodyBg`: `rgb(14, 12, 10)`
  - `dataTheme`: `dark`
  - `overflow`: `false`
  - `PAGE_ERRORS`: `[]`

## 6. Rollback Reference

- Previous Hosting version before this release: `56ce8f712475cb97` (Release `1798571768694000`).
- Previous Dec 26 dark release: `f516a710bc39bcbb` (Release `1798281160644000`).

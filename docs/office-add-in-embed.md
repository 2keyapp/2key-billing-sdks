# Embed `@2key/browser-sdk` in SComm Outlook add-in

**Status:** JS SDK parity for DeviceID / license session / catalog gates is in `@2key/browser-sdk`. Office hard cut is still open.  
**Constraint:** Greenfield. No shims, aliases, or license v1 dual-path.  
**Production add-in origin:** `https://office.scomm.ai`  
**Hosts:** `scomm-ai/office` (`apps/outlook-addin`); secMail stays on Dart.

## 1. North star — the two SDKs match

`2key_dart_sdk` and `@2key/browser-sdk` are the **same using-party product** on two runtimes. The JS SDK exists so browser hosts (Outlook, portal) cannot drift from Flutter. They must stay identical in functionality.

| Capability | What the host calls the SDK to do | Dart today | JS today |
|------------|-----------------------------------|------------|----------|
| **Generate DeviceID** | Create and persist a local license-device identity (Ed25519, SKI) | `LicenseDeviceKeystore.ensureForAccount` | `createBillingClient().ensureDeviceId()` / `LicenseDeviceKeystore` |
| **Populate signed license** | Restore / paste / verify the signed JSON snapshot (compact JWS transport) | `BillingSession` + paste; default `BillingMode.offline` | `restore()` / `pasteLicense()` / `exportDevicePaste()` |
| **Answer product gates** | `holds` / `offeringCount` / `resourceAmount` / `expiryFor` over license v4 | `BillingSdk.licenseProcessor()` (+ optional `OfferingCatalog`) | `billing.licenseProcessor()` / `new LicenseProcessor(payload, { catalog })` |

Outlook (and every other JS app) must go through `@2key/browser-sdk` for those three. The add-in must not parse JWTs or add up subscriptions itself.

**AuthZ / Rust:** Delegate Permissions, capability algebra, and embedding `two-key-core` (WASM or otherwise) are **not an SComm Outlook use-case for now**. Do not block the add-in on that. Keep AuthZ in the JS SDK for other tenants; Outlook only needs the billing/license/device surface above.

## 2. Runtime split (packaging, not product)

Same OpenAPI, same conformance fixtures, same gate names. Different language wrappers.

| Runtime | Package | Path in this repo |
|---------|---------|-------------------|
| Flutter / native | `2key_dart_sdk` | `packages/dart` (FFI → `two-key-core` binaries) |
| Browser / Office.js | `@2key/browser-sdk` | `packages/javascript/packages/browser-sdk` (TypeScript; Web Crypto) |

`scomm-ai/office` is a **host**, not an SDK. It must not contain license parsers, `better-auth`, or offering math.

## 3. Commercial catalog (static offerings)

At **configure**, the host passes the tenant's **catalog export** (`billing-seed export`, `exportVersion` 1) narrowed to this host with `OfferingCatalog.forHost`. At **runtime**, the signed license (payload v4) says which plans, offerings and resources the user holds; billing already multiplied the amounts. The SDK never hard-codes tenant names, host keys, or SKUs.

```
host catalog export (build)  +  verified license v4 (runtime)  →  LicenseProcessor sums
```

`GET /api/v1/plans` is shop/CTA only — never the source of what the app enforces.

Copy the catalog export at **build time**. Do not fetch it when the add-in starts. The host rule for the add-in's host key (`hosts.<hostKey>.surfaces` in the export) keeps only offerings listed on those surfaces, so offerings sold only on other surfaces never show in Outlook. Host keys and offering codes come from the tenant's export; the examples below use placeholders.

### Target host API

```ts
import { createBillingClient, OfferingCatalog } from "@2key/browser-sdk";
import catalogExport from "./catalog-export.json";

const catalog = OfferingCatalog.fromJson(catalogExport).forHost("<hostKey>");
const billing = createBillingClient({
  apiBaseUrl,
  publicKeyPem,
  storagePrefix: "office-addin",
  catalog,
});

const deviceJson = await billing.exportDevicePaste({ friendlyName: "Outlook" });
await billing.restore();                       // verify cached signed snapshot
await billing.pasteLicense(snapshotFromPortal); // one license per line; merged
const license = billing.licenseProcessor();
if (!license.holds("<baseOfferingCode>")) { /* locked */ }
if (license.holds("<addOnOfferingCode>")) { /* add-on feature */ }
```

Codes the catalog does not know are dropped (fail closed). License never contains prices; shop prices come from `catalog.plans[code].pricings`.

## 4. SDK work before Office (`packages/javascript/packages/browser-sdk`)

Match Dart. Do not invent a Dart-shaped facade (`BillingSdk` statics); use the same **behaviors and claim names**.

1. **DeviceID** — `ensureDeviceId` / `exportDevicePaste()` (`friendlyName` + `publicJwk` only). Portal bind is `POST /api/v1/license/devices` (portal only). Parity with `LicenseDeviceKeystore`.
2. **Signed snapshot** — restore, ES256 verify without JWT `exp`, paste-token. `syncLicense` / poll stay compiled but do not call GET by default.
3. **Gates** — `configure({ catalog })` so `licenseProcessor()` drops codes the host catalog does not know. Conformance: `license_payload_v4.json` + `license_v4_expected.json`.
4. **AuthN** — Better Auth stays on billing + portal. Outlook must **not** use it to fetch a license. Outlook WebViews cannot rely on third-party cookies.

Defer: DP `authorize()`, machine mTLS, embedding Rust AuthZ.

## 5. Office hard cut (`scomm-ai/office`)

One change, no shim:

1. Pin `@2key/browser-sdk`.
2. Rewrite `AccountBillingPanel` onto DeviceID + license sync + gates.
3. Point each feature gate at `billing.licenseProcessor().holds("<offeringCode>")`, with codes from the tenant's catalog export.
4. **Delete** `packages/billing`.
5. CI-forbid `better-auth` and local JWT parsers.
6. Rewrite OpenSpec `006-billing-auth-js`: host consumes the JS SDK; do not port Dart.

Keep in Office:

- Dual identity: mailbox (Office.js / MSAL) ≠ billing SSO.
- `displayDialogAsync` for social OAuth / portal (SDK builds URLs).
- CSP + trusted origins for **`https://office.scomm.ai`** (prod) and `https://localhost:5173` (dev).
- Trust boundary: never send mail bodies or Graph tokens to billing.

IDR stays `@idrto/idr_browser_sdk`. Billing only gates it.

## 6. Sequence

```
1. configure (origin, PEM, storagePrefix, host catalog export)
2. ensureDeviceId + exportDevicePaste (friendlyName + publicJwk)
3. restore cached signed snapshot → paint gates immediately
4. If unbound: user pastes JSON in portal Settings → Devices, copies signed snapshot back
5. pasteLicense → licenseProcessor() with the host catalog
6. locked features → Settings billing portal URL (prices stay on the portal)
```

Do **not** call `GET /api/v1/license` or in-add-in Better Auth for licensing. X.509 is not the license format.

## 7. Work order

### A — `@2key/browser-sdk` (parity with Dart)

- [x] License DeviceID generate/persist + `POST /api/v1/license/devices`
- [x] Session: restore, sync, paste, poll; populate signed license key
- [x] `configure({ catalog })` + fail-closed `licenseProcessor()` (license v4)
- [x] Email/password + provider discovery AuthN
- [x] Shared fixtures vs Dart (`license_payload_v4.json`, `license_v4_expected.json`)

### B — `scomm-ai/office`

- [ ] Pin `@2key/browser-sdk`
- [ ] Rewrite Account/Billing + byoai gates
- [ ] Delete `@scomm-office/billing`
- [ ] CSP `connect-src` for billing host; AppDomains / trustedOrigins include `https://office.scomm.ai`
- [ ] Update OpenSpec 006

### C — Billing host

- [x] CORS / Better Auth trusted origins: `https://office.scomm.ai`, `https://localhost:5173`
- [x] Same-origin Office OAuth start (`/oauth/office-start.html`) + OTT complete (`/oauth/office-complete`) — Outlook cannot use cross-origin `SameSite=Lax` state cookies

## 8. Out of scope (confirmed)

- JS S/MIME
- Office product backend (`005-no-office-server` still holds)
- Checkout / invoices / seat admin (portal)
- Replacing IDR transport with billing
- Embedding Rust AuthZ / DP into the Outlook add-in (not an SComm use-case for now)
- Changing secMail’s Dart integration (it already consumes `2key_dart_sdk`; JS must match it)

## 9. Product questions (not SDK mechanics)

These do not change DeviceID / license / gates. They only decide **URLs** and **which offering codes** Outlook checks.

### Where does the add-in call billing?

`https://office.scomm.ai` is the **add-in** (task-pane HTML/JS). The **billing API** is `/api/auth` + `/api/v1/license` on some host.

- Same host: add-in pages and billing APIs both under `office.scomm.ai` (simplest cookies/CSP).
- Different host: e.g. add-in at `office.scomm.ai`, API at `billing.scomm.ai`. Then CSP `connect-src` and CORS/trusted origins must list that API origin.

Until this is named, `VITE_BILLING_ORIGIN` stays an env var.

### Same shop SKUs as secMail, or a new Outlook product?

**Resolved (billing catalog split):** keep one product and one identity-wide license. Hosts differ by the catalog export's host rules (`hosts.<key>.surfaces`).

- Same price + both surfaces → one offering code listed on both surfaces.
- Different price or applicability → separate offering codes.

`GET /api/v1/plans?surface=<surface>` is shop/CTA only.

```ts
const license = billing.licenseProcessor(); // catalog narrowed to "<hostKey>"
if (license.holds("<offeringCode>")) { /* feature unlocked in Outlook */ }
```

### What license check runs before IDR (local AI)?

IDR is a third-party tunnel (`idr.to`). Billing only answers “is this user allowed to use it?”

- The same add-on offering the desktop host uses for the feature, or
- A separate IDR offering/seat, or
- Both (assistant add-on **and** an IDR package).

The add-in then calls `license.holds("<addOnOfferingCode>")` and/or `license.holds("<idrOfferingCode>")` (or `holdsPlan("<idrPlanCode>")`) before showing the IDR panel.

## 10. SDK repo layout (this repo)

Dart and JavaScript live in **this** public SDK repo. Shared contract at the root; language roots so pub and pnpm do not collide.

```
2key-billing-sdks/
  openapi/                                          # /api/v1 contract
  conformance/                                      # Dart and JS CI must both pass
  packages/dart/                                    # 2key_dart_sdk → secMail
  packages/javascript/packages/browser-sdk          # @2key/browser-sdk → Outlook, portal
  packages/javascript/catalogs/                     # @2key/catalog-* tenant seeds
  scripts/fetch-binaries.*                          # two-key CLI + native libs
```

JS stays **TypeScript**, not WASM-wrapped Rust. Dart stays FFI to `two-key-core`. They share **fixtures + OpenAPI + gate names**, not runtime code. One PR that renames a claim must fail CI unless both language tests pass.

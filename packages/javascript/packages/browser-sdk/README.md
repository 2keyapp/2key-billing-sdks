# @2key/browser-sdk

Unified **browser** client SDK for 2key — **AuthN + AuthZ + Billing**.

This package lives in the **`2key-billing-sdks`** polyglot repo (`packages/javascript/packages/browser-sdk`).
Native parity lives in private [`2key-core-sdk`](https://github.com/2keyapp/2key-core-sdk) (Rust: `two-key-core`, `dp-rust*`).
Dart parity lives in `packages/dart` (`two_key_dart_sdk`) — same OpenAPI and conformance fixtures.

## Install

```bash
pnpm add @2key/browser-sdk
```

## Imports

```ts
// Full surface
import { createBillingClient, acquireApiToken, signInWithEmail, authorize } from "@2key/browser-sdk";

// Pillars
import { acquireApiToken, signInWithEmail, socialSignInUrl } from "@2key/browser-sdk/auth";
import { createBillingClient, verifyLicenseJwt } from "@2key/browser-sdk/billing";
import { authorize, enforceLocally } from "@2key/browser-sdk/authorize";
import { createAdminClient, createMachineAuthnClient } from "@2key/browser-sdk/dp";

// Browser-safe: auth + billing HTTP client + config + errors, no @2key/dp-ts
import { signInWithEmail, portalUrlSignedIn, BillingApiClient } from "@2key/browser-sdk/web";
```

The package root and `./dp` / `./billing` pull in `@2key/dp-ts`, which imports
`node:crypto`, so they do not load in a plain browser. Web hosts (including
no-build pages) use **`@2key/browser-sdk/web`**: every `./auth` export,
`BillingApiClient` (+ its types), `validateConfig`, `normalizeApiBaseUrl`,
`SdkConfig`, `TwoKeyError` and `ErrorCode`. License verification, device keys
and DP clients are not in it.

## Auth for a web host on another site

Better Auth lives at `{billing}/api/auth`. Its session cookie is `SameSite=Lax`,
so a host on another site never gets it back on `fetch`. The SDK keeps the
host signed in with the bearer plugin instead:

- `signInWithEmail`, `signUpWithEmail`, `bindOrganization`, `acquireApiToken`
  and `exchangeOneTimeToken` save the `set-auth-token` response header with
  `saveAuthSessionToken` (key `{storagePrefix}:ba-session-token` in
  `localStorage`). Billing must expose that header to CORS
  (`Access-Control-Expose-Headers: set-auth-token`; the bearer plugin does).
  `captureAuthSessionToken(config, response)` does the same for your own calls.
- Every auth call sends `Authorization: Bearer {saved token}` plus
  `credentials: "include"`.
- `generateOneTimeToken(config, { fetchImpl? })` — `GET /api/auth/one-time-token/generate`,
  returns the token string.
- `signOut(config, { fetchImpl? })` — `POST /api/auth/sign-out`, then clears the
  saved token (also on 401 or a network error).

### Opening the billing portal signed in

```ts
import { portalUrlSignedIn } from "@2key/browser-sdk/web";

const config = { apiBaseUrl, portalBaseUrl, publicKeyPem, storagePrefix: "my-host" };
const win = window.open("about:blank"); // open on click, before awaiting
win.location.href = await portalUrlSignedIn(config, { redirectPath: "/subscriptions", slug: "me" });
```

`portalUrlSignedIn` mints a one-time token and returns
`{portal}/auth/handoff?redirect=/subscriptions&token={ott}&slug=me`; with no
session (401/403) it returns `{portal}/login?redirect=/subscriptions`.
`portalHandoffUrl(config, { redirectPath, ott, slug?, query? })` builds the same
URL from a token you already have. The portal reads `token`, `redirect` and
`slug` (bind-org step); `redirect` must be a portal path.

```ts
import { createBillingClient, OfferingCatalog } from "@2key/browser-sdk";
import catalogExport from "./catalog-export.json";

const billing = createBillingClient({
  apiBaseUrl: "https://billing.example.com",
  publicKeyPem,
  storagePrefix: "my-app",
  catalog: OfferingCatalog.fromJson(catalogExport).forHost("<hostKey>"),
});

await billing.ensureDeviceId({ friendlyName: "Office WebView" });
await billing.restore();
await billing.pasteLicense(pastedText); // one signed license per line; merged
const license = billing.licenseProcessor();
if (!license.holds("<offeringCode>")) {
  /* locked */
}
const diskGb = license.resourceAmount("<resourceKey>");
```

Licenses are payload v4 only. `LicenseProcessor` adds up live subscriptions (active or trialing, `valid_until` after now): `plans()`, `offerings()`, `resources()`, `offeringCount`, `resourceAmount`, `holdsPlan`, `holds`, `sources`, `expiryFor`. Amounts are already multiplied by billing.

Bake **this tenant’s** catalog export (`billing-seed export`) at build time; `OfferingCatalog.forHost(hostKey)` keeps the offerings that host sells. Codes the catalog does not know are dropped (fail closed). The SDK has no built-in tenant catalog. Device checks use the raw signed `devices` (`licenseListsSki`, `licenseAllowsDevice`).

## Pillars

| Pillar | Role | Native counterpart |
|--------|------|--------------------|
| **AuthN** | Cookie / redirect adapters to Better Auth host | Dart/`@2key/auth-native` transport |
| **Billing** | License verify/sync, session, plans, usage | `two-key-core` |
| **AuthZ** | Capability algebra + DP / Machine AuthN HTTP | `dp-rust` / `dp-rust-sdk` |

Apps import this package only — never Better Auth types or private Rust source.

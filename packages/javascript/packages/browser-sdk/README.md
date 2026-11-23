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
```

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

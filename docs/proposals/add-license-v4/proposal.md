# Proposal: License payload v4 (SDK)

Parent change: `2key-billing` OpenSpec change-id
`add-catalog-resources-license-v4` (capabilities: `catalog-resources`,
`catalog-export`, `catalog-plans`, `license-using-party-token`).

## Why

License v3 made every client rebuild entitlements: five overlapping totals,
per-unit values to multiply again, `max_devices` summed across bundles, and a
fallback path that recomputes from raw subscriptions. `BillingTokenPayload.merge`
also drops the server's totals when several licenses are pasted.

In v4 the server multiplies and signs the granted amounts per subscription.
The SDK only checks the signature, drops subscriptions that have ended, and
adds the rest together. Greenfield: v1 and v3 parsing are removed.

## What changes

- **Model.** `BillingTokenPayload` (Dart) and `LicensePayload` (JS) carry
  `payingParty`, `usingParty`, `devices` and `subscriptions:
  List<LicenseSubscription>`. A `LicenseSubscription` has `subscriptionId`,
  `payingPartyId`, `product {code, name}`, `plan {code, name, isBundle}`,
  `quantity`, `status`, `billingInterval`, `validFrom`, `validUntil`,
  `offerings: Map<String, int>` and `resources: Map<String, num>`.
- **`LicenseProcessor`** (Dart and JS, same behaviour), built from a payload,
  a clock and an optional host catalog:
  - `plans()`, `offerings()`, `resources()`: sums over live subscriptions
    (status active or trialing, `validUntil` after now).
  - `offeringCount(code)`, `resourceAmount(key)`, `holdsPlan(code)`.
  - `sources(offeringCode)`: the live subscriptions granting it, each with
    `plan.code` and `plan.isBundle`, so hosts can tell "through a bundle" from
    "bought on its own".
  - `expiryFor(offeringCode)`: the latest `validUntil` among its sources.
  - With a host catalog, codes the catalog does not know are dropped (fail
    closed).
- **Merge.** `merge()` joins the subscriptions of several pasted licenses and
  drops repeated `subscriptionId`s. The processor then sums as usual.
- **Removed.** `LicenseEntitlements` and its `products`/`byProduct`/
  `addons`/`maxDevices`, `addon_entitlements.dart`,
  `billing_subscription_matcher.dart`, offering resource parsing in
  `billing_subscription.dart`, `BillingSdk.entitlements()` and
  `normalizedEntitlements()`, and the JS `licenseEntitlements()` view. No
  device-allowance API.
- **Host catalog.** `OfferingCatalog` reads the `billing-seed export` format
  (codes, flags, settings), bundled by the host.
- **Conformance.** Replace `license_payload_v1.json`, `license_payload_v3.json`
  and `license_payload_scomm_split.json` with neutral v4 fixtures plus one
  `license_v4_expected.json` of expected sums. Dart and JS tests both check
  against it. Rename `scomm_host_catalogs.json` to a neutral name; neutral
  wording in comments.

## Non-goals

- No online license fetch; hosts stay in `BillingMode.offline` when their
  policy says so.
- No multiplying in the SDK and no device limits.
- `packages/javascript/catalogs/*` (DP-authz tenant catalogs) are unrelated
  and unchanged.

## Tasks

- [x] 1. Dart model: `LicenseSubscription`, `BillingTokenPayload` v4 parse (reject other versions)
- [x] 2. Dart `LicenseProcessor` and `merge()`
- [x] 3. Delete v3 classes and `BillingSdk` entitlement helpers
- [x] 4. `OfferingCatalog` from the export format
- [x] 5. JS `parseLicenseClaims` v4 and `LicenseProcessor`; delete v3 view
- [x] 6. Conformance fixtures and expected sums; Dart and JS tests against them:
      direct plan ×3, bundle ×2, both together, ended subscription, two pasted
      licenses with a repeated subscription, unknown code with a host catalog
- [x] 7. Neutral fixture names and comments

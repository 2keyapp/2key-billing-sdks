# 2key_dart_sdk (`two_key_dart_sdk`)

Canonical Flutter/Dart SDK for 2key Billing. **Replaces `billing_dart_sdk`.**

```yaml
dependencies:
  two_key_dart_sdk:
    git:
      url: https://github.com/2keyapp/2key-billing-sdks.git
      path: packages/dart
      ref: <PINNED_SHA>
```

```dart
import 'package:two_key_dart_sdk/two_key_dart_sdk.dart';
// temporary:
import 'package:two_key_dart_sdk/billing_dart_sdk.dart';
```

Host apps depend on **this package** — never `better_auth` or private `two-key-core` source. This package does not depend on Better Auth. Hosts that sign users in to the billing server (`BillingAuthClient`) also add [`two_key_dart_auth`](../dart_auth/); offline-license hosts do not.

Licenses are payload v4 only (`BillingTokenPayload.fromJson` refuses other versions). `BillingSdk.licenseProcessor()` returns a [`LicenseProcessor`](lib/src/license/license_processor.dart) over the verified (and, for several pasted licenses, merged) license: `plans()`, `offerings()`, `resources()`, `offeringCount`, `resourceAmount`, `holdsPlan`, `holds`, `sources`, `expiryFor`. Only live subscriptions count (active or trialing, `validUntil` after now); the server already multiplied the amounts.

Pass an [`OfferingCatalog`](lib/src/catalog/offering_catalog.dart) parsed from the tenant's bundled catalog export (`OfferingCatalog.parse(jsonText).forHost('<hostKey>')`) in `BillingSdkConfig.catalog` (or to `licenseProcessor(catalog: …)`) so codes this host does not know are dropped (fail closed). The catalog also lists plans with prices for an in-app shop. The SDK does not ship a product catalog. Device checks use `payload.devices` / `listsSki` / `allowsDevice`. Device bind: `LicenseDeviceKeystore.ensureForAccount` then `BillingApiClient.bindLicenseDevice` / `listLicenseDevices` / `revokeLicenseDevice`.

Native license path can use FFI against a prebuilt core binary from **`2key-core-sdk`** Releases (`scripts/fetch-binaries.*` + `TWOKEY_CORE_LIB`).

See [retire-billing-dart-sdk.md](../../docs/retire-billing-dart-sdk.md).

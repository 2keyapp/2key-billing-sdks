# Conformance fixtures

Shared test vectors. Dart (`packages/dart/test`) and JavaScript (`packages/javascript/packages/*/src/**/*.test.ts`) must both pass these.

| Path | Purpose |
|------|---------|
| `fixtures/license_payload_v4.json` | License v4 claims (tenant `acme`): direct plan, bundle, ended, satisfying and unknown codes |
| `fixtures/license_payload_v4_org.json` | Second license for the same device, repeating one subscription |
| `fixtures/acme_catalog_export.json` | Host catalog export (`exportVersion` 1) with three hosts |
| `fixtures/license_v4_expected.json` | Expected `LicenseProcessor` sums per case (Dart and JS both run every case) |
| `fixtures/machine_authn_*.json` | Machine enroll HTTP |
| `fixtures/agent_token_*.json` | Agent token mint HTTP |
| `dp-authz/fixtures.json` | AuthZ authorize / subset / actionCovers |

Dart and JavaScript tests load this directory from the repo root. Native core (`2key-core-sdk`) should keep the same vectors.

A renamed claim that only updates one language is a failed PR.

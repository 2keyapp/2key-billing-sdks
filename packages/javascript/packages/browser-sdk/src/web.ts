/**
 * `@2key/browser-sdk/web` — browser-safe entry for web hosts (including
 * no-build pages loading ES modules directly).
 *
 * Exposes AuthN helpers, the billing HTTP client, config and errors only.
 * It never imports `@2key/dp-ts` (which needs `node:crypto`), so unlike the
 * package root it loads in a plain browser. License verification, device keys
 * and DP clients stay on the root / `./billing` / `./dp` entries.
 */
export * from "./auth/index.js";
export {
  BillingApiClient,
  type SyncResult,
  type BootstrapResult,
  type FetchPlansQuery,
  type BindLicenseDeviceInput,
  type BindLicenseDeviceResult,
  type LicenseDevicePlatform,
  type LicenseDeviceSeat,
  type LicenseDeviceSummary,
} from "./billing/api.js";
export { normalizeApiBaseUrl, validateConfig, type SdkConfig } from "./billing/config.js";
export { TwoKeyError, type ErrorCode } from "./billing/errors.js";

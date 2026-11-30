/**
 * Billing client — protocol parity with two-key-core (license, session, plans, usage).
 */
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
} from "./api.js";
export {
  normalizeApiBaseUrl,
  validateConfig,
  type SdkConfig,
} from "./config.js";
export { TwoKeyError, type ErrorCode } from "./errors.js";
export {
  LICENSE_PAYLOAD_VERSION,
  parseLicenseClaims,
  splitLicenses,
  mergeLicenses,
  hasActiveStatus,
  isSubscriptionLive,
  allSubscriptionsEnded,
  organizationPaidSubscriptions,
  isOrganizationManaged,
  licenseListsSki,
  licenseAllowsDevice,
  LicenseProcessor,
  type LicenseProcessorOptions,
  type LicensePayload,
  type LicenseSubscription,
  type PayingParty,
  type LicenseUsingParty,
  type LicenseDeviceClaim,
} from "./license.js";
export { verifyLicenseJwt, verifyLicenseJwts } from "./verify.js";
export {
  BrowserSessionManager,
  localStorageSessionStore,
  memorySessionStore,
  type AccountSession,
  type SessionStore,
} from "./session.js";
export {
  parsePlan,
  parsePlanOfferingLink,
  type BillingInterval,
  type Plan,
  type PlanOfferingLink,
} from "./catalog.js";
export {
  CATALOG_EXPORT_VERSION,
  OfferingCatalog,
  hostSellsOffering,
  hostLicensesPlatform,
  type CatalogHost,
  type CatalogProduct,
  type CatalogResource,
  type CatalogOffering,
  type CatalogPlan,
  type CatalogPricing,
} from "./offering-catalog.js";
export {
  LicenseDeviceKeystore,
  withFriendlyName,
  exportDevicePaste,
  type LicenseDeviceIdentity,
} from "./device.js";
export {
  BillingClient,
  createBillingClient,
  DEFAULT_LICENSE_POLL_MS,
  ONLINE_LICENSE_SYNC_ENABLED,
  type CreateBillingClientOptions,
} from "./client.js";
export {
  reportUsage,
  type UsageReportRequest,
  type UsageReportResult,
} from "./usage.js";

/**
 * @2key/browser-sdk — unified browser client for AuthN + AuthZ + Billing.
 *
 * Native parity lives in private `2key-core-sdk` (Rust). This package is the
 * TypeScript / browser behavioral reference with the same product surface.
 *
 * Prefer subpath imports when you only need one pillar:
 * - `@2key/browser-sdk/auth` — AuthN adapters
 * - `@2key/browser-sdk/billing` — Billing (license, session, plans, usage)
 * - `@2key/browser-sdk/authorize` — pure AuthZ algebra
 * - `@2key/browser-sdk/dp` — DP Admin / Device / Machine AuthN HTTP
 */

// AuthN
export {
  acquireApiToken,
  acquireUsingPartyApiToken,
  bindOrganization,
  exchangeOneTimeToken,
  portalHandoffUrl,
  authBaseUrl,
  officeSocialStartUrl,
  portalPathUrl,
  resolvedPortalBaseUrl,
  shopUrl,
  socialSignInUrl,
  signInWithEmail,
  signUpWithEmail,
  fetchOAuthProviders,
  PERSONAL_ORG_SLUG,
  type AcquireApiTokenResult,
  type AuthSessionOpts,
  type BindOrganizationResult,
  type EmailAuthResult,
  type EmailAuthUser,
  type OAuthProviderInfo,
  type OAuthProvidersDocument,
} from "./auth/index.js";

// Billing
export {
  BillingApiClient,
  createBillingClient,
  BillingClient,
  DEFAULT_LICENSE_POLL_MS,
  normalizeApiBaseUrl,
  validateConfig,
  TwoKeyError,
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
  verifyLicenseJwt,
  verifyLicenseJwts,
  BrowserSessionManager,
  LicenseDeviceKeystore,
  exportDevicePaste,
  ONLINE_LICENSE_SYNC_ENABLED,
  localStorageSessionStore,
  memorySessionStore,
  parsePlan,
  parsePlanOfferingLink,
  reportUsage,
  type SdkConfig,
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
  type ErrorCode,
  type LicensePayload,
  type LicenseSubscription,
  type LicenseProcessorOptions,
  type LicenseUsingParty,
  type LicenseDeviceClaim,
  type PayingParty,
  type LicenseDeviceIdentity,
  type SyncResult,
  type BootstrapResult,
  type FetchPlansQuery,
  type AccountSession,
  type SessionStore,
  type Plan,
  type PlanOfferingLink,
  type BillingInterval,
  type LicenseDeviceSeat,
  type LicenseDeviceSummary,
  type UsageReportRequest,
  type UsageReportResult,
} from "./billing/index.js";

// AuthZ (pure algebra — same fixtures as Rust dp-rust)
export {
  actionCovers,
  assertAuthorized,
  assertSubset,
  authorize,
  dnsPrefixSubset,
  enforceLocally,
  expandProfile,
} from "@2key/dp-authorize";
export type {
  AuthorizeResult,
  EnforceInput,
  Resource,
  ScopeMap,
  SubsetResult,
} from "@2key/dp-authorize";

// DP clients + presentation (machine / admin)
export {
  createAdminClient,
  createEnrollClient,
  createMachineAuthnClient,
  createAgentTokenClient,
  attachPlatformCosign,
  verifyCredentialSignature,
  createDeviceIdentity,
  verifyPresentedCredential,
  generateEd25519KeyPair,
  randomLocalId,
  createInBandCredentialPresenter,
  parseDpCredentialFrame,
  DP_CREDENTIAL_FRAME_TYPE,
} from "@2key/dp-ts";
export type {
  AdminClient,
  AdminClientOptions,
  EnrollClient,
  EnrollClientOptions,
  EnrollDeviceParams,
  EnrollDeviceResult,
  KickstartRequest,
  MachineAuthnClient,
  MachineAuthnClientOptions,
  AgentTokenClient,
  AgentTokenClientOptions,
  AgentTokenMintRequest,
  AgentTokenMintResponse,
  KeyPairMaterial,
  CredentialPresenter,
  DeviceIdentity,
  DpCredentialFrame,
  MtlsClientMaterial,
  PepConnector,
  PepSession,
  CapabilityCredential,
  CapabilitySet,
  CatalogSeed,
} from "@2key/dp-ts";

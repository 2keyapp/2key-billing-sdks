/**
 * AuthN client adapters for the browser (Better Auth cookie / redirect).
 * Engine stays in the better-auth fork; this is the host-facing client surface.
 */
export {
  acquireApiToken,
  acquireUsingPartyApiToken,
  bindOrganization,
  exchangeOneTimeToken,
  generateOneTimeToken,
  isOrgSlugRequiredBody,
  portalHandoffUrl,
  portalUrlSignedIn,
  signOut,
  PERSONAL_ORG_SLUG,
  PORTAL_HANDOFF_PATH,
  type AcquireApiTokenResult,
  type AuthSessionOpts,
  type BindOrganizationResult,
} from "./auth.js";
export {
  AUTH_TOKEN_HEADER,
  captureAuthSessionToken,
  clearAuthSessionToken,
  readAuthSessionToken,
  saveAuthSessionToken,
} from "./auth-session-store.js";
export {
  authBaseUrl,
  officeSocialStartUrl,
  portalLoginUrl,
  portalPathUrl,
  PORTAL_LOGIN_PATH,
  resolvedPortalBaseUrl,
  shopUrl,
  socialSignInUrl,
} from "./portal.js";
export {
  signInWithEmail,
  signUpWithEmail,
  fetchOAuthProviders,
  type EmailAuthResult,
  type EmailAuthUser,
  type OAuthProviderInfo,
  type OAuthProvidersDocument,
} from "./email.js";

import { validateConfig, type SdkConfig } from "../billing/config.js";

const SESSION_KEY_SUFFIX = "ba-session-token";

function storageKey(config: SdkConfig): string {
  return `${validateConfig(config).storagePrefix}:${SESSION_KEY_SUFFIX}`;
}

function memoryStore(): Storage | null {
  try {
    if (typeof localStorage === "undefined") {
      return null;
    }
    return localStorage;
  } catch {
    return null;
  }
}

/** Persist the Better Auth session token for cookie-free hosts (Outlook). */
export function saveAuthSessionToken(config: SdkConfig, token: string): void {
  const store = memoryStore();
  if (!store) {
    return;
  }
  store.setItem(storageKey(config), token);
}

/** Read a previously saved Better Auth session token. */
export function readAuthSessionToken(config: SdkConfig): string {
  const store = memoryStore();
  if (!store) {
    return "";
  }
  return store.getItem(storageKey(config)) ?? "";
}

/** Drop the saved Better Auth session token. */
export function clearAuthSessionToken(config: SdkConfig): void {
  const store = memoryStore();
  store?.removeItem(storageKey(config));
}

/** Response header the Better Auth bearer plugin uses to hand out the session token. */
export const AUTH_TOKEN_HEADER = "set-auth-token";

/**
 * Save the session token from a Better Auth response's `set-auth-token`
 * header (bearer plugin), if present. A host on another site never gets the
 * `SameSite=Lax` session cookie back, so the bearer is what keeps it signed in.
 * The billing server must list the header in `Access-Control-Expose-Headers`
 * (the bearer plugin does) or the browser hides it.
 *
 * @returns the saved token, or `""` when the response carried none.
 */
export function captureAuthSessionToken(
  config: SdkConfig,
  res: Pick<Response, "headers"> | null | undefined,
): string {
  const token = res?.headers?.get(AUTH_TOKEN_HEADER)?.trim() ?? "";
  if (token) {
    saveAuthSessionToken(config, token);
  }
  return token;
}

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import * as web from "./web.ts";

const here = dirname(fileURLToPath(import.meta.url));

/** Follow relative imports from `entry`; collect bare (package / node:) specifiers. */
function externalImports(entry: string): Set<string> {
  const seen = new Set<string>();
  const external = new Set<string>();
  const stack = [entry];
  const re = /(?:import|export)\s+(?:type\s+)?(?:[^"';]*?\s+from\s+)?["']([^"']+)["']/g;
  while (stack.length) {
    const file = stack.pop()!;
    if (seen.has(file)) continue;
    seen.add(file);
    const src = readFileSync(file, "utf8");
    for (const m of src.matchAll(re)) {
      // Type-only imports are erased at build time.
      if (/^(?:import|export)\s+type\s/.test(m[0])) continue;
      const spec = m[1]!;
      if (spec.startsWith(".")) {
        stack.push(resolve(dirname(file), spec.replace(/\.js$/, ".ts")));
      } else {
        external.add(spec);
      }
    }
  }
  return external;
}

test("web entry never reaches dp-ts or node: builtins", () => {
  const ext = externalImports(resolve(here, "web.ts"));
  assert.deepEqual([...ext], []);
});

test("web entry exposes auth, billing API client, config and errors", () => {
  for (const name of [
    "acquireApiToken",
    "acquireUsingPartyApiToken",
    "bindOrganization",
    "exchangeOneTimeToken",
    "generateOneTimeToken",
    "signOut",
    "portalHandoffUrl",
    "portalUrlSignedIn",
    "portalLoginUrl",
    "captureAuthSessionToken",
    "saveAuthSessionToken",
    "readAuthSessionToken",
    "clearAuthSessionToken",
    "signInWithEmail",
    "signUpWithEmail",
    "fetchOAuthProviders",
    "BillingApiClient",
    "validateConfig",
    "normalizeApiBaseUrl",
    "TwoKeyError",
  ]) {
    assert.equal(typeof (web as Record<string, unknown>)[name], "function", name);
  }
  assert.equal("createBillingClient" in web, false);
  assert.equal("verifyLicenseJwt" in web, false);
  assert.equal("generateEd25519KeyPair" in web, false);
});

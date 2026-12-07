import assert from "node:assert/strict";
import { beforeEach, test } from "node:test";
import {
  acquireApiToken,
  bindOrganization,
  generateOneTimeToken,
  portalHandoffUrl,
  portalUrlSignedIn,
  signOut,
} from "./auth.ts";
import {
  captureAuthSessionToken,
  readAuthSessionToken,
  saveAuthSessionToken,
} from "./auth-session-store.ts";
import { signInWithEmail, signUpWithEmail } from "./email.ts";
import { portalLoginUrl } from "./portal.ts";
import { TwoKeyError } from "../billing/errors.ts";

// Minimal Storage so the session store works under Node.
const backing = new Map<string, string>();
Object.defineProperty(globalThis, "localStorage", {
  configurable: true,
  value: {
    getItem: (k: string) => (backing.has(k) ? backing.get(k)! : null),
    setItem: (k: string, v: string) => void backing.set(k, String(v)),
    removeItem: (k: string) => void backing.delete(k),
    clear: () => backing.clear(),
    key: (i: number) => [...backing.keys()][i] ?? null,
    get length() {
      return backing.size;
    },
  } satisfies Storage,
});

beforeEach(() => backing.clear());

const cfg = {
  apiBaseUrl: "https://billing.example.com",
  portalBaseUrl: "https://portal.example.com",
  publicKeyPem: "x",
  storagePrefix: "auth-session-test",
};

function json(body: unknown, status = 200, headers: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...headers },
  });
}

// --- 1. handoff URL uses the portal's param names -------------------------

test("portalHandoffUrl uses token/redirect/slug, as the portal reads them", () => {
  const url = new URL(
    portalHandoffUrl(cfg, { redirectPath: "/subscriptions", ott: "ott-1", slug: "acme" }),
  );
  assert.equal(url.origin + url.pathname, "https://portal.example.com/auth/handoff");
  assert.equal(url.searchParams.get("token"), "ott-1");
  assert.equal(url.searchParams.get("redirect"), "/subscriptions");
  assert.equal(url.searchParams.get("slug"), "acme");
  assert.equal(url.searchParams.has("ott"), false);
});

test("portalHandoffUrl prefixes redirect and keeps reserved params over query", () => {
  const url = new URL(
    portalHandoffUrl(cfg, {
      redirectPath: "devices",
      ott: "real",
      query: { token: "spoof", utm: "x" },
    }),
  );
  assert.equal(url.searchParams.get("redirect"), "/devices");
  assert.equal(url.searchParams.get("token"), "real");
  assert.equal(url.searchParams.get("utm"), "x");
  assert.equal(url.searchParams.has("slug"), false);
});

test("portalLoginUrl points at /login with redirect", () => {
  assert.equal(
    portalLoginUrl(cfg, { redirectPath: "/subscriptions" }),
    "https://portal.example.com/login?redirect=%2Fsubscriptions",
  );
  assert.equal(portalLoginUrl(cfg), "https://portal.example.com/login");
});

// --- 2. new auth helpers ---------------------------------------------------

test("generateOneTimeToken GETs generate with saved bearer and credentials", async () => {
  saveAuthSessionToken(cfg, "sess-1");
  const fetchImpl: typeof fetch = async (input, init) => {
    assert.equal(String(input), "https://billing.example.com/api/auth/one-time-token/generate");
    assert.equal(init?.method, "GET");
    assert.equal(init?.credentials, "include");
    assert.equal(new Headers(init?.headers).get("Authorization"), "Bearer sess-1");
    return json({ token: "ott-xyz" });
  };
  assert.equal(await generateOneTimeToken(cfg, { fetchImpl }), "ott-xyz");
});

test("generateOneTimeToken maps 401 and a missing token", async () => {
  await assert.rejects(
    () => generateOneTimeToken(cfg, { fetchImpl: async () => json({ message: "no" }, 401) }),
    (e: unknown) => e instanceof TwoKeyError && e.code === "unauthorized",
  );
  await assert.rejects(
    () => generateOneTimeToken(cfg, { fetchImpl: async () => json({}) }),
    (e: unknown) => e instanceof TwoKeyError && e.code === "invalid_response",
  );
});

test("signOut POSTs sign-out with bearer then clears the saved token", async () => {
  saveAuthSessionToken(cfg, "sess-2");
  const calls: string[] = [];
  const fetchImpl: typeof fetch = async (input, init) => {
    calls.push(`${init?.method} ${String(input)}`);
    assert.equal(init?.credentials, "include");
    assert.equal(new Headers(init?.headers).get("Authorization"), "Bearer sess-2");
    return json({ success: true });
  };
  await signOut(cfg, { fetchImpl });
  assert.deepEqual(calls, ["POST https://billing.example.com/api/auth/sign-out"]);
  assert.equal(readAuthSessionToken(cfg), "");
});

test("signOut clears the token on 401 and on network failure", async () => {
  saveAuthSessionToken(cfg, "stale");
  await signOut(cfg, { fetchImpl: async () => json({}, 401) });
  assert.equal(readAuthSessionToken(cfg), "");

  saveAuthSessionToken(cfg, "stale");
  await assert.rejects(
    () =>
      signOut(cfg, {
        fetchImpl: async () => {
          throw new Error("offline");
        },
      }),
    (e: unknown) => e instanceof TwoKeyError && e.code === "network",
  );
  assert.equal(readAuthSessionToken(cfg), "");
});

test("portalUrlSignedIn returns a handoff URL carrying a fresh OTT", async () => {
  saveAuthSessionToken(cfg, "sess-3");
  const fetchImpl: typeof fetch = async (input) => {
    assert.match(String(input), /\/one-time-token\/generate$/);
    return json({ token: "ott-signed" });
  };
  const url = new URL(
    await portalUrlSignedIn(cfg, { redirectPath: "/subscriptions", slug: "me", fetchImpl }),
  );
  assert.equal(url.pathname, "/auth/handoff");
  assert.equal(url.searchParams.get("token"), "ott-signed");
  assert.equal(url.searchParams.get("redirect"), "/subscriptions");
  assert.equal(url.searchParams.get("slug"), "me");
});

test("portalUrlSignedIn falls back to login when there is no session", async () => {
  const url = await portalUrlSignedIn(cfg, {
    redirectPath: "/subscriptions",
    fetchImpl: async () => json({ message: "Unauthorized" }, 401),
  });
  assert.equal(url, "https://portal.example.com/login?redirect=%2Fsubscriptions");
});

test("portalUrlSignedIn rethrows network errors", async () => {
  await assert.rejects(
    () =>
      portalUrlSignedIn(cfg, {
        redirectPath: "/x",
        fetchImpl: async () => {
          throw new Error("offline");
        },
      }),
    (e: unknown) => e instanceof TwoKeyError && e.code === "network",
  );
});

// --- set-auth-token capture ------------------------------------------------

test("captureAuthSessionToken saves the bearer header only when present", () => {
  assert.equal(captureAuthSessionToken(cfg, json({})), "");
  assert.equal(readAuthSessionToken(cfg), "");
  assert.equal(captureAuthSessionToken(cfg, json({}, 200, { "set-auth-token": "hdr" })), "hdr");
  assert.equal(readAuthSessionToken(cfg), "hdr");
});

test("signInWithEmail saves set-auth-token and later calls send it", async () => {
  const fetchImpl: typeof fetch = async (input, init) => {
    const url = String(input);
    if (url.endsWith("/sign-in/email")) {
      return json({ user: { id: "u1" } }, 200, { "set-auth-token": "from-sign-in" });
    }
    assert.match(url, /\/api\/auth\/token$/);
    assert.equal(new Headers(init?.headers).get("Authorization"), "Bearer from-sign-in");
    return json({ token: "jwt" });
  };
  await signInWithEmail(cfg, { email: "a@b.com", password: "pw", fetchImpl });
  assert.equal(readAuthSessionToken(cfg), "from-sign-in");
  assert.equal((await acquireApiToken(cfg, { fetchImpl })).token, "jwt");
});

test("signUpWithEmail saves set-auth-token", async () => {
  await signUpWithEmail(cfg, {
    email: "a@b.com",
    password: "pw",
    name: "Ada",
    fetchImpl: async () => json({ user: { id: "u2" } }, 200, { "set-auth-token": "from-sign-up" }),
  });
  assert.equal(readAuthSessionToken(cfg), "from-sign-up");
});

test("failed sign-in does not save a header token", async () => {
  await assert.rejects(() =>
    signInWithEmail(cfg, {
      email: "a@b.com",
      password: "bad",
      fetchImpl: async () => json({ message: "bad" }, 401, { "set-auth-token": "nope" }),
    }),
  );
  assert.equal(readAuthSessionToken(cfg), "");
});

test("bindOrganization and acquireApiToken save a rotated set-auth-token", async () => {
  saveAuthSessionToken(cfg, "old");
  await bindOrganization(cfg, "me", {
    fetchImpl: async () =>
      json({ organizationId: "o1", slug: "me", name: "Me", role: "owner" }, 200, {
        "set-auth-token": "after-bind",
      }),
  });
  assert.equal(readAuthSessionToken(cfg), "after-bind");

  await acquireApiToken(cfg, {
    fetchImpl: async () => json({ token: "jwt" }, 200, { "set-auth-token": "after-token" }),
  });
  assert.equal(readAuthSessionToken(cfg), "after-token");
});

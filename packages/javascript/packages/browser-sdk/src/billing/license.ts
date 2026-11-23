/**
 * License payload v4: verified claims, multi-license merge, and the
 * `LicenseProcessor` that adds up live subscriptions. Same behaviour as the
 * Dart `BillingTokenPayload` / `LicenseProcessor`.
 */
import { TwoKeyError } from "./errors.js";
import type { OfferingCatalog } from "./offering-catalog.js";

/** The only license payload version this SDK reads. */
export const LICENSE_PAYLOAD_VERSION = 4;

export type PayingParty = {
  id: string;
  billingEmail: string;
  organizationName: string;
};

export type LicenseUsingParty = {
  identityProvider: string;
  identitySubject: string;
  /** Organization membership this license belongs to. Absent on an identity-wide snapshot. */
  memberId?: string;
  email?: string;
};

export type LicenseDeviceClaim = {
  ski: string;
  deviceId: string;
  platform?: string;
  friendlyName?: string;
};

/**
 * One subscription on a license, with what it grants. `offerings` and
 * `resources` are already multiplied by the server; clients only add them up.
 */
export type LicenseSubscription = {
  subscriptionId: string;
  /** Differs from the license `payingParty.id` when an organization pays. */
  payingPartyId: string;
  product: { code: string; name: string };
  plan: { code: string; name: string; isBundle: boolean };
  quantity: number;
  status: string;
  billingInterval: string;
  validFromUnix: number;
  /** End of the current period (unix seconds). After it the subscription is not counted. */
  validUntilUnix: number;
  /** Offering code → granted units. */
  offerings: Readonly<Record<string, number>>;
  /** Resource key → granted amount. */
  resources: Readonly<Record<string, number>>;
};

export type LicensePayload = {
  payloadVersion: typeof LICENSE_PAYLOAD_VERSION;
  issuer?: string;
  audience?: string;
  issuedAtUnix?: number;
  payingParty: PayingParty;
  usingParty: LicenseUsingParty;
  /** Every device the license covers. */
  devices: LicenseDeviceClaim[];
  subscriptions: LicenseSubscription[];
};

function malformed(message: string): never {
  throw new TwoKeyError("license_malformed", message);
}

function obj(raw: unknown, label: string): Record<string, unknown> {
  if (raw == null || typeof raw !== "object" || Array.isArray(raw)) {
    malformed(`${label} object required`);
  }
  return raw as Record<string, unknown>;
}

/** Non-empty id as a string; billing ids may arrive as strings or numbers. */
function idString(v: unknown): string | undefined {
  if (typeof v === "string") {
    const t = v.trim();
    return t === "" ? undefined : t;
  }
  if (typeof v === "number" && Number.isFinite(v)) return String(v);
  return undefined;
}

function int(v: unknown): number | undefined {
  return typeof v === "number" && Number.isFinite(v) ? Math.trunc(v) : undefined;
}

function amounts(raw: unknown, label: string, integer: boolean): Record<string, number> {
  const out: Record<string, number> = {};
  for (const [k, v] of Object.entries(obj(raw, label))) {
    if (typeof v !== "number" || !Number.isFinite(v)) malformed(`${label}.${k} must be a number`);
    out[k] = integer ? Math.trunc(v) : v;
  }
  return out;
}

function parseSubscription(raw: unknown, index: number): LicenseSubscription {
  const m = obj(raw, `subscriptions[${index}]`);
  const requireId = (key: string) => idString(m[key]) ?? malformed(`subscriptions[].${key} required`);
  const requireInt = (key: string) =>
    int(m[key]) ?? malformed(`subscriptions[].${key} required (number)`);
  const product = obj(m.product, "subscriptions[].product");
  const plan = obj(m.plan, "subscriptions[].plan");
  const productCode = idString(product.code) ?? malformed("subscriptions[].product.code required");
  const planCode = idString(plan.code) ?? malformed("subscriptions[].plan.code required");
  return {
    subscriptionId: requireId("subscription_id"),
    payingPartyId: requireId("paying_party_id"),
    product: {
      code: productCode,
      name: typeof product.name === "string" ? product.name : productCode,
    },
    plan: {
      code: planCode,
      name: typeof plan.name === "string" ? plan.name : planCode,
      isBundle: plan.is_bundle === true,
    },
    quantity: requireInt("quantity"),
    status: requireId("status"),
    billingInterval: idString(m.billing_interval) ?? "",
    validFromUnix: requireInt("valid_from"),
    validUntilUnix: requireInt("valid_until"),
    offerings: amounts(m.offerings, "subscriptions[].offerings", true),
    resources: amounts(m.resources, "subscriptions[].resources", false),
  };
}

function parseDevice(raw: unknown, index: number): LicenseDeviceClaim {
  const m = obj(raw, `devices[${index}]`);
  const ski = typeof m.ski === "string" && m.ski !== "" ? m.ski : malformed("devices[].ski required");
  const friendly = typeof m.friendly_name === "string" ? m.friendly_name.trim() : "";
  return {
    ski,
    deviceId: idString(m.device_id) ?? "",
    platform: typeof m.platform === "string" && m.platform ? m.platform : undefined,
    friendlyName: friendly || undefined,
  };
}

/**
 * Parse verified license claims. Throws `TwoKeyError("license_malformed")`
 * when a field is missing or `payload_version` is not 4.
 */
export function parseLicenseClaims(claims: unknown): LicensePayload {
  const m = obj(claims, "license payload");
  const version = int(m.payload_version);
  if (version === undefined) malformed("payload_version (number) required");
  if (version !== LICENSE_PAYLOAD_VERSION) {
    malformed(
      `Unsupported license payload_version ${version}; this SDK reads version ${LICENSE_PAYLOAD_VERSION} only. Get a new license from the billing portal.`,
    );
  }
  const pp = obj(m.paying_party, "paying_party");
  const up = obj(m.using_party, "using_party");
  if (!Array.isArray(m.subscriptions)) malformed("subscriptions array required");
  if (!Array.isArray(m.devices)) malformed("devices array required");
  const billingEmail = pp.billing_email;
  if (typeof billingEmail !== "string") malformed("paying_party.billing_email required");
  const identityProvider = idString(up.identity_provider);
  const identitySubject = idString(up.identity_subject);
  if (!identityProvider) malformed("using_party.identity_provider required");
  if (!identitySubject) malformed("using_party.identity_subject required");
  return {
    payloadVersion: LICENSE_PAYLOAD_VERSION,
    issuer: typeof m.iss === "string" ? m.iss : undefined,
    audience: typeof m.aud === "string" ? m.aud : undefined,
    issuedAtUnix: int(m.iat),
    payingParty: {
      id: idString(pp.id) ?? malformed("paying_party.id required"),
      billingEmail,
      organizationName: typeof pp.organization_name === "string" ? pp.organization_name : "",
    },
    usingParty: {
      identityProvider,
      identitySubject,
      memberId: idString(up.member_id),
      email: typeof up.email === "string" && up.email ? up.email : undefined,
    },
    devices: m.devices.map(parseDevice),
    subscriptions: m.subscriptions.map(parseSubscription),
  };
}

/** License keys in pasted or stored text: one signed license per line. */
export function splitLicenses(text: string): string[] {
  return text.split(/\s+/).filter((part) => part !== "");
}

/**
 * One view over several verified licenses for the same device (billing signs
 * one per organization membership). Subscriptions are joined in order and a
 * repeated `subscriptionId` keeps the first; devices are deduplicated by SKI;
 * paying party, using party and issuer fields come from the first license.
 */
export function mergeLicenses(payloads: readonly LicensePayload[]): LicensePayload {
  const first = payloads[0];
  if (!first) throw new TwoKeyError("license_malformed", "At least one license is required");
  if (payloads.length === 1) return first;
  const seenSubs = new Set<string>();
  const seenSkis = new Set<string>();
  return {
    ...first,
    subscriptions: payloads
      .flatMap((p) => p.subscriptions)
      .filter((s) => !seenSubs.has(s.subscriptionId) && !!seenSubs.add(s.subscriptionId)),
    devices: payloads
      .flatMap((p) => p.devices)
      .filter((d) => !seenSkis.has(d.ski) && !!seenSkis.add(d.ski)),
  };
}

function currentUnix(): number {
  return Math.floor(Date.now() / 1000);
}

/** Status is `active` or `trialing`. */
export function hasActiveStatus(sub: LicenseSubscription): boolean {
  const s = sub.status.toLowerCase();
  return s === "active" || s === "trialing";
}

/** Counted at [nowUnix]: active or trialing, and `validUntil` after now. */
export function isSubscriptionLive(sub: LicenseSubscription, nowUnix: number = currentUnix()): boolean {
  return hasActiveStatus(sub) && sub.validUntilUnix > nowUnix;
}

/**
 * True when the license has subscriptions and every one has ended. A license
 * with one subscription not ended is usable; ended ones are just not counted.
 */
export function allSubscriptionsEnded(payload: LicensePayload, nowUnix: number = currentUnix()): boolean {
  return (
    payload.subscriptions.length > 0 && payload.subscriptions.every((s) => s.validUntilUnix <= nowUnix)
  );
}

/** Subscriptions an organization pays for (paying party is not the holder's own). */
export function organizationPaidSubscriptions(payload: LicensePayload): LicenseSubscription[] {
  return payload.subscriptions.filter((s) => s.payingPartyId !== payload.payingParty.id);
}

/** Every subscription is paid by an organization (and there is at least one). */
export function isOrganizationManaged(payload: LicensePayload): boolean {
  return (
    payload.subscriptions.length > 0 &&
    organizationPaidSubscriptions(payload).length === payload.subscriptions.length
  );
}

/** True when [ski] is one of the license devices. */
export function licenseListsSki(payload: LicensePayload | null | undefined, ski: string): boolean {
  const needle = ski.trim();
  if (!payload || !needle) return false;
  return payload.devices.some((d) => d.ski === needle);
}

/** True when [ski] is listed, or no device is bound yet. */
export function licenseAllowsDevice(payload: LicensePayload, ski: string): boolean {
  return payload.devices.length === 0 || licenseListsSki(payload, ski);
}

export type LicenseProcessorOptions = {
  /** Drops codes this catalog does not know (fail closed). */
  catalog?: OfferingCatalog;
  /** Current unix seconds; defaults to the system clock. */
  clock?: () => number;
};

/**
 * Sums and gates over a verified license. Only live subscriptions count
 * (status `active` or `trialing`, `validUntil` after now). With a catalog,
 * unknown plan/offering/resource codes are dropped and offerings whose
 * `settings.satisfiesOfferings` list a code count toward it in
 * `offeringCount`, `holds`, `sources` and `expiryFor`. Results follow the
 * clock on every call.
 */
export class LicenseProcessor {
  readonly payload: LicensePayload;
  readonly catalog?: OfferingCatalog;
  private readonly clock: () => number;

  constructor(payload: LicensePayload, opts: LicenseProcessorOptions = {}) {
    this.payload = payload;
    this.catalog = opts.catalog;
    this.clock = opts.clock ?? currentUnix;
  }

  get nowUnix(): number {
    return this.clock();
  }

  /** Subscriptions counted now, in license order. */
  liveSubscriptions(): LicenseSubscription[] {
    const now = this.clock();
    return this.payload.subscriptions.filter((s) => isSubscriptionLive(s, now));
  }

  /** Plan code → Σ quantity over live subscriptions. */
  plans(): Record<string, number> {
    const out: Record<string, number> = {};
    for (const s of this.liveSubscriptions()) {
      if (!this.knowsPlan(s.plan.code)) continue;
      out[s.plan.code] = (out[s.plan.code] ?? 0) + s.quantity;
    }
    return out;
  }

  /** Offering code → Σ granted units over live subscriptions. */
  offerings(): Record<string, number> {
    const out: Record<string, number> = {};
    for (const s of this.liveSubscriptions()) {
      for (const [code, units] of Object.entries(s.offerings)) {
        if (!this.knowsOffering(code)) continue;
        out[code] = (out[code] ?? 0) + units;
      }
    }
    return out;
  }

  /** Resource key → Σ granted amount over live subscriptions. */
  resources(): Record<string, number> {
    const out: Record<string, number> = {};
    for (const s of this.liveSubscriptions()) {
      for (const [key, amount] of Object.entries(s.resources)) {
        if (!this.knowsResource(key)) continue;
        out[key] = (out[key] ?? 0) + amount;
      }
    }
    return out;
  }

  /** Units granted for [code] plus units of every offering that satisfies it. */
  offeringCount(code: string): number {
    const totals = this.offerings();
    return this.countingCodes(code).reduce(
      (sum, c) => sum + (Object.hasOwn(totals, c) ? (totals[c] ?? 0) : 0),
      0,
    );
  }

  /** Σ granted amount of resource [key] (0 when none). */
  resourceAmount(key: string): number {
    const totals = this.resources();
    return Object.hasOwn(totals, key) ? (totals[key] ?? 0) : 0;
  }

  /** A live subscription is on plan [code]. */
  holdsPlan(code: string): boolean {
    const totals = this.plans();
    return Object.hasOwn(totals, code) && (totals[code] ?? 0) > 0;
  }

  /** At least one unit of offering [code], directly or through a satisfying offering. */
  holds(code: string): boolean {
    return this.offeringCount(code) >= 1;
  }

  /**
   * Live subscriptions granting [offeringCode] (directly or through a
   * satisfying offering), in license order. `plan.code` / `plan.isBundle`
   * tell "through a bundle" from "bought on its own".
   */
  sources(offeringCode: string): LicenseSubscription[] {
    const codes = this.countingCodes(offeringCode);
    return this.liveSubscriptions().filter((s) =>
      codes.some(
        (c) => this.knowsOffering(c) && Object.hasOwn(s.offerings, c) && (s.offerings[c] ?? 0) > 0,
      ),
    );
  }

  /** Latest `validUntilUnix` among `sources(offeringCode)`; null if none. */
  expiryFor(offeringCode: string): number | null {
    let latest: number | null = null;
    for (const s of this.sources(offeringCode)) {
      if (latest === null || s.validUntilUnix > latest) latest = s.validUntilUnix;
    }
    return latest;
  }

  private countingCodes(code: string): string[] {
    return [code, ...(this.catalog?.satisfiedBy(code) ?? [])];
  }

  private knowsPlan(code: string): boolean {
    return this.catalog?.knowsPlan(code) ?? true;
  }

  private knowsOffering(code: string): boolean {
    return this.catalog?.knowsOffering(code) ?? true;
  }

  private knowsResource(key: string): boolean {
    return this.catalog?.knowsResource(key) ?? true;
  }
}

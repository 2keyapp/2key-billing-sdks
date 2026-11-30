/** Billing interval values accepted and returned by `/api/v1/plans`. */
export type BillingInterval = "monthly" | "quarterly" | "annual";

/** One offering composed into a plan, with its count in the plan. */
export type PlanOfferingLink = {
  planId: string;
  offeringId: string;
  offeringCode: string;
  displayName: string;
  productId: string;
  productCode: string;
  /** Units of this offering in one plan. */
  unitsPerPlan: number;
  /** Billing rules in the seed's camelCase shape. */
  settings: Record<string, unknown>;
  /** Amount of each resource one unit of the offering grants. */
  resources: Record<string, number>;
  isActive: boolean;
};

/**
 * Public plan from `GET /api/v1/plans`. Ids are bigints that billing
 * serialises as decimal strings.
 */
export type Plan = {
  id: string;
  /** The merchant's stable plan code (unique in the catalog); also the portal shop slug. */
  code: string;
  productId: string;
  productCode: string;
  productName?: string;
  name: string;
  description?: string;
  trialDays?: number;
  billingInterval: BillingInterval | string;
  basePrice: number;
  currency: string;
  /** Announced in the shop without a price (with `isActive` false). */
  comingSoon: boolean;
  /** Offerings composed into this plan, with units. */
  offerings: PlanOfferingLink[];
  /** More than one offering. */
  isBundle: boolean;
  /** Has an offering that requires nothing: its subscription is a seat. */
  isBase: boolean;
  /** Every offering requires something: added to a seat. */
  isAddOn: boolean;
  isActive: boolean;
};

function asId(value: unknown): string {
  if (typeof value === "string") return value;
  if (typeof value === "number" && Number.isFinite(value)) return String(Math.trunc(value));
  if (typeof value === "bigint") return value.toString();
  return "";
}

function asNumber(value: unknown): number {
  if (typeof value === "number" && Number.isFinite(value)) return value;
  if (typeof value === "string") {
    const n = Number.parseFloat(value);
    return Number.isFinite(n) ? n : 0;
  }
  return 0;
}

function asString(value: unknown): string {
  return typeof value === "string" ? value : "";
}

function asRecord(value: unknown): Record<string, unknown> {
  return value && typeof value === "object" && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {};
}

function asBool(value: unknown, fallback: boolean): boolean {
  return typeof value === "boolean" ? value : fallback;
}

/** Parse one offering link of a plan. */
export function parsePlanOfferingLink(raw: Record<string, unknown>): PlanOfferingLink {
  const resources: Record<string, number> = {};
  for (const [key, v] of Object.entries(asRecord(raw.resources))) {
    if (typeof v === "number" && Number.isFinite(v)) resources[key] = v;
  }
  const units = asNumber(raw.unitsPerPlan);
  return {
    planId: asId(raw.planId),
    offeringId: asId(raw.offeringId),
    offeringCode: asString(raw.offeringCode),
    displayName: asString(raw.displayName),
    productId: asId(raw.productId),
    productCode: asString(raw.productCode),
    unitsPerPlan: units > 0 ? Math.trunc(units) : 1,
    settings: asRecord(raw.settings),
    resources,
    isActive: asBool(raw.isActive, true),
  };
}

/** Parse one plan object as billing serialises it. */
export function parsePlan(raw: Record<string, unknown>): Plan {
  const offerings = Array.isArray(raw.offerings)
    ? raw.offerings
        .filter((o): o is Record<string, unknown> => !!o && typeof o === "object")
        .map(parsePlanOfferingLink)
    : [];
  return {
    id: asId(raw.id),
    code: asString(raw.code),
    productId: asId(raw.productId),
    productCode: asString(raw.productCode),
    productName: typeof raw.productName === "string" ? raw.productName : undefined,
    name: asString(raw.name),
    description: typeof raw.description === "string" ? raw.description : undefined,
    trialDays:
      typeof raw.trialDays === "number" && Number.isFinite(raw.trialDays)
        ? Math.trunc(raw.trialDays)
        : undefined,
    billingInterval: asString(raw.billingInterval),
    basePrice: asNumber(raw.basePrice),
    currency: asString(raw.currency),
    comingSoon: asBool(raw.comingSoon, false),
    offerings,
    isBundle: asBool(raw.isBundle, false),
    isBase: asBool(raw.isBase, false),
    isAddOn: asBool(raw.isAddOn, false),
    isActive: asBool(raw.isActive, true),
  };
}

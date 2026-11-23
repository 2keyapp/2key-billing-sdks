/**
 * Host catalog read from the billing catalog export (`billing-seed export`,
 * `exportVersion` 1).
 *
 * A host bundles that JSON at build time (it never fetches it). The catalog
 * gives names, flags, settings and list prices for the codes a license
 * carries. Passed to `LicenseProcessor`, codes the catalog does not know are
 * dropped (fail closed). `forHost` narrows it to one host's surfaces.
 * Same behaviour as the Dart `OfferingCatalog`.
 */
import { TwoKeyError } from "./errors.js";

export const CATALOG_EXPORT_VERSION = 1;

export type CatalogHost = {
  surfaces: readonly string[];
  excludePlatforms: readonly string[];
  /** Device platforms the host licenses; undefined means all. */
  licensedPlatforms?: readonly string[];
};

export type CatalogProduct = {
  code: string;
  displayName: string;
  description?: string;
  isActive: boolean;
};

export type CatalogResource = {
  key: string;
  productCode: string;
  displayName: string;
  unit: string;
};

export type CatalogOffering = {
  code: string;
  productCode: string;
  displayName: string;
  isActive: boolean;
  /** Resource key → amount one unit grants. */
  resources: Readonly<Record<string, number>>;
  /** Offering settings as exported (seed camelCase), including tenant values. */
  settings: Readonly<Record<string, unknown>>;
  surfaces: readonly string[];
  platforms: readonly string[];
  requiresOfferings: readonly string[];
  satisfiesOfferings: readonly string[];
};

export type CatalogPricing = { currency: string; basePrice: number };

export type CatalogPlan = {
  code: string;
  productCode: string;
  displayName: string;
  description?: string;
  /** False for a plan kept for existing subscriptions but no longer sold. */
  isActive: boolean;
  comingSoon: boolean;
  trialDays: number;
  /** Offering code → units in one plan. */
  offerings: Readonly<Record<string, number>>;
  isBundle: boolean;
  isBase: boolean;
  isAddOn: boolean;
  /** Billing interval (`monthly`, `quarterly`, `annual`) → list price. */
  pricings: Readonly<Record<string, CatalogPricing>>;
};

type CatalogParts = {
  surfaces: readonly string[];
  platforms: readonly string[];
  hosts: Readonly<Record<string, CatalogHost>>;
  products: Readonly<Record<string, CatalogProduct>>;
  offerings: Readonly<Record<string, CatalogOffering>>;
  plans: Readonly<Record<string, CatalogPlan>>;
  resources: Readonly<Record<string, CatalogResource>>;
  hostKey?: string;
};

function fail(message: string): never {
  throw new TwoKeyError("config", `catalog ${message}`);
}

function obj(raw: unknown, label: string): Record<string, unknown> {
  if (raw == null || typeof raw !== "object" || Array.isArray(raw)) {
    fail(`${label} must be an object`);
  }
  return raw as Record<string, unknown>;
}

function strings(raw: unknown, label: string): string[] {
  if (raw == null) return [];
  if (!Array.isArray(raw) || raw.some((v) => typeof v !== "string")) {
    fail(`${label} must be an array of strings`);
  }
  return [...(raw as string[])];
}

function str(raw: unknown): string | undefined {
  return typeof raw === "string" && raw !== "" ? raw : undefined;
}

function numbers(raw: unknown, label: string): Record<string, number> {
  const out: Record<string, number> = {};
  for (const [k, v] of Object.entries(obj(raw ?? {}, label))) {
    if (typeof v !== "number" || !Number.isFinite(v)) fail(`${label}.${k} must be a number`);
    out[k] = v;
  }
  return out;
}

function own<T>(map: Readonly<Record<string, T>>, key: string): T | undefined {
  return Object.hasOwn(map, key) ? map[key] : undefined;
}

/** True when [host] sells [offering]: a surface matches and its platforms are not all excluded. */
export function hostSellsOffering(host: CatalogHost, offering: CatalogOffering): boolean {
  if (!host.surfaces.some((s) => offering.surfaces.includes(s))) return false;
  if (host.excludePlatforms.length === 0 || offering.platforms.length === 0) return true;
  return !offering.platforms.every((p) => host.excludePlatforms.includes(p));
}

export class OfferingCatalog {
  /** Tenant vocabulary for offering `settings.surfaces`. */
  readonly surfaces: readonly string[];
  /** Tenant vocabulary for offering `settings.platforms`. */
  readonly platforms: readonly string[];
  readonly hosts: Readonly<Record<string, CatalogHost>>;
  readonly products: Readonly<Record<string, CatalogProduct>>;
  readonly offerings: Readonly<Record<string, CatalogOffering>>;
  readonly plans: Readonly<Record<string, CatalogPlan>>;
  readonly resources: Readonly<Record<string, CatalogResource>>;
  /** Set when this catalog was narrowed with `forHost`. */
  readonly hostKey?: string;

  constructor(parts: CatalogParts) {
    this.surfaces = parts.surfaces;
    this.platforms = parts.platforms;
    this.hosts = parts.hosts;
    this.products = parts.products;
    this.offerings = parts.offerings;
    this.plans = parts.plans;
    this.resources = parts.resources;
    this.hostKey = parts.hostKey;
  }

  /** Parse export JSON text. */
  static parse(jsonText: string): OfferingCatalog {
    let raw: unknown;
    try {
      raw = JSON.parse(jsonText);
    } catch (e) {
      throw new TwoKeyError("config", "catalog export is not valid JSON", String(e));
    }
    return OfferingCatalog.fromJson(raw);
  }

  /** Parse the decoded export object. */
  static fromJson(raw: unknown): OfferingCatalog {
    const doc = obj(raw, "export");
    if (doc.exportVersion !== CATALOG_EXPORT_VERSION) {
      fail(
        `exportVersion ${String(doc.exportVersion)} is not supported; expected ${CATALOG_EXPORT_VERSION}`,
      );
    }
    const hosts: Record<string, CatalogHost> = {};
    for (const [key, value] of Object.entries(obj(doc.hosts ?? {}, "hosts"))) {
      const row = obj(value, `hosts.${key}`);
      hosts[key] = {
        surfaces: strings(row.surfaces, `hosts.${key}.surfaces`),
        excludePlatforms: strings(row.excludePlatforms, `hosts.${key}.excludePlatforms`),
        ...(row.licensedPlatforms != null
          ? { licensedPlatforms: strings(row.licensedPlatforms, `hosts.${key}.licensedPlatforms`) }
          : {}),
      };
    }

    const products: Record<string, CatalogProduct> = {};
    const offerings: Record<string, CatalogOffering> = {};
    const plans: Record<string, CatalogPlan> = {};
    const resources: Record<string, CatalogResource> = {};
    for (const [productCode, rawProduct] of Object.entries(obj(doc.products, "products"))) {
      const label = `products.${productCode}`;
      const product = obj(rawProduct, label);
      products[productCode] = {
        code: productCode,
        displayName: str(product.displayName) ?? productCode,
        description: str(product.description),
        isActive: product.isActive !== false,
      };
      for (const [key, value] of Object.entries(obj(product.resources ?? {}, `${label}.resources`))) {
        if (own(resources, key)) continue;
        const row = obj(value, `${label}.resources.${key}`);
        resources[key] = {
          key,
          productCode,
          displayName: str(row.displayName) ?? key,
          unit: str(row.unit) ?? "",
        };
      }
      for (const [code, value] of Object.entries(obj(product.offerings ?? {}, `${label}.offerings`))) {
        if (own(offerings, code)) continue;
        const row = obj(value, `${label}.offerings.${code}`);
        const settings = obj(row.settings ?? {}, `${label}.offerings.${code}.settings`);
        const settingStrings = (key: string) =>
          Array.isArray(settings[key])
            ? (settings[key] as unknown[]).filter((v): v is string => typeof v === "string")
            : [];
        offerings[code] = {
          code,
          productCode,
          displayName: str(row.displayName) ?? code,
          isActive: row.isActive !== false,
          resources: numbers(row.resources, `${label}.offerings.${code}.resources`),
          settings,
          surfaces: settingStrings("surfaces"),
          platforms: settingStrings("platforms"),
          requiresOfferings: settingStrings("requiresOfferings"),
          satisfiesOfferings: settingStrings("satisfiesOfferings"),
        };
      }
      for (const [code, value] of Object.entries(obj(product.plans ?? {}, `${label}.plans`))) {
        if (own(plans, code)) continue;
        const row = obj(value, `${label}.plans.${code}`);
        const pricings: Record<string, CatalogPricing> = {};
        for (const [interval, p] of Object.entries(obj(row.pricings ?? {}, `${label}.plans.${code}.pricings`))) {
          const price = obj(p, `${label}.plans.${code}.pricings.${interval}`);
          const currency = str(price.currency);
          if (!currency || typeof price.basePrice !== "number") {
            fail(`${label}.plans.${code}.pricings.${interval} needs currency and basePrice`);
          }
          pricings[interval] = { currency, basePrice: price.basePrice };
        }
        plans[code] = {
          code,
          productCode,
          displayName: str(row.displayName) ?? code,
          description: str(row.description),
          isActive: row.isActive !== false,
          comingSoon: row.comingSoon === true,
          trialDays: typeof row.trialDays === "number" ? Math.trunc(row.trialDays) : 0,
          offerings: numbers(row.offerings, `${label}.plans.${code}.offerings`),
          isBundle: row.isBundle === true,
          isBase: row.isBase === true,
          isAddOn: row.isAddOn === true,
          pricings,
        };
      }
    }

    return new OfferingCatalog({
      surfaces: strings(doc.surfaces, "surfaces"),
      platforms: strings(doc.platforms, "platforms"),
      hosts,
      products,
      offerings,
      plans,
      resources,
    });
  }

  /**
   * This catalog narrowed to the offerings host [key] sells. Plans stay when
   * any of their offerings stays; resources stay when a kept offering grants
   * them. Throws `TwoKeyError("config")` for an unknown host.
   */
  forHost(key: string): OfferingCatalog {
    const host = own(this.hosts, key);
    if (!host) throw new TwoKeyError("config", `unknown catalog host: ${key}`);
    const offerings: Record<string, CatalogOffering> = {};
    for (const o of Object.values(this.offerings)) {
      if (hostSellsOffering(host, o)) offerings[o.code] = o;
    }
    const plans: Record<string, CatalogPlan> = {};
    for (const p of Object.values(this.plans)) {
      if (Object.keys(p.offerings).some((c) => Object.hasOwn(offerings, c))) plans[p.code] = p;
    }
    const granted = new Set(Object.values(offerings).flatMap((o) => Object.keys(o.resources)));
    const resources: Record<string, CatalogResource> = {};
    for (const r of Object.values(this.resources)) {
      if (granted.has(r.key)) resources[r.key] = r;
    }
    const productCodes = new Set(Object.values(offerings).map((o) => o.productCode));
    const products: Record<string, CatalogProduct> = {};
    for (const p of Object.values(this.products)) {
      if (productCodes.has(p.code)) products[p.code] = p;
    }
    return new OfferingCatalog({
      surfaces: this.surfaces,
      platforms: this.platforms,
      hosts: this.hosts,
      products,
      offerings,
      plans,
      resources,
      hostKey: key,
    });
  }

  /** The host rule this catalog was narrowed to, if any. */
  get host(): CatalogHost | undefined {
    return this.hostKey == null ? undefined : own(this.hosts, this.hostKey);
  }

  knowsOffering(code: string): boolean {
    return Object.hasOwn(this.offerings, code);
  }

  knowsPlan(code: string): boolean {
    return Object.hasOwn(this.plans, code);
  }

  knowsResource(key: string): boolean {
    return Object.hasOwn(this.resources, key);
  }

  /** Offering codes [code] requires (`settings.requiresOfferings`). */
  requiredOfferings(code: string): readonly string[] {
    return own(this.offerings, code)?.requiresOfferings ?? [];
  }

  /** Offering codes whose `settings.satisfiesOfferings` contains [code]. */
  satisfiedBy(code: string): string[] {
    return Object.values(this.offerings)
      .filter((o) => o.code !== code && o.satisfiesOfferings.includes(code))
      .map((o) => o.code);
  }
}

/** True when [host] licenses devices on [platform]. */
export function hostLicensesPlatform(host: CatalogHost, platform: string): boolean {
  return host.licensedPlatforms == null || host.licensedPlatforms.includes(platform);
}

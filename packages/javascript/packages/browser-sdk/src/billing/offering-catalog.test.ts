import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { test } from "node:test";
import { TwoKeyError } from "./errors.ts";
import { OfferingCatalog, hostLicensesPlatform } from "./offering-catalog.ts";

const here = dirname(fileURLToPath(import.meta.url));
const exportPath = join(
  here,
  "../../../../../../conformance/fixtures/acme_catalog_export.json",
);
const catalog = OfferingCatalog.parse(readFileSync(exportPath, "utf8"));

test("reads plans with flags, units and prices", () => {
  const bundle = catalog.plans.pro_bundle!;
  assert.equal(bundle.productCode, "acme");
  assert.equal(bundle.displayName, "Pro Bundle");
  assert.equal(bundle.isBundle, true);
  assert.equal(bundle.isBase, true);
  assert.equal(bundle.isAddOn, false);
  assert.deepEqual(bundle.offerings, { base: 1, storage: 2 });
  assert.deepEqual(bundle.pricings.annual, { currency: "USD", basePrice: 25 });
  assert.equal(bundle.trialDays, 14);
  assert.equal(catalog.plans.storage?.isAddOn, true);
  assert.equal(catalog.plans.legacy_base?.isActive, false);
  assert.equal(catalog.plans.office_sign?.comingSoon, true);
  assert.equal(catalog.plans.base?.comingSoon, false);
});

test("reads offerings, settings and resources", () => {
  const storage = catalog.offerings.storage!;
  assert.deepEqual(storage.resources, { disk_space_gb: 10 });
  assert.deepEqual(storage.surfaces, ["mail"]);
  assert.deepEqual(catalog.requiredOfferings("storage"), ["base"]);
  assert.deepEqual(catalog.requiredOfferings("base"), []);
  assert.equal(catalog.offerings.base?.settings.maxDevices, 3);
  assert.equal(catalog.offerings.office_sign?.settings.package, "personal");
  assert.deepEqual(catalog.satisfiedBy("base"), ["legacy_base"]);
  assert.equal(catalog.resources.disk_space_gb?.unit, "GB");
  assert.equal(catalog.knowsOffering("storage"), true);
  assert.equal(catalog.knowsPlan("pro_bundle"), true);
  assert.equal(catalog.knowsResource("disk_space_gb"), true);
  assert.equal(catalog.knowsOffering("beta_tools"), false);
  assert.equal(catalog.knowsOffering("toString"), false);
  assert.deepEqual(catalog.hosts.desktop?.licensedPlatforms, ["desktop"]);
  assert.equal(hostLicensesPlatform(catalog.hosts.office!, "linux"), true);
});

test("forHost keeps the offerings the host sells", () => {
  const web = catalog.forHost("web");
  assert.equal(web.hostKey, "web");
  assert.deepEqual(Object.keys(web.offerings).sort(), ["base", "storage"]);
  assert.deepEqual(Object.keys(web.plans).sort(), ["base", "pro_bundle", "storage"]);
  assert.deepEqual(web.satisfiedBy("base"), []);
  assert.equal(web.knowsResource("disk_space_gb"), true);

  const desktop = catalog.forHost("desktop");
  assert.deepEqual(Object.keys(desktop.offerings).sort(), ["base", "legacy_base", "storage"]);

  const office = catalog.forHost("office");
  assert.deepEqual(Object.keys(office.offerings), ["office_sign"]);
  assert.equal(office.knowsResource("disk_space_gb"), false);
  assert.throws(
    () => catalog.forHost("nope"),
    (e: unknown) => e instanceof TwoKeyError && e.code === "config",
  );
});

test("rejects another export version", () => {
  assert.throws(
    () => OfferingCatalog.fromJson({ exportVersion: 2, products: {} }),
    (e: unknown) => e instanceof TwoKeyError && e.code === "config",
  );
});
